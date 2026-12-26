<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use RuntimeException;
use Throwable;
use Trevix\Core\ActionError;
use Trevix\Core\Auth;
use Trevix\Core\Database;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Models\Notification;
use Trevix\Models\RateLimit;
use Trevix\Models\User;
use Trevix\Models\Wallet;

/**
 * Monedero en dólares (USD): recargas que se pagan por fuera (PayPal, Llave Bre-B…) y se acreditan cuando el equipo
 * revisa el comprobante, retiros de lo ganado como colaborador y el historial de movimientos.
 */
final class WalletService
{
    /** Pendientes a la vez por persona. */
    private const MAX_PENDING_TOPUPS = 3;

    /** Importe para mostrar: «US$ 12,50» (español) o «US$12.50» (inglés). */
    public static function money(int $cents): string
    {
        $value = abs($cents) / 100;
        $text = locale() === 'en' ? 'US$' . number_format($value, 2, '.', ',') : 'US$ ' . number_format($value, 2, ',', '.');
        return ($cents < 0 ? '−' : '') . $text;
    }

    /** Importe escrito por la persona («12», «12.5», «12,50») en centavos; null si no es un importe válido. */
    public static function parseAmount(string $text): ?int
    {
        $text = str_replace([' ', 'US$', '$', 'USD'], '', trim($text));
        if (!preg_match('/^(\d{1,7})(?:[.,](\d{1,2}))?$/', $text, $m)) {
            return null;
        }
        return (int) $m[1] * 100 + (int) str_pad($m[2] ?? '0', 2, '0');
    }

    /** Ajuste del panel en dólares, en centavos (con un mínimo para que no quede en cero). */
    public static function settingCents(string $key, int $min = 1): int
    {
        return max($min, self::parseAmount(AppSetting::get($key)) ?? (int) round((float) AppSetting::DEFAULTS[$key] * 100));
    }

    public static function amount(int $cents): array
    {
        return ['cents' => $cents, 'formatted' => self::money($cents)];
    }

    /** Saldo mostrado cuando la cuenta tiene monedero de demostración (administradores). */
    public const INFINITE_DISPLAY_CENTS = 99_999_999;

    /**
     * Monedero infinito para administradores (demos): no descuenta saldo ni acredita a terceros en compras de prueba.
     * Se puede desactivar en panel con wallet_infinite_admin.
     */
    public static function infiniteWallet(?array $user): bool
    {
        if ($user === null || !Auth::hasRole('admin', $user)) {
            return false;
        }
        return AppSetting::get('wallet_infinite_admin') !== '0';
    }

    public static function balanceCents(?array $user, int $userId): int
    {
        return self::infiniteWallet($user) ? self::INFINITE_DISPLAY_CENTS : Wallet::balance($userId);
    }

    /**
     * Cobra al monedero si la cuenta no tiene saldo infinito. Devuelve el saldo después o null si no alcanza.
     *
     * @return array{balance: ?int, demo: bool}
     */
    public static function charge(array $user, int $userId, int $amountCents, string $type, array $refs = [], ?string $note = null): array
    {
        if ($amountCents <= 0) {
            return ['balance' => Wallet::balance($userId), 'demo' => self::infiniteWallet($user)];
        }
        if (self::infiniteWallet($user)) {
            return ['balance' => Wallet::balance($userId), 'demo' => true];
        }
        $balance = Wallet::apply($userId, -$amountCents, $type, $refs, $note);
        return ['balance' => $balance, 'demo' => false];
    }

    /**
     * Acredita a un tercero solo si el pago fue real (no demo).
     */
    public static function creditCounterpart(int $userId, int $amountCents, string $type, array $refs, ?string $note, bool $demoPayer): ?int
    {
        if ($demoPayer || $amountCents <= 0) {
            return null;
        }
        return Wallet::apply($userId, $amountCents, $type, $refs, $note);
    }

