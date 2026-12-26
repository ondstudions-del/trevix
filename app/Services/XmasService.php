<?php
declare(strict_types=1);

namespace Trevix\Services;

use DateTimeImmutable;
use DateTimeZone;
use DomainException;
use Throwable;
use Trevix\Api\Present;
use Trevix\Core\ActionError;
use Trevix\Core\Config;
use Trevix\Core\Database;
use Trevix\Models\AppSetting;
use Trevix\Models\AuditLog;
use Trevix\Models\Block;
use Trevix\Models\RateLimit;
use Trevix\Models\Wallet;
use Trevix\Models\Xmas;

/**
 * REGALOS DE NAVIDAD (web y API).
 *
 * Temporada: del 1 de diciembre al 1 de enero en la zona horaria del panel (xmas_timezone). Cada persona crea un
 * árbol por temporada (también queda como publicación) y los demás dejan regalos pagados con el monedero.
 *
 * Secreto: mientras un regalo está pendiente, a quien lo recibe solo le llega el diseño (para dibujarlo bajo el
 * árbol) y el conteo; nunca el valor, la nota ni quién lo envió. Eso se decide aquí, en el servidor.
 *
 * Dinero: al enviar se descuenta del monedero de quien regala y queda retenido (xmas_ledger «hold»). Solo cuando
 * termina la temporada y quien recibe abre el regalo se acredita el neto (precio − comisión) a su monedero, una sola
 * vez («release» + «commission», con clave única por regalo y tipo). El panel puede reembolsar regalos pendientes.
 */
final class XmasService
{
    public const COLORS = [
        'rojo'     => ['Rojo', '#D62828'],
        'verde'    => ['Verde', '#1F8A4C'],
        'azul'     => ['Azul', '#2563EB'],
        'dorado'   => ['Dorado', '#D4A017'],
        'plateado' => ['Plateado', '#C0C7D0'],
        'morado'   => ['Morado', '#7C3AED'],
        'rosa'     => ['Rosa', '#EC4899'],
        'blanco'   => ['Blanco', '#F4F4F5'],
        'negro'    => ['Negro', '#18181B'],
        'arcoiris' => ['Arcoíris (especial)', '#F43F5E'],
        'aurora'   => ['Aurora (especial)', '#22D3EE'],
    ];

    public const SIZES = [
        'pequeno'     => ['Pequeño', 0.75],
        'mediano'     => ['Mediano', 1.0],
        'grande'      => ['Grande', 1.3],
        'extragrande' => ['Extragrande', 1.65],
    ];

    public const TEXTURES = [
        'brillante'   => 'Papel brillante',
        'mate'        => 'Papel mate',
        'metalizado'  => 'Metalizado',
        'holografico' => 'Holográfico',
        'navideno'    => 'Textura navideña',
        'especial'    => 'Diseño especial',
    ];

    public const BOWS = [
        'clasico'   => 'Clásico',
        'doble'     => 'Doble',
        'elegante'  => 'Elegante',
        'brillante' => 'Brillante',
        'navideno'  => 'Navideño',
        'premium'   => 'Premium',
    ];

    /** Palabras que siempre bloquean una nota (además de las del panel). */
    private const BLOCKED = ['hijueputa', 'hijo de puta', 'malparido', 'gonorrea', 'puta', 'marica', 'pendejo', 'idiota',
        'estupido', 'estúpido', 'imbecil', 'imbécil', 'perra', 'zorra', 'mierda', 'fuck', 'bitch', 'nigger', 'retrasado'];

    /** Regalos que se dibujan bajo el árbol (el conteo sí es el total). */
    private const TREE_RENDER_LIMIT = 240;

    // -------------------------------------------------------------------------
    // Temporada
    // -------------------------------------------------------------------------

    public static function timezone(): DateTimeZone
    {
        try {
            return new DateTimeZone(AppSetting::get('xmas_timezone') ?: 'America/Bogota');
        } catch (Throwable) {
            return new DateTimeZone('America/Bogota');
        }
    }

    /** Hora actual del servidor en la zona de la temporada (la del teléfono nunca cuenta). */
    public static function now(): DateTimeImmutable
    {
        return new DateTimeImmutable('now', self::timezone());
    }

    /** Temporada vigente o la última que empezó; en diciembre se crea sola con las fechas por defecto. */
    public static function season(): ?array
    {
        static $memo = false;
        if ($memo !== false) {
            return $memo;
        }
        $now = self::now();
        $year = (int) $now->format('Y');
        if ((int) $now->format('n') === 12 && Xmas::seasonByYear($year) === null) {
            Xmas::createSeason($year, $year . '-12-01 00:00:00', ($year + 1) . '-01-01 00:00:00');
        }
        $season = Xmas::latestStarted($now->format('Y-m-d H:i:s'));
        if ($season !== null) {
            self::maybeNotifyOpening($season);
        }
        return $memo = $season;
    }

