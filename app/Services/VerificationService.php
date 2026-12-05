<?php
declare(strict_types=1);

namespace Trevix\Services;

use DomainException;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Database;
use Trevix\Models\AuditLog;
use Trevix\Models\Notification;
use Trevix\Models\RateLimit;
use Trevix\Models\User;
use Trevix\Models\VerificationAccess;
use Trevix\Models\VerificationRequest;
use Trevix\Models\Wallet;
use Trevix\Models\Warning;

/**
 * Verificado: requisitos orgánicos (seguidores, «Me gusta», invitaciones y sin advertencias) o vía de pago anual
 * (24 USD / 12 meses; las advertencias siguen siendo obligatorias). Solicitud desde la app y decisión del equipo.
 */
final class VerificationService
{
    public static function rules(): array
    {
        $c = (array) Config::get('app.verification', []);
        $fee = WalletService::settingCents('verification_apply_fee', 0);
        return [
            'min_followers' => (int) ($c['min_followers'] ?? 500),
            'min_avg_likes' => (int) ($c['min_avg_likes'] ?? 100),
            'min_posts'     => (int) ($c['min_posts'] ?? 5),
            'recent_posts'  => (int) ($c['recent_posts'] ?? 10),
            'min_invites'   => (int) ($c['min_invites'] ?? 30),
            'warning_days'  => (int) ($c['warning_days'] ?? 30),
            'reapply_days'  => (int) ($c['reapply_days'] ?? 30),
            'paid_months'   => max(1, min(36, (int) ($c['paid_months'] ?? 12))),
            'apply_fee'     => $fee,
        ];
    }