    public static function summary(int $userId): array
    {
        $pending = Wallet::pendingWithdrawal($userId);
        $user = User::findActiveById($userId) ?? User::findForAdmin($userId);
        $infinite = self::infiniteWallet($user);
        return [
            'currency'           => 'USD',
            'infinite'           => $infinite,
            'balance'            => self::amount(self::balanceCents($user, $userId)),
            'withdrawable'       => self::amount($infinite ? 0 : Wallet::withdrawable($userId)),
            'min_withdrawal'     => self::amount(self::settingCents('wallet_min_withdrawal')),
            'max_topup'          => self::amount(self::settingCents('wallet_max_topup')),
            'pending_topups'     => Wallet::pendingTopups($userId),
            'pending_withdrawal' => $pending !== null ? self::presentWithdrawal($pending) : null,
            'methods'            => array_map([self::class, 'presentMethod'], Wallet::methods()),
            'play_billing'       => self::playBilling($userId),
            'paypal'             => [
                'enabled'   => PayPalCheckout::configured(),
                'client_id' => PayPalCheckout::clientId(),
            ],
        ];
    }

    /** Paquetes de saldo que la app de Android vende con Google Play (enabled = el servidor puede comprobarlos). */
    public static function playBilling(int $userId): array
    {
        $products = [];
        foreach (GooglePlay::PRODUCTS as $id => $price) {
            $products[] = ['id' => $id, 'price' => self::amount($price), 'credited' => self::amount(GooglePlay::credited($price))];
        }
        return [
            'enabled'     => GooglePlay::configured(),
            'account_id'  => GooglePlay::accountId($userId),
            'fee_percent' => GooglePlay::FEE_PERCENT,
            'products'    => $products,
        ];
    }

    // -------------------------------------------------------------------------
    // Recargas con Google Play
    // -------------------------------------------------------------------------

    /**
     * Comprueba con Google una compra hecha en la app, acredita el precio menos la comisión una sola vez por token y
     * la consume. Repetirla con el mismo token (la app la reenvía si no recibió respuesta) no acredita de nuevo.
     */
    public static function creditPlayPurchase(array $user, string $productId, string $token): array
    {
        $uid = (int) $user['id'];
        if (!isset(GooglePlay::PRODUCTS[$productId])) {
            throw ActionError::field('product_id', 'Ese paquete de saldo no existe.');
        }
        if (!preg_match('/^[A-Za-z0-9._:\-]{20,1024}$/', $token)) {
            throw ActionError::field('purchase_token', 'La compra de Google Play no es válida.');
        }
        if (!GooglePlay::configured()) {
            throw new ActionError('Las recargas con Google Play aún no están disponibles.', 503);
        }
        Guard::rateLimit('wallet_play', (string) $uid, 'Enviaste muchas compras seguidas. Inténtalo en {min} min.');
        RateLimit::hit('wallet_play', (string) $uid);

        $hash = hash('sha256', $token);
        $known = Wallet::playPurchase($hash);
        if ($known !== null) {
            return self::settlePlayPurchase($uid, $known, $token, false);
        }

        try {
            $purchase = GooglePlay::purchase($productId, $token);
        } catch (RuntimeException $e) {
            if ($e->getCode() === 404) {
                throw new ActionError('Google Play no reconoce esta compra.', 422);
            }
            error_log('[Google Play] Compra de la cuenta ' . $uid . ': ' . $e->getMessage());
            throw new ActionError('No se pudo comprobar la compra con Google Play. Inténtalo de nuevo en unos minutos.', 502);
        }

        $state = (int) ($purchase['purchaseState'] ?? -1);
        if ($state === 2) {
            throw new ActionError('Google Play aún está procesando el pago. El saldo se acreditará cuando se complete.', 409);
        }
        if ($state !== 0) {
            throw new ActionError('Esta compra fue cancelada en Google Play.', 422);
        }
        if ((int) ($purchase['consumptionState'] ?? 0) === 1) {
            throw new ActionError('Esta compra de Google Play ya se usó.', 409);
        }
        if (!hash_equals(GooglePlay::accountId($uid), (string) ($purchase['obfuscatedExternalAccountId'] ?? ''))) {
            throw new ActionError('Esta compra se hizo desde otra cuenta de TREVIX.', 409);
        }

        $price = GooglePlay::PRODUCTS[$productId];
        $credited = GooglePlay::credited($price);
        $test = array_key_exists('purchaseType', $purchase) && (int) $purchase['purchaseType'] === 0;
        $orderId = Guard::singleLine((string) ($purchase['orderId'] ?? ''), 100);
        $fresh = true;
        try {
            Database::transaction(static function () use ($uid, $productId, $hash, $token, $orderId, $price, $credited, $test): void {
                Wallet::createPlayPurchase($uid, $productId, $hash, $token, $orderId, $price, $credited, $test);
                Wallet::apply($uid, $credited, 'topup', [], 'Google Play');
            });
        } catch (\PDOException $e) {
            if ($e->getCode() !== '23000') {
                throw $e;
            }
            $fresh = false;
        }
        $row = Wallet::playPurchase($hash);
        if ($row === null) {
            throw new ActionError('No se pudo guardar la compra. Inténtalo de nuevo.', 500);
        }
        return self::settlePlayPurchase($uid, $row, $token, $fresh);
    }