    /** active (se pueden dejar regalos), opening (terminó: se abren), upcoming o disabled. */
    public static function state(?array $season): string
    {
        if ($season === null || !AppSetting::flag('xmas_enabled') || !(bool) $season['is_enabled']) {
            return 'disabled';
        }
        $now = self::now()->format('Y-m-d H:i:s');
        if ($now < (string) $season['starts_at']) {
            return 'upcoming';
        }
        return $now < (string) $season['ends_at'] ? 'active' : 'opening';
    }

    private static function localTime(string $value): DateTimeImmutable
    {
        return new DateTimeImmutable($value, self::timezone());
    }

    /** Lo que la app y la web necesitan saber de la temporada: estado, fechas, catálogo y opciones. */
    public static function seasonInfo(?array $season = null): array
    {
        $season ??= self::season();
        $state = self::state($season);
        $now = self::now();
        $ends = $season !== null ? self::localTime((string) $season['ends_at']) : null;
        $secondsToOpen = $ends !== null ? max(0, $ends->getTimestamp() - $now->getTimestamp()) : 0;
        return [
            'id'              => $season !== null ? (int) $season['id'] : null,
            'year'            => $season !== null ? (int) $season['year'] : null,
            'status'          => $state,
            'status_label'    => t(match ($state) {
                'active'   => 'Temporada activa',
                'opening'  => '¡Es hora de abrir los regalos!',
                'upcoming' => 'Muy pronto',
                default    => 'Temporada cerrada',
            }),
            'starts_at'       => $season !== null ? self::localTime((string) $season['starts_at'])->format(DATE_ATOM) : null,
            'ends_at'         => $ends?->format(DATE_ATOM),
            'timezone'        => self::timezone()->getName(),
            'server_time'     => $now->format(DATE_ATOM),
            'seconds_to_open' => $state === 'active' ? $secondsToOpen : 0,
            'days_remaining'  => $state === 'active' ? (int) ceil($secondsToOpen / 86400) : 0,
            'can_send'        => $state === 'active',
            'can_open'        => $state === 'opening',
            'prices'          => array_map([WalletService::class, 'amount'], self::prices()),
            'commission'      => self::commissionPct(),
            'note_max'        => self::noteMax(),
            'batch_max'       => self::batchMax(),
            'options'         => self::options(),
        ];
    }

    /** Precios válidos en centavos (lo que diga el panel; si está mal escrito, los de siempre). */
    public static function prices(): array
    {
        $out = [];
        foreach (explode(',', AppSetting::get('xmas_prices')) as $raw) {
            $cents = WalletService::parseAmount(trim($raw));
            if ($cents !== null && $cents >= 1 && $cents <= 100000) {
                $out[] = $cents;
            }
        }
        $out = array_values(array_unique($out));
        sort($out);
        return $out !== [] ? $out : [20, 50, 100, 150, 200, 300, 400, 500];
    }

    public static function commissionPct(): int
    {
        return max(0, min(90, (int) AppSetting::get('xmas_commission')));
    }

    public static function noteMax(): int
    {
        return max(20, min(500, (int) AppSetting::get('xmas_note_max') ?: 200));
    }

    public static function batchMax(): int
    {
        return max(1, min(50, (int) Config::get('app.limits.xmas_batch_max', 20)));
    }

    /** @return list<string> claves apagadas en el panel («color:negro», «bow:premium»…). */
    private static function disabledOptions(): array
    {
        return array_values(array_filter(array_map('trim', explode(',', AppSetting::get('xmas_disabled_options')))));
    }

    /** Personalizaciones disponibles, con su nombre y (en colores) el tono para el 3D. */
    public static function options(bool $includeDisabled = false): array
    {
        $off = $includeDisabled ? [] : self::disabledOptions();
        $list = static function (string $kind, array $items, callable $map) use ($off): array {
            $out = [];
            foreach ($items as $key => $item) {
                if (!in_array($kind . ':' . $key, $off, true)) {
                    $out[] = ['key' => $key] + $map($item);
                }
            }
            return $out;
        };
        return [
            'colors'   => $list('color', self::COLORS, static fn (array $c): array => ['label' => t($c[0]), 'hex' => $c[1]]),
            'sizes'    => $list('size', self::SIZES, static fn (array $s): array => ['label' => t($s[0]), 'scale' => $s[1]]),
            'textures' => $list('texture', self::TEXTURES, static fn (string $l): array => ['label' => t($l)]),
            'bows'     => $list('bow', self::BOWS, static fn (string $l): array => ['label' => t($l)]),
        ];
    }