    /**
     * Requisitos y avance actual.
     *
     * @return array{meets_requirements: bool, warnings_ok: bool, fee_required: bool, checks: list<array>, stats: array}
     */
    public static function eligibility(array $user): array
    {
        $rules = self::rules();
        $id = (int) $user['id'];
        $followers = (int) $user['followers_count'];
        $likes = VerificationRequest::likeStats($id, $rules['recent_posts']);
        $lastWarning = Warning::latestActiveSince($id, $rules['warning_days']);
        $invites = User::referralCount($id);
        $enoughPosts = $likes['posts'] >= $rules['min_posts'];

        $followersOk = $followers >= $rules['min_followers'];
        $likesOk = $enoughPosts && $likes['avg_likes'] >= $rules['min_avg_likes'];
        $invitesOk = $invites >= $rules['min_invites'];
        $warningsOk = $lastWarning === null;
        $meetsRequirements = $followersOk && $likesOk && $invitesOk && $warningsOk;

        $paidActive = VerificationAccess::hasActive($id);
        $fee = $rules['apply_fee'];
        $feeRequired = !$meetsRequirements && $warningsOk;
        $feeOk = !$feeRequired || $paidActive || $fee <= 0;

        $checks = [
            [
                'key'      => 'followers',
                'label'    => t('{n} seguidores o más', ['n' => self::number($rules['min_followers'])]),
                'ok'       => $followersOk,
                'current'  => $followers,
                'required' => $rules['min_followers'],
                'detail'   => $followers === 1
                    ? t('Tienes {n} seguidor.', ['n' => self::number($followers)])
                    : t('Tienes {n} seguidores.', ['n' => self::number($followers)]),
            ],
            [
                'key'      => 'likes',
                'label'    => t('Promedio de {likes} «Me gusta» en tus últimas publicaciones (mínimo {posts})', ['likes' => $rules['min_avg_likes'], 'posts' => $rules['min_posts']]),
                'ok'       => $likesOk,
                'current'  => $likes['avg_likes'],
                'required' => $rules['min_avg_likes'],
                'detail'   => $enoughPosts
                    ? t('Promedio de {likes} en tus últimas {posts} publicaciones.', ['likes' => self::number($likes['avg_likes']), 'posts' => $likes['posts']])
                    : t('Necesitas al menos {min} publicaciones propias (tienes {posts}).', ['min' => $rules['min_posts'], 'posts' => $likes['posts']]),
            ],
            [
                'key'      => 'invites',
                'label'    => t('Compartir TREVIX con al menos {n} amigos (cuentas que se registraron con tu enlace)', ['n' => self::number($rules['min_invites'])]),
                'ok'       => $invitesOk,
                'current'  => $invites,
                'required' => $rules['min_invites'],
                'detail'   => $invites === 1
                    ? t('{n} amigo se registró con tu enlace.', ['n' => self::number($invites)])
                    : t('{n} amigos se registraron con tu enlace.', ['n' => self::number($invites)]),
            ],
            [
                'key'      => 'warnings',
                'label'    => t('Sin advertencias en los últimos {n} días', ['n' => $rules['warning_days']]),
                'ok'       => $warningsOk,
                'current'  => Warning::activeCountSince($id, $rules['warning_days']),
                'required' => 0,
                'detail'   => $lastWarning === null
                    ? t('No tienes advertencias recientes.')
                    : t('Recibiste una advertencia el {date}. Podrás pedirlo desde el {until}.', [
                        'date'  => full_date($lastWarning, false),
                        'until' => full_date(date('Y-m-d H:i:s', strtotime($lastWarning) + $rules['warning_days'] * 86400), false),
                    ]),
            ],
            [
                'key'      => 'fee',
                'label'    => t('{amount} cada {months} meses (solo si no cumples los demás requisitos)', [
                    'amount'  => WalletService::money($fee),
                    'months'  => $rules['paid_months'],
                ]),
                'ok'       => $feeOk,
                'current'  => $paidActive ? 1 : 0,
                'required' => $feeRequired ? 1 : 0,
                'optional' => !$feeRequired,
                'detail'   => !$feeRequired
                    ? t('Cumples los requisitos: no hace falta pagar.')
                    : ($paidActive
                        ? t('Tu acceso de pago está vigente hasta el {date}.', ['date' => full_date((string) VerificationAccess::expiresAt($id), false)])
                        : ($fee <= 0
                            ? t('Puedes enviar la solicitud sin costo adicional.')
                            : t('Sin advertencias recientes: puedes pagar {amount} por {months} meses y enviar la solicitud.', [
                                'amount' => WalletService::money($fee),
                                'months' => $rules['paid_months'],
                            ]))),
            ],
        ];

        return [
            'meets_requirements' => $meetsRequirements,
            'warnings_ok'        => $warningsOk,
            'fee_required'       => $feeRequired,
            'checks'             => $checks,
            'stats'              => [
                'followers' => $followers,
                'avg_likes' => $likes['avg_likes'],
                'posts'     => $likes['posts'],
                'invites'   => $invites,
            ],
        ];
    }

    /** Estado completo para la pantalla de la app. */
    public static function status(array $user): array
    {
        $verified = (bool) $user['is_verified'];
        $eligibility = self::eligibility($user);
        $latest = VerificationRequest::latestFor((int) $user['id']);
        $rules = self::rules();
        $blocked = self::blockedReason($user, $latest, $eligibility);
        $username = (string) $user['username'];
        return [
            'verified'           => $verified,
            'eligible'           => $eligibility['meets_requirements'],
            'meets_requirements' => $eligibility['meets_requirements'],
            'fee_required'       => $eligibility['fee_required'],
            'warnings_ok'        => $eligibility['warnings_ok'],
            'checks'             => $eligibility['checks'],
            'request'            => $latest !== null ? self::presentRequest($latest) : null,
            'can_apply'          => $blocked === null,
            'blocked_reason'     => $blocked,
            'invite_url'         => absolute_url('register.php?ref=' . rawurlencode($username)),
            'paid_access_until'  => VerificationAccess::expiresAt((int) $user['id']),
            'rules'              => [
                'apply_fee'   => WalletService::amount($rules['apply_fee']),
                'paid_months' => $rules['paid_months'],
                'min_invites' => $rules['min_invites'],
            ],
            'categories'         => array_map(static fn ($k, $v) => ['key' => $k, 'label' => t($v)], array_keys(VerificationRequest::CATEGORIES), VerificationRequest::CATEGORIES),
        ];
    }