    /** Consume en Google una compra ya acreditada; si Google falla, la app la reenviará y se intentará otra vez. */
    private static function settlePlayPurchase(int $uid, array $row, string $token, bool $fresh): array
    {
        if ((int) $row['user_id'] !== $uid) {
            throw new ActionError('Esta compra ya se acreditó a otra cuenta.', 409);
        }
        if (!(bool) $row['consumed']) {
            try {
                GooglePlay::consume((string) $row['product_id'], $token);
                Wallet::markPlayConsumed((int) $row['id']);
                $row['consumed'] = 1;
            } catch (RuntimeException $e) {
                error_log('[Google Play] Consumo de la compra ' . $row['id'] . ': ' . $e->getMessage());
            }
        }
        return [
            'id'             => (int) $row['id'],
            'product_id'     => (string) $row['product_id'],
            'price'          => self::amount((int) $row['price_cents']),
            'credited'       => self::amount((int) $row['credited_cents']),
            'test'           => (bool) $row['is_test'],
            'consumed'       => (bool) $row['consumed'],
            'already_credited' => !$fresh,
            'balance'        => self::amount(Wallet::balance($uid)),
        ];
    }

    // -------------------------------------------------------------------------
    // Recargas
    // -------------------------------------------------------------------------

    /**
     * Pide una recarga con el comprobante del campo «proof». $input: method_id, amount (texto en USD), reference, note.
     */
    public static function requestTopup(array $user, array $input): array
    {
        $uid = (int) $user['id'];
        Guard::verifiedEmail($user);
        Guard::rateLimit('wallet_request', (string) $uid, 'Enviaste muchas solicitudes seguidas. Inténtalo en {min} min.');

        $method = Wallet::method((int) ($input['method_id'] ?? 0));
        $amount = self::parseAmount((string) ($input['amount'] ?? ''));
        $reference = Guard::singleLine((string) ($input['reference'] ?? ''), 120) ?? '';
        $note = Guard::singleLine((string) ($input['note'] ?? ''), 500);
        $max = self::settingCents('wallet_max_topup');

        $errors = [];
        if ($method === null || !(bool) $method['is_active']) {
            $errors['method_id'] = 'Elige un medio de pago.';
        }
        if ($amount === null || $amount < 1) {
            $errors['amount'] = 'Escribe el monto que pagaste, en dólares (por ejemplo 10 o 12.50).';
        } elseif ($method !== null && $amount < (int) $method['min_amount_cents']) {
            $errors['amount'] = t('El mínimo con {method} es {amount}.', ['method' => $method['name'], 'amount' => self::money((int) $method['min_amount_cents'])]);
        } elseif ($amount > $max) {
            $errors['amount'] = t('El máximo por recarga es {amount}.', ['amount' => self::money($max)]);
        }
        if (mb_strlen($reference) < 3) {
            $errors['reference'] = 'Escribe el número de transacción o la referencia del pago.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }
        if (Wallet::pendingTopups($uid) >= self::MAX_PENDING_TOPUPS) {
            throw new ActionError(t('Tienes {n} recargas en revisión. Espera a que el equipo las revise.', ['n' => self::MAX_PENDING_TOPUPS]), 422);
        }

        try {
            $proof = ImageUpload::storeProof('proof');
        } catch (RuntimeException $e) {
            throw ActionError::field('proof', $e->getMessage());
        }
        RateLimit::hit('wallet_request', (string) $uid);
        try {
            $id = Wallet::createTopup($uid, $method, (int) $amount, $reference, $note, $proof);
        } catch (Throwable $e) {
            @unlink(BASE_PATH . '/' . $proof);
            throw $e;
        }
        return self::presentTopup(Wallet::topup($id));
    }

    public static function cancelTopup(int $userId, int $topupId): void
    {
        $topup = Wallet::topup($topupId);
        if ($topup === null || (int) $topup['user_id'] !== $userId) {
            throw new ActionError('Esta recarga no existe.', 404);
        }
        if (!Wallet::decideTopup($topupId, 'cancelled', null, null)) {
            throw new ActionError('Esta recarga ya fue revisada.', 422);
        }
    }

    /** Aprueba la recarga y acredita $credited (por defecto, lo que dijo haber pagado). Solo administradores. */
    public static function approveTopup(array $actor, int $topupId, ?int $credited, ?string $note): array
    {
        self::assertAdmin($actor);
        $topup = Database::transaction(static function () use ($actor, $topupId, $credited, $note): array {
            $topup = Wallet::topup($topupId, true);
            if ($topup === null) {
                throw new ActionError('Esta recarga no existe.', 404);
            }
            if ($topup['status'] !== 'pending') {
                throw new DomainException('Esta recarga ya no está en revisión.');
            }
            $amount = $credited ?? (int) $topup['amount_cents'];
            if ($amount < 1 || $amount > 100000000) {
                throw new DomainException('Escribe un monto válido para acreditar.');
            }
            Wallet::decideTopup($topupId, 'approved', (int) $actor['id'], $note, $amount);
            Wallet::apply((int) $topup['user_id'], $amount, 'topup', ['topup_id' => $topupId], $topup['method_name']);
            return $topup + ['credited_cents' => $amount];
        });
        Notification::notifySystem((int) $topup['user_id'], 'topup_approved', $topupId);
        AuditLog::record((int) $actor['id'], 'wallet.topup_approve', 'user', (int) $topup['user_id'], array_filter([
            'topup' => $topupId, 'amount' => self::money((int) $topup['credited_cents']), 'note' => $note,
        ]));
        return $topup;
    }

    public static function rejectTopup(array $actor, int $topupId, string $reason): array
    {
        self::assertAdmin($actor);
        if (mb_strlen(trim($reason)) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
        $topup = Wallet::topup($topupId);
        if ($topup === null) {
            throw new ActionError('Esta recarga no existe.', 404);
        }
        if (!Wallet::decideTopup($topupId, 'rejected', (int) $actor['id'], $reason)) {
            throw new DomainException('Esta recarga ya no está en revisión.');
        }
        Notification::notifySystem((int) $topup['user_id'], 'topup_rejected', $topupId);
        AuditLog::record((int) $actor['id'], 'wallet.topup_reject', 'user', (int) $topup['user_id'], [
            'topup' => $topupId, 'amount' => self::money((int) $topup['amount_cents']), 'note' => $reason,
        ]);
        return $topup;
    }

    // -------------------------------------------------------------------------
    // Retiros
    // -------------------------------------------------------------------------

    /** Pide un retiro de lo ganado: se descuenta del saldo ya y se devuelve si se rechaza o se cancela. */
    public static function requestWithdrawal(array $user, array $input): array
    {
        $uid = (int) $user['id'];
        Guard::verifiedEmail($user);
        Guard::rateLimit('wallet_request', (string) $uid, 'Enviaste muchas solicitudes seguidas. Inténtalo en {min} min.');

        $amount = self::parseAmount((string) ($input['amount'] ?? ''));
        $method = Guard::singleLine((string) ($input['method'] ?? ''), 60) ?? '';
        $account = Guard::singleLine((string) ($input['account'] ?? ''), 255) ?? '';
        $min = self::settingCents('wallet_min_withdrawal');

        $errors = [];
        if ($amount === null || $amount < 1) {
            $errors['amount'] = 'Escribe el monto en dólares (por ejemplo 25 o 25.50).';
        } elseif ($amount < $min) {
            $errors['amount'] = t('El retiro mínimo es {amount}.', ['amount' => self::money($min)]);
        }
        if (mb_strlen($method) < 2) {
            $errors['method'] = 'Escribe por dónde quieres recibirlo (por ejemplo PayPal o Llave Bre-B).';
        }
        if (mb_strlen($account) < 3) {
            $errors['account'] = 'Escribe la cuenta, el correo o la llave donde quieres recibirlo.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }
        if (Wallet::pendingWithdrawal($uid) !== null) {
            throw new ActionError('Ya tienes un retiro en revisión.', 422);
        }

        RateLimit::hit('wallet_request', (string) $uid);
        $id = Database::transaction(static function () use ($uid, $amount, $method, $account): int {
            Wallet::lock($uid);
            if ($amount > Wallet::withdrawable($uid)) {
                throw ActionError::field('amount', t('Puedes retirar hasta {amount}: solo lo ganado como colaborador y con regalos.', ['amount' => self::money(Wallet::withdrawable($uid))]));
            }
            $id = Wallet::createWithdrawal($uid, (int) $amount, $method, $account);
            if (Wallet::apply($uid, -(int) $amount, 'withdrawal', ['withdrawal_id' => $id], $method) === null) {
                throw ActionError::field('amount', 'No tienes saldo suficiente.');
            }
            return $id;
        });
        return self::presentWithdrawal(Wallet::withdrawal($id));
    }

    public static function cancelWithdrawal(int $userId, int $withdrawalId): void
    {
        Database::transaction(static function () use ($userId, $withdrawalId): void {
            $w = Wallet::withdrawal($withdrawalId, true);
            if ($w === null || (int) $w['user_id'] !== $userId) {
                throw new ActionError('Este retiro no existe.', 404);
            }
            if (!Wallet::decideWithdrawal($withdrawalId, 'cancelled', null, null)) {
                throw new ActionError('Este retiro ya fue revisado.', 422);
            }
            Wallet::apply($userId, (int) $w['amount_cents'], 'withdrawal_refund', ['withdrawal_id' => $withdrawalId], t('Retiro cancelado'));
        });
    }

    /** Marca el retiro como pagado (el equipo ya envió el dinero por fuera). Solo administradores. */
    public static function markWithdrawalPaid(array $actor, int $withdrawalId, ?string $payoutReference, ?string $note): array
    {
        self::assertAdmin($actor);
        $w = Wallet::withdrawal($withdrawalId);
        if ($w === null) {
            throw new ActionError('Este retiro no existe.', 404);
        }
        if (!Wallet::decideWithdrawal($withdrawalId, 'paid', (int) $actor['id'], $note, $payoutReference)) {
            throw new DomainException('Este retiro ya no está en revisión.');
        }
        Notification::notifySystem((int) $w['user_id'], 'withdrawal_paid', $withdrawalId);
        AuditLog::record((int) $actor['id'], 'wallet.withdrawal_paid', 'user', (int) $w['user_id'], array_filter([
            'withdrawal' => $withdrawalId, 'amount' => self::money((int) $w['amount_cents']), 'reference' => $payoutReference, 'note' => $note,
        ]));
        return $w;
    }

    /** Rechaza el retiro y devuelve el dinero al monedero. Solo administradores. */
    public static function rejectWithdrawal(array $actor, int $withdrawalId, string $reason): array
    {
        self::assertAdmin($actor);
        if (mb_strlen(trim($reason)) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
        $w = Database::transaction(static function () use ($actor, $withdrawalId, $reason): array {
            $w = Wallet::withdrawal($withdrawalId, true);
            if ($w === null) {
                throw new ActionError('Este retiro no existe.', 404);
            }
            if (!Wallet::decideWithdrawal($withdrawalId, 'rejected', (int) $actor['id'], $reason)) {
                throw new DomainException('Este retiro ya no está en revisión.');
            }
            Wallet::apply((int) $w['user_id'], (int) $w['amount_cents'], 'withdrawal_refund', ['withdrawal_id' => $withdrawalId], t('Retiro rechazado'));
            return $w;
        });
        Notification::notifySystem((int) $w['user_id'], 'withdrawal_rejected', $withdrawalId);
        AuditLog::record((int) $actor['id'], 'wallet.withdrawal_reject', 'user', (int) $w['user_id'], [
            'withdrawal' => $withdrawalId, 'amount' => self::money((int) $w['amount_cents']), 'note' => $reason,
        ]);
        return $w;
    }

    // -------------------------------------------------------------------------
    // Medios de pago (panel)
    // -------------------------------------------------------------------------

    /** Crea o edita un medio de pago. $input: name, instructions, min_amount (USD), position, active. */
    public static function saveMethod(array $actor, ?int $id, array $input): int
    {
        self::assertAdmin($actor);
        $name = Guard::singleLine((string) ($input['name'] ?? ''), 60) ?? '';
        $instructions = Guard::cleanText((string) ($input['instructions'] ?? ''));
        $min = self::parseAmount((string) ($input['min_amount'] ?? '1')) ?? -1;
        if (mb_strlen($name) < 2) {
            throw new DomainException('Escribe el nombre del medio de pago (por ejemplo PayPal).');
        }
        if ($provider === 'paypal') {
            if ($instructions === '') {
                $instructions = 'Recarga automática con PayPal.';
            }
        } elseif (mb_strlen($instructions) < 5 || mb_strlen($instructions) > 1000) {
            throw new DomainException('Escribe los datos para pagar (cuenta, correo o llave y los pasos), de 5 a 1000 caracteres.');
        }
        if (mb_strlen($instructions) > 1000) {
            throw new DomainException('Las instrucciones son demasiado largas (máximo 1000 caracteres).');
        }
        if ($min < 1) {
            throw new DomainException('Escribe un monto mínimo válido, en dólares.');
        }
        if ($id !== null && Wallet::method($id) === null) {
            throw new ActionError('Este medio de pago no existe.', 404);
        }
        $provider = (string) ($input['provider'] ?? 'manual');
        if (!in_array($provider, ['manual', 'paypal'], true)) {
            throw new DomainException('Proveedor no válido.');
        }
        if ($provider === 'paypal' && !PayPalCheckout::configured()) {
            throw new DomainException('Configura PayPal arriba (Client ID y Secret) antes de activar este medio.');
        }
        $saved = Wallet::saveMethod($id, $name, $provider, $instructions, $min, !empty($input['active']), max(0, min(999, (int) ($input['position'] ?? 0))));
        AuditLog::record((int) $actor['id'], $id === null ? 'wallet.method_create' : 'wallet.method_update', 'settings', null, ['method' => $name]);
        return $saved;
    }

    public static function deleteMethod(array $actor, int $id): void
    {
        self::assertAdmin($actor);
        $method = Wallet::method($id);
        if ($method === null || !Wallet::deleteMethod($id)) {
            throw new ActionError('Este medio de pago no existe.', 404);
        }
        AuditLog::record((int) $actor['id'], 'wallet.method_delete', 'settings', null, ['method' => $method['name']]);
    }

    // -------------------------------------------------------------------------
    // Ajustes y reembolsos (panel)
    // -------------------------------------------------------------------------

    /**
     * Acredita ($direction 'credit') o descuenta ('debit') un monto del monedero de una cuenta, con un motivo que
     * la persona ve en su historial y en el aviso. Sirve para los reembolsos de la política (cobros duplicados o
     * errores técnicos) y para registrar la devolución de saldo no usado que se paga por fuera.
     */
    public static function adjust(array $actor, string $username, string $direction, string $amountText, string $reason): array
    {
        self::assertAdmin($actor);
        $user = User::findByUsername(ltrim(trim($username), '@'));
        if ($user === null) {
            throw new DomainException('No hay ninguna cuenta con ese usuario.');
        }
        if (!in_array($direction, ['credit', 'debit'], true)) {
            throw new DomainException('Elige si vas a acreditar o descontar.');
        }
        $amount = self::parseAmount($amountText);
        if ($amount === null || $amount < 1 || $amount > 100000000) {
            throw new DomainException('Escribe un monto válido, en dólares.');
        }
        $reason = Guard::singleLine($reason, 255) ?? '';
        if (mb_strlen($reason) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
        $uid = (int) $user['id'];
        $signed = $direction === 'debit' ? -$amount : $amount;
        $result = Database::transaction(static function () use ($uid, $signed, $reason): array {
            Wallet::lock($uid);
            $balance = Wallet::apply($uid, $signed, 'adjustment', [], $reason);
            if ($balance === null) {
                throw new DomainException('El monedero no tiene saldo suficiente para descontar ese monto.');
            }
            return ['balance' => $balance, 'transaction_id' => (int) Database::connection()->lastInsertId()];
        });
        Notification::notifySystem($uid, 'wallet_adjusted', $result['transaction_id']);
        AuditLog::record((int) $actor['id'], 'wallet.adjust', 'user', $uid, [
            'username' => $user['username'], 'amount' => self::money($signed), 'balance' => self::money($result['balance']), 'note' => $reason,
        ]);
        return $user + $result + ['amount_cents' => $signed];
    }

    // -------------------------------------------------------------------------
    // Formato para la API y las vistas
    // -------------------------------------------------------------------------

    public static function presentMethod(array $m): array
    {
        return [
            'id'           => (int) $m['id'],
            'name'         => (string) $m['name'],
            'provider'     => (string) ($m['provider'] ?? 'manual'),
            'instructions' => (string) $m['instructions'],
            'min_amount'   => self::amount((int) $m['min_amount_cents']),
        ];
    }

    /**
     * Inicia recarga con PayPal: crea pedido y una recarga en revisión ligada al order_id.
     *
     * @return array{approval_url: string, order_id: string, topup: array}
     */
    public static function startPaypalOrder(array $user, int $methodId, string $amountText): array
    {
        $uid = (int) $user['id'];
        Guard::verifiedEmail($user);
        if (!PayPalCheckout::configured()) {
            throw new ActionError('PayPal no está disponible.', 503);
        }
        $method = Wallet::method($methodId);
        if ($method === null || !(bool) $method['is_active'] || ($method['provider'] ?? 'manual') !== 'paypal') {
            throw ActionError::field('method_id', 'Elige un medio de pago PayPal activo.');
        }
        $amount = self::parseAmount($amountText);
        $min = (int) $method['min_amount_cents'];
        $max = self::settingCents('wallet_max_topup');
        if ($amount === null || $amount < $min || $amount > $max) {
            throw ActionError::field('amount', 'Escribe un monto válido para este medio.');
        }
        try {
            $order = PayPalCheckout::createOrder((int) $amount, 'topup:' . $uid);
        } catch (\RuntimeException $e) {
            throw new ActionError($e->getMessage() !== '' ? $e->getMessage() : 'No se pudo iniciar el pago con PayPal.', 503);
        }
        $topupId = Wallet::createTopup($uid, $method, (int) $amount, $order['order_id'], 'PayPal', 'storage/proofs/paypal-checkout');
        return [
            'approval_url' => $order['approval_url'],
            'order_id'     => $order['order_id'],
            'topup'        => self::presentTopup(Wallet::topup($topupId)),
        ];
    }

    /** Confirma el pago PayPal y acredita el monedero si el pedido está completado. */
    public static function capturePaypalOrder(array $user, string $orderId): array
    {
        $uid = (int) $user['id'];
        $orderId = trim($orderId);
        if ($orderId === '') {
            throw ActionError::field('order_id', 'Falta el identificador del pedido.');
        }
        $topup = Wallet::topupByReference($uid, $orderId);
        if ($topup === null) {
            throw new ActionError('No encontramos una recarga con ese pedido.', 404);
        }
        if ($topup['status'] !== 'pending') {
            return ['message' => 'Esta recarga ya fue procesada.', 'topup' => self::presentTopup($topup)];
        }
        try {
            $capture = PayPalCheckout::capture($orderId);
        } catch (\RuntimeException $e) {
            $msg = $e->getMessage() !== '' ? $e->getMessage() : 'PayPal no pudo confirmar el pago.';
            $code = str_contains($msg, 'Todavía no') || str_contains($msg, 'cancelado') ? 422 : 503;
            throw new ActionError($msg, $code);
        }
        $status = strtoupper((string) ($capture['status'] ?? ''));
        // Tras capture, PayPal puede devolver COMPLETED en la raíz o en purchase_units.
        if ($status !== 'COMPLETED') {
            $units = $capture['purchase_units'] ?? [];
            $capStatus = '';
            if (is_array($units) && isset($units[0]['payments']['captures'][0]['status'])) {
                $capStatus = strtoupper((string) $units[0]['payments']['captures'][0]['status']);
            }
            if ($capStatus === 'COMPLETED') {
                $status = 'COMPLETED';
            }
        }
        if ($status !== 'COMPLETED') {
            throw new ActionError('PayPal no completó el pago. Estado: ' . ($status !== '' ? $status : 'desconocido') . '.', 422);
        }
        $credited = (int) $topup['amount_cents'];
        if (!Wallet::decideTopup((int) $topup['id'], 'approved', null, 'PayPal', $credited)) {
            throw new ActionError('No se pudo acreditar la recarga.', 500);
        }
        Wallet::apply($uid, $credited, 'topup', ['topup_id' => (int) $topup['id']], t('Recarga PayPal'));
        return [
            'message' => t('Se acreditaron {amount} a tu monedero.', ['amount' => self::money($credited)]),
            'topup'   => self::presentTopup(Wallet::topup((int) $topup['id']) ?? $topup),
            'balance' => self::amount(Wallet::balance($uid)),
        ];
    }

    public static function presentTopup(array $t): array
    {
        return [
            'id'            => (int) $t['id'],
            'method'        => (string) $t['method_name'],
            'amount'        => self::amount((int) $t['amount_cents']),
            'credited'      => $t['credited_cents'] !== null ? self::amount((int) $t['credited_cents']) : null,
            'reference'     => (string) $t['reference'],
            'note'          => $t['note'],
            'status'        => $t['status'],
            'status_label'  => t(Wallet::TOPUP_STATUSES[$t['status']] ?? $t['status']),
            'decision_note' => $t['decision_note'],
            'created_at'    => $t['created_at'],
            'reviewed_at'   => $t['reviewed_at'],
        ];
    }

    public static function presentWithdrawal(array $w): array
    {
        return [
            'id'               => (int) $w['id'],
            'amount'           => self::amount((int) $w['amount_cents']),
            'method'           => (string) $w['method'],
            'account'          => (string) $w['account'],
            'status'           => $w['status'],
            'status_label'     => t(Wallet::WITHDRAWAL_STATUSES[$w['status']] ?? $w['status']),
            'payout_reference' => $w['payout_reference'],
            'decision_note'    => $w['decision_note'],
            'created_at'       => $w['created_at'],
            'reviewed_at'      => $w['reviewed_at'],
        ];
    }

    public static function presentTransaction(array $t): array
    {
        $counterpart = $t['counterpart_id'] !== null ? [
            'id'           => (int) $t['counterpart_id'],
            'username'     => (string) $t['counterpart_username'],
            'display_name' => (string) $t['counterpart_name'],
            'avatar_path'  => $t['counterpart_avatar'],
            'is_verified'  => !empty($t['counterpart_verified']),
        ] : null;
        $label = match ($t['type']) {
            'subscription' => $counterpart !== null ? t('Suscripción a {name}', ['name' => $counterpart['display_name']]) : t('Suscripción'),
            'earning'      => $counterpart !== null ? t('Suscripción de {name}', ['name' => $counterpart['display_name']]) : t('Ingreso por suscripción'),
            'topup'        => $t['note'] !== null ? t('Recarga con {method}', ['method' => $t['note']]) : t('Recarga'),
            'withdrawal'   => $t['note'] !== null ? t('Retiro a {method}', ['method' => $t['note']]) : t('Retiro'),
            'adjustment'   => $t['note'] !== null ? t('Ajuste de TREVIX: {reason}', ['reason' => $t['note']]) : t('Ajuste de TREVIX'),
            'gift_purchase' => $counterpart !== null
                ? t('Regalo para {name}: {gift}', ['name' => $counterpart['display_name'], 'gift' => (string) $t['note']])
                : t('Regalos para Mis regalos: {gift}', ['gift' => (string) $t['note']]),
            'gift_received' => $counterpart !== null
                ? t('Regalo de {name}: {gift}', ['name' => $counterpart['display_name'], 'gift' => (string) $t['note']])
                : t('Regalo recibido: {gift}', ['gift' => (string) $t['note']]),
            'xmas_gift_sent' => $counterpart !== null
                ? t('🎁 Regalo de Navidad para {name}', ['name' => $counterpart['display_name']])
                : t('🎁 Regalo de Navidad enviado'),
            'xmas_gift_opened' => $counterpart !== null
                ? t('🎄 Regalo de Navidad de {name}', ['name' => $counterpart['display_name']])
                : t('🎄 Regalo de Navidad abierto'),
            'xmas_gift_refund' => t('Reembolso de regalo de Navidad'),
            'ad_payment'   => t('Pago de anuncio {ref}', ['ref' => (string) $t['note']]),
            'ad_refund'    => t('Devolución de anuncio {ref}', ['ref' => (string) $t['note']]),
            default        => t(Wallet::TYPES[$t['type']] ?? $t['type']),
        };
        return [
            'id'            => (int) $t['id'],
            'type'          => $t['type'],
            'label'         => $label,
            'amount'        => self::amount((int) $t['amount_cents']),
            'balance_after' => self::amount((int) $t['balance_after_cents']),
            'counterpart'   => $counterpart,
            'created_at'    => $t['created_at'],
        ];
    }

    public static function assertAdmin(array $actor): void
    {
        if (!Moderation::isAdmin($actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
    }
}