    private static function optionAllowed(string $kind, string $key, array $catalog): bool
    {
        return array_key_exists($key, $catalog) && !in_array($kind . ':' . $key, self::disabledOptions(), true);
    }

    /** Neto para quien recibe: precio menos la comisión de TREVIX. */
    public static function net(int $price, int $pct): int
    {
        return max(0, $price - (int) round($price * $pct / 100));
    }

    // -------------------------------------------------------------------------
    // Árbol
    // -------------------------------------------------------------------------

    /**
     * Crea el árbol de la temporada y su publicación especial (mensaje + portada opcional).
     *
     * @param list<array> $files MediaUpload::collect('media') (solo se usa la primera imagen)
     */
    public static function createTree(array $user, string $message, array $files, string $visibility = 'public'): array
    {
        $uid = (int) $user['id'];
        $season = self::season();
        if (self::state($season) !== 'active') {
            throw new ActionError('Los árboles de Navidad se crean del 1 de diciembre al 1 de enero.', 422);
        }
        $existing = Xmas::treeOf($uid, (int) $season['id']);
        if ($existing !== null) {
            return self::treeView($user, (int) $existing['id']) + ['already' => true];
        }
        Guard::rateLimit('xmas_tree', (string) $uid, 'Intentaste crear muchos árboles seguidos. Inténtalo en {min} min.');
        $message = Guard::cleanText($message);
        if (mb_strlen($message) > 500) {
            throw ActionError::field('message', 'El mensaje puede tener hasta 500 caracteres.');
        }
        if ($message === '') {
            $message = t('¡Déjame un regalo bajo mi árbol de Navidad!');
        }
        $files = array_slice(array_values($files), 0, 1);
        RateLimit::hit('xmas_tree', (string) $uid);

        $post = PostService::create($user, [
            'format'     => 'post',
            'visibility' => in_array($visibility, ['public', 'followers'], true) ? $visibility : 'public',
            'body'       => $message . "\n\n#RegalosDeNavidad",
        ], $files);
        $postId = (int) $post['id'];
        $cover = (string) (Database::connection()->query('SELECT path FROM post_media WHERE post_id = ' . $postId . " AND type = 'image' ORDER BY position LIMIT 1")->fetchColumn() ?: '');
        try {
            $treeId = Xmas::createTree((int) $season['id'], $uid, $postId, $message, $cover !== '' ? $cover : null);
        } catch (\PDOException $e) {
            if ($e->getCode() !== '23000') {
                throw $e;
            }
            PostService::delete($uid, $postId);
            $existing = Xmas::treeOf($uid, (int) $season['id']);
            return self::treeView($user, (int) ($existing['id'] ?? 0)) + ['already' => true];
        }
        return self::treeView($user, $treeId) + ['already' => false];
    }

    public static function myTree(array $user): ?array
    {
        $season = self::season();
        if ($season === null) {
            return null;
        }
        $tree = Xmas::treeOf((int) $user['id'], (int) $season['id']);
        return $tree !== null ? self::treeView($user, (int) $tree['id']) : null;
    }

    private static function presentUser(array $r): ?array
    {
        if (empty($r['u_id'])) {
            return null;
        }
        return Present::user([
            'id' => $r['u_id'], 'username' => $r['u_username'], 'display_name' => $r['u_display_name'],
            'avatar_path' => $r['u_avatar_path'], 'is_verified' => $r['u_is_verified'],
        ]);
    }