    /** Envía la solicitud. $input: category, full_name, note. */
    public static function apply(array $user, array $input): array
    {
        $id = (int) $user['id'];
        $eligibility = self::eligibility($user);
        $blocked = self::blockedReason($user, VerificationRequest::latestFor($id), $eligibility);
        if ($blocked !== null) {
            throw new ActionError($blocked, 422, ['form' => $blocked]);
        }

        $category = (string) ($input['category'] ?? '');
        $fullName = Guard::singleLine((string) ($input['full_name'] ?? ''), 200) ?? '';
        $note = Guard::cleanText(trim((string) ($input['note'] ?? '')));
        $errors = [];
        if (!isset(VerificationRequest::CATEGORIES[$category])) {
            $errors['category'] = 'Elige la categoría que mejor te describe.';
        }
        if (mb_strlen($fullName) < 2 || mb_strlen($fullName) > 80) {
            $errors['full_name'] = 'Escribe tu nombre real o el de tu marca (2 a 80 caracteres).';
        } elseif (preg_match('/[<>\p{C}]/u', $fullName)) {
            $errors['full_name'] = 'El nombre tiene caracteres no permitidos.';
        }
        if (mb_strlen($note) > 500) {
            $errors['note'] = 'Cuéntanos en 500 caracteres como máximo.';
        }
        if ($errors !== []) {
            throw ActionError::fields($errors);
        }

        Guard::rateLimit('verification_request', (string) $id, 'Enviaste demasiadas solicitudes. Inténtalo en {min} min.');
        RateLimit::hit('verification_request', (string) $id);

        $rules = self::rules();
        $meets = $eligibility['meets_requirements'];
        $path = 'organic';
        $feeCents = 0;
        $feePaid = false;

        if (!$meets) {
            $path = 'paid';
            $feeCents = $rules['apply_fee'];
            if (!VerificationAccess::hasActive($id) && $feeCents > 0) {
                Database::transaction(static function () use ($user, $id, $feeCents, $rules, &$feePaid): void {
                    Wallet::lock($id);
                    $charged = WalletService::charge($user, $id, $feeCents, 'adjustment', [], t('Acceso anual para solicitud de verificado'));
                    if ($charged['balance'] === null) {
                        throw new ActionError(t('Tu saldo no alcanza: el acceso cuesta {amount}. Recarga tu monedero.', [
                            'amount' => WalletService::money($feeCents),
                        ]), 402);
                    }
                    VerificationAccess::extend($id, $rules['paid_months'], $feeCents);
                    $feePaid = !WalletService::infiniteWallet($user);
                });
            } else {
                $feePaid = VerificationAccess::hasActive($id);
            }
        }

        $stats = $eligibility['stats'];
        VerificationRequest::create(
            $id,
            $category,
            $fullName,
            $note !== '' ? $note : null,
            $stats['followers'],
            $stats['avg_likes'],
            min(255, $stats['posts']),
            $path,
            $feeCents,
            $feePaid
        );
        return self::status($user);
    }

    public static function cancel(array $user): array
    {
        if (!VerificationRequest::cancel((int) $user['id'])) {
            throw new ActionError('No tienes una solicitud en revisión.', 404);
        }
        return self::status($user);
    }

    /** Aprueba la solicitud: pone la insignia y avisa a la persona (solo administradores). */
    public static function approve(array $actor, int $requestId, ?string $note): array
    {
        [$request, $target] = self::pendingRequest($actor, $requestId);
        if (!VerificationRequest::decide($requestId, 'approved', (int) $actor['id'], $note)) {
            throw new DomainException('Esta solicitud ya no está en revisión.');
        }
        if (!(bool) $target['is_verified']) {
            User::setVerified((int) $target['id'], true);
        }
        Notification::notifySystem((int) $target['id'], 'verification_approved', $requestId);
        AuditLog::record((int) $actor['id'], 'verification.approve', 'user', (int) $target['id'], array_filter([
            'username' => $target['username'], 'request' => $requestId, 'note' => $note,
        ]));
        return $request;
    }