    /**
     * Árbol para la vista 3D. Quien recibe ve el diseño de cada regalo pendiente pero no su valor, nota ni remitente;
     * quien envió ve los suyos completos; tras abrirlos, el dueño ve todo.
     */
    public static function treeView(?array $viewer, int $treeId): array
    {
        $tree = Xmas::tree($treeId);
        if ($tree === null) {
            throw new ActionError('Este árbol de Navidad no existe.', 404);
        }
        $viewerId = (int) ($viewer['id'] ?? 0);
        $ownerId = (int) $tree['user_id'];
        if ($viewerId > 0 && $viewerId !== $ownerId && self::blocked($viewerId, $ownerId)) {
            throw new ActionError('Este árbol de Navidad no existe.', 404);
        }
        $season = Xmas::season((int) $tree['season_id']);
        $info = self::seasonInfo($season);
        $isOwner = $viewerId === $ownerId;
        $gifts = array_map(
            static fn (array $g): array => self::presentGift($g, $viewerId, $isOwner),
            Xmas::giftsOfTree($treeId, self::TREE_RENDER_LIMIT)
        );
        $stats = Xmas::treeStats($treeId);
        $isCurrent = (int) $tree['season_id'] === (int) (self::season()['id'] ?? 0);
        return [
            'tree' => [
                'id'          => (int) $tree['id'],
                'message'     => (string) ($tree['message'] ?? ''),
                'cover_url'   => Present::file($tree['cover_path'] ?? null),
                'post_id'     => $tree['post_id'] !== null ? (int) $tree['post_id'] : null,
                'owner'       => self::presentUser($tree),
                'is_owner'    => $isOwner,
                'season_year' => (int) $tree['season_year'],
                'is_current'  => $isCurrent,
                'web_url'     => absolute_url('xmas.php', ['tree' => (int) $tree['id']]),
            ],
            'season' => $info,
            'stats'  => self::presentStats($stats, $info, $isOwner),
            'gifts'  => $gifts,
            'can_send' => $info['can_send'] && $viewerId > 0 && !$isOwner,
        ];
    }

    /** Cifras visibles: el total recaudado solo aparece con lo ya abierto, y solo para el dueño. */
    private static function presentStats(array $s, array $info, bool $isOwner): array
    {
        return [
            'gifts'          => (int) ($s['gifts'] ?? 0),
            'participants'   => (int) ($s['participants'] ?? 0),
            'opened'         => (int) ($s['opened'] ?? 0),
            'pending'        => (int) ($s['pending'] ?? 0),
            'days_remaining' => $info['days_remaining'],
            'status'         => $info['status'],
            'status_label'   => $info['status_label'],
            'raised'         => $isOwner && (int) ($s['opened'] ?? 0) > 0 ? WalletService::amount((int) $s['net_opened']) : null,
            'raised_gross'   => $isOwner && (int) ($s['opened'] ?? 0) > 0 ? WalletService::amount((int) $s['gross_opened']) : null,
        ];
    }

    /**
     * Un regalo según quién mira. Pendiente y visto por el dueño (o por terceros): solo diseño.
     * El remitente siempre ve lo suyo; el dueño ve todo una vez abierto.
     */
    public static function presentGift(array $g, int $viewerId, bool $viewerIsRecipient): array
    {
        $status = (string) $g['status'];
        $mine = $viewerId > 0 && (int) ($g['sender_id'] ?? 0) === $viewerId;
        $revealed = $mine || ($viewerIsRecipient && $status === 'credited');
        $out = [
            'id'      => (int) $g['id'],
            'tree_id' => (int) $g['tree_id'],
            'color'   => (string) $g['color'],
            'hex'     => self::COLORS[$g['color']][1] ?? '#D62828',
            'size'    => (string) $g['size'],
            'scale'   => self::SIZES[$g['size']][1] ?? 1.0,
            'texture' => (string) $g['texture'],
            'bow'     => (string) $g['bow'],
            'status'  => $status === 'credited' || $status === 'opened' ? 'opened' : $status,
            'mine'    => $mine,
            'created_at' => Present::date($g['created_at']),
        ];
        if ($revealed) {
            $price = (int) $g['price_cents'];
            $net = (int) $g['net_cents'];
            $out += [
                'sender'       => $mine && !$viewerIsRecipient ? null : self::presentUser($g),
                'note'         => $g['note'],
                'price'        => WalletService::amount($price),
                'commission'   => WalletService::amount($price - $net),
                'commission_pct' => (int) $g['commission_pct'],
                'net'          => WalletService::amount($net),
                'is_demo'      => (bool) $g['is_demo'],
                'opened_at'    => Present::date($g['opened_at'] ?? null),
            ];
        }
        return $out;
    }

    // -------------------------------------------------------------------------
    // Enviar
    // -------------------------------------------------------------------------

    /**
     * Deja uno o varios regalos bajo un árbol. $items: [{price_cents, color, size, texture, bow, note}].
     * $batchKey (32 hex de la app) hace que un reintento no cobre dos veces.
     */
    public static function send(array $user, int $treeId, array $items, string $batchKey): array
    {
        $uid = (int) $user['id'];
        Guard::verifiedEmail($user);
        Guard::assertAllowed($user, 'gifts');
        if (!preg_match('/^[a-f0-9]{32}$/', $batchKey)) {
            throw ActionError::field('batch_key', 'Falta la clave del envío. Actualiza la app.');
        }
        $already = Xmas::giftsOfBatch($uid, $batchKey);
        if ($already !== []) {
            return self::sendResult($user, $already, true);
        }

        $tree = Xmas::tree($treeId);
        if ($tree === null) {
            throw new ActionError('Este árbol de Navidad no existe.', 404);
        }
        $ownerId = (int) $tree['user_id'];
        if ($ownerId === $uid) {
            throw new ActionError('No puedes dejarte regalos en tu propio árbol.', 422);
        }
        if (self::blocked($uid, $ownerId)) {
            throw new ActionError('Este árbol de Navidad no existe.', 404);
        }
        $season = Xmas::season((int) $tree['season_id']);
        if (self::state($season) !== 'active') {
            throw new ActionError('La temporada de regalos terminó: ya no se pueden dejar regalos en este árbol.', 422);
        }
        $items = array_values(array_filter($items, 'is_array'));
        if ($items === [] || count($items) > self::batchMax()) {
            throw ActionError::field('items', t('Puedes dejar de 1 a {n} regalos por envío.', ['n' => self::batchMax()]));
        }

        $prices = self::prices();
        $pct = self::commissionPct();
        $noteMax = self::noteMax();
        $clean = [];
        $total = 0;
        foreach ($items as $i => $item) {
            $price = (int) ($item['price_cents'] ?? 0);
            if (!in_array($price, $prices, true)) {
                throw ActionError::field('items', 'Ese valor de regalo no existe. Actualiza la app.');
            }
            $color = (string) ($item['color'] ?? '');
            $size = (string) ($item['size'] ?? '');
            $texture = (string) ($item['texture'] ?? '');
            $bow = (string) ($item['bow'] ?? '');
            if (!self::optionAllowed('color', $color, self::COLORS) || !self::optionAllowed('size', $size, self::SIZES)
                || !self::optionAllowed('texture', $texture, self::TEXTURES) || !self::optionAllowed('bow', $bow, self::BOWS)) {
                throw ActionError::field('items', 'Esa personalización no está disponible. Actualiza la app.');
            }
            $note = Guard::cleanText((string) ($item['note'] ?? ''));
            if (mb_strlen($note) > $noteMax) {
                throw ActionError::field('note', t('La nota puede tener hasta {n} caracteres.', ['n' => $noteMax]));
            }
            if ($note !== '' && self::noteBlocked($note)) {
                throw ActionError::field('note', 'Tu nota tiene palabras que no están permitidas. Escríbela con cariño.');
            }
            $clean[] = [
                'batch_index' => $i, 'price_cents' => $price, 'net_cents' => self::net($price, $pct),
                'color' => $color, 'size' => $size, 'texture' => $texture, 'bow' => $bow,
                'note' => $note !== '' ? $note : null, 'note_flagged' => $note !== '' && self::noteSuspicious($note),
            ];
            $total += $price;
        }

        Guard::rateLimit('xmas_send', (string) $uid, 'Dejaste muchos regalos seguidos. Inténtalo en {min} min.');
        RateLimit::hit('xmas_send', (string) $uid);

        try {
            $ids = Database::transaction(static function () use ($user, $uid, $ownerId, $tree, $clean, $total, $pct, $batchKey): array {
                Wallet::lock($uid);
                $charged = WalletService::charge($user, $uid, $total, 'xmas_gift_sent', ['counterpart_id' => $ownerId],
                    count($clean) > 1 ? t('{n} regalos de Navidad', ['n' => count($clean)]) : t('Regalo de Navidad'));
                if ($charged['balance'] === null) {
                    throw new ActionError(t('Tu saldo no alcanza: el total es {price}. Recarga tu monedero.', ['price' => WalletService::money($total)]), 402);
                }
                $txId = $charged['demo'] ? null : Xmas::lastWalletTx();
                $ids = [];
                foreach ($clean as $c) {
                    $id = Xmas::insertGift($c + [
                        'season_id' => (int) $tree['season_id'], 'tree_id' => (int) $tree['id'], 'sender_id' => $uid,
                        'recipient_id' => $ownerId, 'batch_key' => $batchKey, 'commission_pct' => $pct, 'is_demo' => $charged['demo'],
                    ]);
                    if (!$charged['demo']) {
                        Xmas::ledger($id, $uid, 'hold', (int) $c['price_cents'], $txId);
                    }
                    $ids[] = $id;
                }
                Xmas::bumpTreeCount((int) $tree['id'], count($clean));
                return $ids;
            });
        } catch (\PDOException $e) {
            if ($e->getCode() !== '23000') {
                throw $e;
            }
            $ids = [];
        }
        $gifts = Xmas::giftsOfBatch($uid, $batchKey);
        if ($gifts === []) {
            throw new ActionError('No se pudo dejar el regalo. Inténtalo de nuevo.', 500);
        }
        if ($ids !== []) {
            self::notifyReceived($ownerId, $uid, (int) $ids[0]);
        }
        return self::sendResult($user, $gifts, $ids === []);
    }