    /** Rechaza la solicitud con un motivo que verá la persona (solo administradores). */
    public static function reject(array $actor, int $requestId, string $reason): array
    {
        [$request, $target] = self::pendingRequest($actor, $requestId);
        if (mb_strlen(trim($reason)) < 5) {
            throw new DomainException('Escribe el motivo (al menos 5 caracteres).');
        }
        if (!VerificationRequest::decide($requestId, 'rejected', (int) $actor['id'], $reason)) {
            throw new DomainException('Esta solicitud ya no está en revisión.');
        }
        Notification::notifySystem((int) $target['id'], 'verification_rejected', $requestId);
        AuditLog::record((int) $actor['id'], 'verification.reject', 'user', (int) $target['id'], [
            'username' => $target['username'], 'request' => $requestId, 'note' => $reason,
        ]);
        return $request;
    }

    public static function presentRequest(array $r): array
    {
        return [
            'id'             => (int) $r['id'],
            'category'       => $r['category'],
            'category_label' => VerificationRequest::CATEGORIES[$r['category']] ?? $r['category'],
            'full_name'      => $r['full_name'],
            'note'           => $r['note'],
            'apply_path'     => $r['apply_path'] ?? 'organic',
            'fee_paid'       => (bool) ($r['fee_paid'] ?? false),
            'status'         => $r['status'],
            'status_label'   => VerificationRequest::STATUSES[$r['status']] ?? $r['status'],
            'decision_note'  => $r['decision_note'],
            'created_at'     => $r['created_at'],
            'reviewed_at'    => $r['reviewed_at'],
        ];
    }

    /** Por qué no puede pedirlo ahora (null si puede). */
    private static function blockedReason(array $user, ?array $latest, array $eligibility): ?string
    {
        if ((bool) $user['is_verified']) {
            return t('Tu cuenta ya está verificada.');
        }
        if ($latest !== null && $latest['status'] === 'pending') {
            return t('Tu solicitud está en revisión. Te avisaremos cuando el equipo la revise.');
        }
        $days = self::rules()['reapply_days'];
        if ($latest !== null && $latest['status'] === 'rejected' && $latest['reviewed_at'] !== null
            && strtotime((string) $latest['reviewed_at']) > time() - $days * 86400) {
            return t('Podrás volver a pedirlo desde el {date}.', ['date' => full_date(date('Y-m-d H:i:s', strtotime((string) $latest['reviewed_at']) + $days * 86400), false)]);
        }
        if (!$eligibility['warnings_ok']) {
            return t('Sin advertencias en los últimos {n} días es obligatorio, incluso con la vía de pago.', ['n' => self::rules()['warning_days']]);
        }
        if (!$eligibility['meets_requirements'] && !$eligibility['fee_required']) {
            return t('Aún no cumples todos los requisitos.');
        }
        return null;
    }

    /** @return array{0: array, 1: array} la solicitud pendiente y la cuenta (activa) que la pidió */
    private static function pendingRequest(array $actor, int $requestId): array
    {
        if (!Moderation::isAdmin($actor)) {
            throw new DomainException('Esta acción es exclusiva de los administradores.');
        }
        $request = VerificationRequest::find($requestId);
        if ($request === null) {
            throw new ActionError('Esta solicitud no existe.', 404);
        }
        if ($request['status'] !== 'pending') {
            throw new DomainException('Esta solicitud ya no está en revisión.');
        }
        $target = User::findForAdmin((int) $request['user_id']);
        if ($target === null || $target['status'] !== 'active') {
            throw new DomainException('La cuenta que pidió el verificado ya no está activa.');
        }
        return [$request, $target];
    }

    private static function number(int|float $n): string
    {
        return locale() === 'en' ? number_format($n, 0, '.', ',') : number_format($n, 0, ',', '.');
    }
}