    private static function sendResult(array $user, array $gifts, bool $repeated): array
    {
        $uid = (int) $user['id'];
        $total = array_sum(array_map(static fn (array $g): int => (int) $g['price_cents'], $gifts));
        return [
            'message'  => count($gifts) > 1
                ? t('¡Dejaste {n} regalos bajo el árbol!', ['n' => count($gifts)])
                : t('¡Dejaste tu regalo bajo el árbol!'),
            'repeated' => $repeated,
            'total'    => WalletService::amount($total),
            'gifts'    => array_map(static fn (array $g): array => self::presentGift($g, $uid, false), $gifts),
            'balance'  => WalletService::amount(WalletService::balanceCents($user, $uid)),
        ];
    }

    private static function blockedWords(): array
    {
        $extra = array_filter(array_map(static fn (string $w): string => mb_strtolower(trim($w)), explode(',', AppSetting::get('xmas_blocked_words'))));
        return array_values(array_unique(array_merge(self::BLOCKED, $extra)));
    }

    private static function normalize(string $text): string
    {
        $text = mb_strtolower($text);
        return strtr($text, ['0' => 'o', '1' => 'i', '3' => 'e', '4' => 'a', '5' => 's', '@' => 'a', '$' => 's']);
    }

    /** Insultos: la nota no se guarda. */
    public static function noteBlocked(string $note): bool
    {
        $text = ' ' . preg_replace('/[^\p{L}\p{N} ]+/u', ' ', self::normalize($note)) . ' ';
        foreach (self::blockedWords() as $word) {
            if ($word !== '' && str_contains($text, ' ' . $word . ' ')) {
                return true;
            }
        }
        return false;
    }

    /** Enlaces, teléfonos o correos: se guarda, pero el panel la revisa antes de la apertura. */
    public static function noteSuspicious(string $note): bool
    {
        return (bool) preg_match('~(https?://|www\.|\.com\b|\.co\b|@[a-z0-9_]{3,}\.|\b\d{7,}\b|wa\.me|t\.me)~i', $note);
    }

    /**
     * Aviso de regalo recibido: sin valor ni nota. Si la misma persona ya avisó hace poco y no se ha leído,
     * no se repite (evita inundar de avisos con muchos regalos seguidos).
     */
    private static function notifyReceived(int $recipientId, int $senderId, int $giftId): void
    {
        $recent = (bool) self::scalar(
            "SELECT 1 FROM notifications WHERE user_id = ? AND actor_id = ? AND type = 'xmas_gift' AND read_at IS NULL
             AND created_at >= (NOW() - INTERVAL 10 MINUTE) LIMIT 1",
            [$recipientId, $senderId]
        );
        if ($recent) {
            return;
        }
        try {
            $created = self::exec(
                "INSERT INTO notifications (user_id, actor_id, type, ref_id)
                 SELECT id, ?, 'xmas_gift', ? FROM users WHERE id = ? AND status = 'active'",
                [$senderId, $giftId, $recipientId]
            );
            if ($created > 0) {
                PushNotifier::user($recipientId);
            }
        } catch (Throwable $e) {
            error_log('[Navidad] Aviso de regalo: ' . $e->getMessage());
        }
    }

    /** Al terminar la temporada, una sola vez: «¡ES HORA DE ABRIR TUS REGALOS!» a quien tenga regalos. */
    private static function maybeNotifyOpening(array $season): void
    {
        if ($season['opened_notified_at'] !== null || self::state($season) !== 'opening') {
            return;
        }
        if (!Xmas::claimOpenNotice((int) $season['id'])) {
            return;
        }
        try {
            $users = Xmas::recipientsWithPending((int) $season['id']);
            foreach (array_chunk($users, 200) as $chunk) {
                self::exec(
                    "INSERT INTO notifications (user_id, actor_id, type, ref_id)
                     SELECT id, NULL, 'xmas_open', ? FROM users WHERE status = 'active' AND id IN (" . implode(',', array_fill(0, count($chunk), '?')) . ')',
                    array_merge([(int) $season['id']], $chunk)
                );
            }
            foreach (array_slice($users, 0, 1000) as $u) {
                PushNotifier::user($u);
            }
        } catch (Throwable $e) {
            error_log('[Navidad] Aviso de apertura: ' . $e->getMessage());
        }
    }

    private static function blocked(int $a, int $b): bool
    {
        return Block::exists($a, $b) || Block::exists($b, $a);
    }

    private static function exec(string $sql, array $params): int
    {
        $stmt = Database::connection()->prepare($sql);
        $stmt->execute($params);
        return $stmt->rowCount();
    }

    private static function scalar(string $sql, array $params): mixed
    {
        $stmt = Database::connection()->prepare($sql);
        $stmt->execute($params);
        return $stmt->fetchColumn();
    }

    // -------------------------------------------------------------------------
    // Abrir
    // -------------------------------------------------------------------------

    /** Abre un regalo propio cuando la temporada terminó y acredita el neto al monedero (una sola vez). */
    public static function open(array $user, int $giftId): array
    {
        $uid = (int) $user['id'];
        Guard::rateLimit('xmas_open', (string) $uid, 'Abriste muchos regalos seguidos. Espera {min} min.');
        $gift = Xmas::gift($giftId);
        if ($gift === null || (int) $gift['recipient_id'] !== $uid) {
            throw new ActionError('Este regalo no existe.', 404);
        }
        $season = Xmas::season((int) $gift['season_id']);
        $state = self::state($season);
        if ($season === null || self::now()->format('Y-m-d H:i:s') < (string) $season['ends_at']) {
            throw new ActionError('Todavía no: los regalos se abren cuando termine la temporada.', 423);
        }
        if ($state === 'disabled' && (int) ($season['is_enabled'] ?? 1) === 0) {
            throw new ActionError('La apertura de regalos está en pausa. Inténtalo más tarde.', 423);
        }
        RateLimit::hit('xmas_open', (string) $uid);

        $fresh = Database::transaction(static function () use ($giftId, $uid): bool {
            $g = Xmas::gift($giftId, true);
            if ($g === null || $g['status'] === 'refunded') {
                throw new ActionError('Este regalo fue reembolsado a quien lo envió.', 410);
            }
            if ($g['status'] === 'credited') {
                return false;
            }
            if (!Xmas::markCredited($giftId)) {
                return false;
            }
            $price = (int) $g['price_cents'];
            $net = (int) $g['net_cents'];
            if (!(bool) $g['is_demo']) {
                Wallet::lock($uid);
                $txId = null;
                if ($net > 0) {
                    Wallet::apply($uid, $net, 'xmas_gift_opened', array_filter(['counterpart_id' => $g['sender_id'] !== null ? (int) $g['sender_id'] : null]), t('Regalo de Navidad'));
                    $txId = Xmas::lastWalletTx();
                }
                Xmas::ledger($giftId, $uid, 'release', $net, $txId);
                Xmas::ledger($giftId, null, 'commission', $price - $net, null);
            }
            return true;
        });
        $gift = Xmas::gift($giftId);
        return [
            'already' => !$fresh,
            'gift'    => self::presentGift($gift, $uid, true),
            'balance' => WalletService::amount(WalletService::balanceCents($user, $uid)),
            'message' => $fresh
                ? ((bool) $gift['is_demo']
                    ? t('Regalo de demostración: no mueve dinero real.')
                    : t('¡Se acreditaron {amount} a tu monedero!', ['amount' => WalletService::money((int) $gift['net_cents'])]))
                : t('Este regalo ya estaba abierto.'),
        ];
    }

    // -------------------------------------------------------------------------
    // Listas e historial
    // -------------------------------------------------------------------------

    public static function received(array $user, ?int $seasonId, int $before): array
    {
        $uid = (int) $user['id'];
        $page = Xmas::received($uid, $seasonId, $before, 30);
        return [
            'items' => array_map(static fn (array $g): array => self::presentGift($g, $uid, true), $page['items']),
            'next'  => $page['hasMore'] && $page['items'] !== [] ? ['before' => (int) end($page['items'])['id']] : null,
        ];
    }

    public static function sent(array $user, int $before): array
    {
        $uid = (int) $user['id'];
        $page = Xmas::sent($uid, $before, 30);
        return [
            'items' => array_map(static function (array $g) use ($uid): array {
                $out = self::presentGift($g, $uid, false);
                $out['recipient'] = self::presentUser($g);
                $out['tree_id'] = (int) $g['tree_id'];
                $out['status_label'] = t(Xmas::STATUSES[$g['status']] ?? $g['status']);
                return $out;
            }, $page['items']),
            'next'  => $page['hasMore'] && $page['items'] !== [] ? ['before' => (int) end($page['items'])['id']] : null,
        ];
    }

    /** Recuerdos: los árboles de temporadas pasadas con lo recibido (solo lo ya abierto muestra dinero). */
    public static function memories(array $user): array
    {
        $current = (int) (self::season()['id'] ?? 0);
        $out = [];
        foreach (Xmas::treesOf((int) $user['id']) as $t) {
            $s = Xmas::treeStats((int) $t['id']);
            $out[] = [
                'tree_id'      => (int) $t['id'],
                'year'         => (int) $t['season_year'],
                'is_current'   => (int) $t['season_id'] === $current,
                'message'      => (string) ($t['message'] ?? ''),
                'cover_url'    => Present::file($t['cover_path'] ?? null),
                'gifts'        => (int) ($s['gifts'] ?? 0),
                'participants' => (int) ($s['participants'] ?? 0),
                'opened'       => (int) ($s['opened'] ?? 0),
                'pending'      => (int) ($s['pending'] ?? 0),
                'raised'       => (int) ($s['opened'] ?? 0) > 0 ? WalletService::amount((int) $s['net_opened']) : null,
            ];
        }
        return $out;
    }

    /** Datos del árbol para la tarjeta del feed (sin nada secreto). */
    public static function postCard(array $row): array
    {
        $season = ['starts_at' => $row['starts_at'], 'ends_at' => $row['ends_at'], 'is_enabled' => 1];
        return [
            'tree_id'     => (int) $row['id'],
            'gifts_count' => (int) $row['gifts_count'],
            'season_year' => (int) $row['season_year'],
            'status'      => self::state($season),
        ];
    }

    // -------------------------------------------------------------------------
    // Panel
    // -------------------------------------------------------------------------

    /** Reembolsa un regalo pendiente a quien lo envió (reclamos, fraude o errores). */
    public static function refund(array $actor, int $giftId, string $reason): array
    {
        WalletService::assertAdmin($actor);
        $reason = Guard::singleLine($reason, 255) ?? '';
        if (mb_strlen($reason) < 5) {
            throw new DomainException('Escribe el motivo del reembolso (al menos 5 caracteres).');
        }
        $gift = Database::transaction(static function () use ($giftId, $reason): array {
            $g = Xmas::gift($giftId, true);
            if ($g === null) {
                throw new DomainException('Este regalo no existe.');
            }
            if ($g['status'] !== 'pending') {
                throw new DomainException('Solo se reembolsan regalos sin abrir.');
            }
            Xmas::markRefunded($giftId, $reason);
            Xmas::bumpTreeCount((int) $g['tree_id'], -1);
            if (!(bool) $g['is_demo'] && $g['sender_id'] !== null) {
                Wallet::lock((int) $g['sender_id']);
                Wallet::apply((int) $g['sender_id'], (int) $g['price_cents'], 'xmas_gift_refund', [], $reason);
                Xmas::ledger($giftId, (int) $g['sender_id'], 'refund', (int) $g['price_cents'], Xmas::lastWalletTx());
            }
            return $g;
        });
        AuditLog::record((int) $actor['id'], 'xmas.refund', 'user', $gift['sender_id'] !== null ? (int) $gift['sender_id'] : null, [
            'gift' => $giftId, 'amount' => WalletService::money((int) $gift['price_cents']), 'note' => $reason,
        ]);
        return $gift;
    }

    /** Guarda fechas y estado de una temporada (hora local de xmas_timezone). */
    public static function saveSeason(array $actor, int $seasonId, string $startsAt, string $endsAt, bool $enabled): void
    {
        WalletService::assertAdmin($actor);
        $parse = static function (string $v): string {
            $d = DateTimeImmutable::createFromFormat('Y-m-d\TH:i', trim($v), self::timezone())
                ?: DateTimeImmutable::createFromFormat('Y-m-d H:i:s', trim($v), self::timezone());
            if ($d === false) {
                throw new DomainException('Escribe fechas válidas.');
            }
            return $d->format('Y-m-d H:i:s');
        };
        $start = $parse($startsAt);
        $end = $parse($endsAt);
        if ($end <= $start) {
            throw new DomainException('La apertura debe ser después del inicio.');
        }
        if (Xmas::season($seasonId) === null) {
            throw new DomainException('Esa temporada no existe.');
        }
        Xmas::updateSeason($seasonId, $start, $end, $enabled);
        AuditLog::record((int) $actor['id'], 'xmas.season', 'settings', null, ['season' => $seasonId, 'starts' => $start, 'ends' => $end, 'enabled' => $enabled]);
    }

    public static function createSeason(array $actor, int $year): int
    {
        WalletService::assertAdmin($actor);
        if ($year < 2020 || $year > 2100) {
            throw new DomainException('Escribe un año válido.');
        }
        $id = Xmas::createSeason($year, $year . '-12-01 00:00:00', ($year + 1) . '-01-01 00:00:00');
        AuditLog::record((int) $actor['id'], 'xmas.season_create', 'settings', null, ['year' => $year]);
        return $id;
    }
}
