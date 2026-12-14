<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Services\Mentions;
use Trevix\Services\PushNotifier;

/**
 * Notificaciones de actividad. Nunca se avisa a uno mismo, ni a cuentas inactivas, ni entre cuentas
 * bloqueadas, ni de tipos que la persona desactivó en Configuración. Repetir una acción (seguir, dar
 * me gusta) reemplaza el aviso anterior en lugar de duplicarlo, y deshacerla lo retira.
 * Las solicitudes de seguimiento no se guardan aquí: se leen en vivo de follow_requests.
 */
final class Notification extends Model
{
    /** Tipos que muestra la pestaña "Menciones". */
    public const MENTION_TYPES = ['mention', 'reply', 'comment'];

    /** Foto de perfil/portada: ref_id = 1 avatar, 2 cover. */
    public static function notifyProfilePhoto(int $userId, int $actorId, string $type, string $kind): bool
    {
        if (!in_array($type, ['profile_photo_like', 'profile_photo_comment'], true)) {
            return false;
        }
        $refId = $kind === 'cover' ? 2 : 1;
        $column = User::NOTIFY_COLUMNS[$type] ?? null;
        if ($column === null || $userId === $actorId || $userId < 1 || $actorId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.$column = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed) {
            return false;
        }
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND actor_id = ? AND type = ? AND ref_id <=> ?',
            [$userId, $actorId, $type, $refId]
        );
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id) VALUES (?, ?, ?, ?)',
            [$userId, $actorId, $type, $refId]
        );
        PushNotifier::user($userId);
        return true;
    }

    /** Sugerencia de amistad periódica (como máximo un aviso sin leer de este tipo). */
    public static function notifySuggestUser(int $userId, int $actorId): bool
    {
        if ($userId === $actorId || $userId < 1 || $actorId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_suggestions = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed) {
            return false;
        }
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND read_at IS NULL', [$userId, 'suggest_user']);
        self::removeRef($userId, $actorId, 'suggest_user', null);
        $created = self::execute(
            'INSERT INTO notifications (user_id, actor_id, type) VALUES (?, ?, ?)',
            [$userId, $actorId, 'suggest_user']
        );
        if ($created < 1) {
            return false;
        }
        PushNotifier::user($userId);
        return true;
    }

    /** Sugerencia de comunidad periódica. */
    public static function notifySuggestCommunity(int $userId, int $communityId, int $ownerId): bool
    {
        if ($userId < 1 || $communityId < 1 || $ownerId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_suggestions = 1
               AND EXISTS (SELECT 1 FROM communities c WHERE c.id = ? AND c.status = 'active' AND c.visibility = 'public')
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $communityId, $ownerId, $ownerId]
        );
        if (!$allowed) {
            return false;
        }
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND read_at IS NULL', [$userId, 'suggest_community']);
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND type = ? AND community_id = ?',
            [$userId, 'suggest_community', $communityId]
        );
        $created = self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, community_id) VALUES (?, ?, ?, ?)',
            [$userId, $ownerId, 'suggest_community', $communityId]
        );
        if ($created < 1) {
            return false;
        }
        PushNotifier::user($userId);
        return true;
    }

    /** Crea el aviso si corresponde. Devuelve true si se creó. */
    public static function notify(
        int $userId,
        int $actorId,
        string $type,
        ?int $postId = null,
        ?int $commentId = null,
        ?int $communityId = null
    ): bool {
        $column = User::NOTIFY_COLUMNS[$type] ?? null;
        if ($column === null || $userId === $actorId || $userId < 1 || $actorId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.$column = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed) {
            return false;
        }
        self::remove($userId, $actorId, $type, $postId, $commentId, $communityId);
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, post_id, comment_id, community_id) VALUES (?, ?, ?, ?, ?, ?)',
            [$userId, $actorId, $type, $postId, $commentId, $communityId]
        );
        PushNotifier::user($userId);
        return true;
    }

    /** Tipos que envía TREVIX (sin persona que actúe) sobre la revisión de una canción. */
    public const SONG_TYPES = ['song_approved', 'song_rejected', 'song_removed'];

    /** Aviso del equipo sobre una canción del artista. No depende de preferencias: es parte de la revisión. */
    /** Aviso del equipo a moderadores de una comunidad (mensaje en ref_id → community_staff_alerts.id). */
    public static function notifyCommunityStaffAlert(int $userId, int $actorId, int $communityId, int $alertId): void
    {
        if ($userId < 1) {
            return;
        }
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, community_id, ref_id)
             SELECT id, ?, 'community_staff_alert', ?, ? FROM users WHERE id = ? AND status = 'active'",
            [$actorId, $communityId, $alertId, $userId]
        );
        if ($created > 0) {
            PushNotifier::user($userId);
        }
    }

    public static function notifySong(int $userId, string $type, int $songId): void
    {
        if (!in_array($type, self::SONG_TYPES, true)) {
            return;
        }
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, song_id)
             SELECT id, NULL, ?, ? FROM users WHERE id = ? AND status = 'active'",
            [$type, $songId, $userId]
        );
        if ($created > 0) {
            PushNotifier::user($userId);
        }
    }

    /** Avisos del equipo de TREVIX, sin persona que actúe: advertencias y decisiones sobre el verificado. */
    public const SYSTEM_TYPES = ['warning', 'verification_approved', 'verification_rejected', 'appeal_accepted', 'appeal_rejected',
        'topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected', 'wallet_adjusted', 'collaborator_enabled',
        'ad_approved', 'ad_rejected', 'ad_finished', 'oauth_app_approved', 'oauth_app_rejected'];

    /** Avisos de OND-ADS (ref_id = la campaña). */
    public const AD_TYPES = ['ad_approved', 'ad_rejected', 'ad_finished'];

    /** Avisos del monedero (recargas, retiros y ajustes del equipo). */
    public const WALLET_TYPES = ['topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected', 'wallet_adjusted'];

    /** Alguien compró una suscripción al colaborador. Siempre llega: es un ingreso, no depende de los ajustes de avisos. */
    public static function notifySubscription(int $collaboratorId, int $subscriberId, int $subscriptionId): void
    {
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, ref_id)
             SELECT id, ?, 'subscription', ? FROM users WHERE id = ? AND status = 'active'",
            [$subscriberId, $subscriptionId, $collaboratorId]
        );
        if ($created > 0) {
            PushNotifier::user($collaboratorId);
        }
    }

    /** Alguien envió un regalo ($sendId). Siempre llega: es un ingreso, no depende de los ajustes de avisos. */
    public static function notifyGift(int $recipientId, int $senderId, int $sendId): void
    {
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, ref_id)
             SELECT id, ?, 'gift', ? FROM users WHERE id = ? AND status = 'active'",
            [$senderId, $sendId, $recipientId]
        );
        if ($created > 0) {
            PushNotifier::user($recipientId);
        }
    }

    /** $refId: la advertencia o la solicitud de verificado. Siempre llega (no depende de los ajustes de avisos). */
    public static function notifySystem(int $userId, string $type, int $refId): void
    {
        if (!in_array($type, self::SYSTEM_TYPES, true)) {
            return;
        }
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, ref_id)
             SELECT id, NULL, ?, ? FROM users WHERE id = ? AND status = 'active'",
            [$type, $refId, $userId]
        );
        if ($created > 0) {
            PushNotifier::user($userId);
        }
    }

    /**
     * Avisa a las personas mencionadas con @ que pueden ver la publicación.
     *
     * @param list<int>    $skipIds   cuentas que ya recibieron otro aviso por la misma acción
     * @param list<string> $skipNames menciones que ya estaban (al editar)
     */
    public static function notifyMentions(int $actorId, ?string $text, int $postId, ?int $commentId = null, array $skipIds = [], array $skipNames = []): void
    {
        $names = array_values(array_diff(Mentions::extract($text), $skipNames));
        if ($names === []) {
            return;
        }
        $ids = self::fetchAll(
            'SELECT id FROM users WHERE status = \'active\' AND username IN (' . implode(',', array_fill(0, count($names), '?')) . ')',
            $names
        );
        foreach (array_map('intval', array_column($ids, 'id')) as $id) {
            if ($id === $actorId || in_array($id, $skipIds, true) || Post::findVisible($postId, $id) === null) {
                continue;
            }
            self::notify($id, $actorId, 'mention', $postId, $commentId);
        }
    }

    /** Aviso con ref_id (nota, historia, etc.). Misma lógica de preferencias que notify(). */
    public static function notifyRef(int $userId, int $actorId, string $type, ?int $refId = null): bool
    {
        $column = User::NOTIFY_COLUMNS[$type] ?? null;
        if ($column === null || $userId === $actorId || $userId < 1 || $actorId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.$column = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed) {
            return false;
        }
        self::removeRef($userId, $actorId, $type, $refId);
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id) VALUES (?, ?, ?, ?)',
            [$userId, $actorId, $type, $refId]
        );
        PushNotifier::user($userId);
        return true;
    }

    /**
     * Live empezó: aviso in-app (ref_id = session_id). Sin push aquí: LiveKitNotify envía FCM livekit_live.
     * Sustituye el aviso live_started previo del mismo host si seguía sin leer.
     */
    public static function insertLiveStarted(int $userId, int $actorId, int $sessionId): bool
    {
        if ($userId === $actorId || $userId < 1 || $actorId < 1 || $sessionId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_follows = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed) {
            return false;
        }
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND actor_id = ? AND type = ? AND read_at IS NULL',
            [$userId, $actorId, 'live_started']
        );
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id) VALUES (?, ?, ?, ?)',
            [$userId, $actorId, 'live_started', $sessionId]
        );
        return true;
    }

    public static function removeRef(int $userId, int $actorId, string $type, ?int $refId = null): void
    {
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND actor_id = ? AND type = ? AND ref_id <=> ?',
            [$userId, $actorId, $type, $refId]
        );
    }

    /** Retira el aviso de una acción que se deshizo (quitar el me gusta, dejar de seguir). */
    public static function remove(
        int $userId,
        int $actorId,
        string $type,
        ?int $postId = null,
        ?int $commentId = null,
        ?int $communityId = null
    ): void {
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND actor_id = ? AND type = ? AND post_id <=> ? AND comment_id <=> ? AND community_id <=> ?',
            [$userId, $actorId, $type, $postId, $commentId, $communityId]
        );
    }

    /** Retira los avisos de un tipo sobre una comunidad que generó una persona (p. ej. al resolver su solicitud). */
    public static function removeForCommunity(int $communityId, int $actorId, string $type): void
    {
        self::execute(
            'DELETE FROM notifications WHERE community_id = ? AND actor_id = ? AND type = ?',
            [$communityId, $actorId, $type]
        );
    }

    /** Al bloquear: se borran los avisos entre ambas cuentas, en los dos sentidos. */
    public static function removeBetween(int $a, int $b): void
    {
        self::execute(
            'DELETE FROM notifications WHERE (user_id = ? AND actor_id = ?) OR (user_id = ? AND actor_id = ?)',
            [$a, $b, $b, $a]
        );
    }

    public static function unreadCount(int $userId): int
    {
        return (int) self::fetchValue(
            "SELECT COUNT(*) FROM notifications n LEFT JOIN users a ON a.id = n.actor_id
             WHERE n.user_id = ? AND n.read_at IS NULL AND (n.actor_id IS NULL OR a.status = 'active')",
            [$userId]
        );
    }

    private const LIST_SQL = "SELECT n.id, n.type, n.post_id, n.comment_id, n.community_id, n.song_id, n.ref_id, n.read_at, n.created_at,
                    ap.type AS appeal_type, ap.resolution_note AS appeal_note,
                    a.id AS actor_id, a.username, a.display_name, a.avatar_path, a.is_verified, a.is_private,
                    COALESCE(NULLIF(p.body, ''), sp.body) AS post_body,
                    COALESCE(NULLIF(c.body, ''), CASE c.gif_kind WHEN 'sticker' THEN 'Sticker' WHEN 'gif' THEN 'GIF' END) AS comment_body,
                    cm.name AS community_name, cm.slug AS community_slug, cm.avatar_path AS community_avatar, sg.title AS song_title, sg.review_note AS song_note,
                    uw.reason AS warning_reason, vr.decision_note AS verification_note,
                    COALESCE(wt.credited_cents, wt.amount_cents, ww.amount_cents, ABS(wx.amount_cents)) AS wallet_amount,
                    COALESCE(wt.decision_note, ww.decision_note, wx.note) AS wallet_note, wx.amount_cents AS adjust_cents,
                    gs.gift_name, gs.earning_cents AS gift_earning, nt.body AS note_body,
                    adc.status AS ad_status, adc.review_note AS ad_note, adc.refunded_cents AS ad_refunded, adc.impressions AS ad_impressions,
                    CASE
                        WHEN n.type = 'suggest_community' THEN cm.avatar_path
                        WHEN n.type IN ('profile_photo_like', 'profile_photo_comment') AND n.ref_id = 2 THEN ou.cover_path
                        WHEN n.type IN ('profile_photo_like', 'profile_photo_comment') THEN ou.avatar_path
                        ELSE COALESCE(pm.path, sg.cover_path)
                    END AS thumb
             FROM notifications n
             LEFT JOIN users a ON a.id = n.actor_id
             LEFT JOIN users ou ON ou.id = n.user_id
             LEFT JOIN posts p ON p.id = n.post_id
             LEFT JOIN posts sp ON sp.id = p.shared_post_id
             LEFT JOIN comments c ON c.id = n.comment_id
             LEFT JOIN communities cm ON cm.id = n.community_id
             LEFT JOIN songs sg ON sg.id = n.song_id
             LEFT JOIN post_media pm ON pm.post_id = COALESCE(sp.id, p.id) AND pm.type = 'image' AND pm.position = (
                SELECT MIN(pm2.position) FROM post_media pm2
                WHERE pm2.post_id = COALESCE(sp.id, p.id) AND pm2.type = 'image'
             )
             LEFT JOIN user_warnings uw ON n.type = 'warning' AND uw.id = n.ref_id
             LEFT JOIN verification_requests vr ON n.type = 'verification_rejected' AND vr.id = n.ref_id
             LEFT JOIN appeals ap ON n.type IN ('appeal_accepted', 'appeal_rejected') AND ap.id = n.ref_id
             LEFT JOIN wallet_topups wt ON n.type IN ('topup_approved', 'topup_rejected') AND wt.id = n.ref_id
             LEFT JOIN wallet_withdrawals ww ON n.type IN ('withdrawal_paid', 'withdrawal_rejected') AND ww.id = n.ref_id
             LEFT JOIN wallet_transactions wx ON n.type = 'wallet_adjusted' AND wx.id = n.ref_id
             LEFT JOIN gift_sends gs ON n.type = 'gift' AND gs.id = n.ref_id
             LEFT JOIN user_notes nt ON n.type = 'new_note' AND nt.id = n.ref_id
             LEFT JOIN ad_campaigns adc ON n.type IN ('ad_approved', 'ad_rejected', 'ad_finished') AND adc.id = n.ref_id";

    /**
     * Avisos sin leer posteriores a $afterId, del más antiguo al más reciente (avisos del teléfono), cada uno con
     * la pantalla de la app que abre ("link", relativa: post.php?id=5).
     *
     * @return list<array>
     */
    public static function unreadSince(int $userId, int $afterId, int $limit): array
    {
        $rows = self::fetchAll(
            self::LIST_SQL . " WHERE n.user_id = ? AND n.id > ? AND n.read_at IS NULL AND (n.actor_id IS NULL OR a.status = 'active')
             ORDER BY n.id ASC LIMIT " . max(1, min(50, $limit)),
            [$userId, $afterId]
        );
        return array_map(static fn (array $r) => self::present($r) + ['link' => self::appLink($r)], $rows);
    }

    /** Pantalla de la app para un aviso (las rutas que entiende el enlace trevix://open/...). */
    private static function appLink(array $r): string
    {
        $type = (string) $r['type'];
        $photoKind = ((int) ($r['ref_id'] ?? 0) === 2) ? 'cover' : 'avatar';
        return match (true) {
            in_array($type, self::WALLET_TYPES, true)             => 'wallet.php',
            $type === 'collaborator_enabled'                      => 'wallet.php?tab=collaborator',
            $type === 'gift'                                      => 'gifts.php?tab=received',
            in_array($type, self::AD_TYPES, true)                 => 'ads.php',
            in_array($type, ['profile_photo_like', 'profile_photo_comment'], true)
                => 'profile.php?photo=' . $photoKind,
            $type === 'suggest_user'                               => 'explore.php?tab=people',
            $type === 'suggest_community' && !empty($r['community_slug'])
                                                                   => 'community.php?c=' . rawurlencode((string) $r['community_slug']),
            $type === 'new_story' && !empty($r['username'])       => 'stories.php?u=' . rawurlencode((string) $r['username']),
            $type === 'live_started' && !empty($r['ref_id'])      => 'livekit-live.php?id=' . (int) $r['ref_id']
                . (!empty($r['username']) ? '&u=' . rawurlencode((string) $r['username']) : ''),
            in_array($type, self::SONG_TYPES, true), in_array($type, self::SYSTEM_TYPES, true) => 'notifications.php',
            $r['post_id'] !== null                                => 'post.php?id=' . (int) $r['post_id'],
            !empty($r['community_slug'])                          => 'community.php?c=' . rawurlencode((string) $r['community_slug']),
            !empty($r['username'])                                => 'profile.php?u=' . rawurlencode((string) $r['username']),
            default                                               => 'notifications.php',
        };
    }

    /**
     * Avisos del usuario, del más reciente al más antiguo, paginados por id ("ver más" usa el último id).
     *
     * @param list<string>|null $types
     * @return array{items: list<array>, hasMore: bool, nextBefore: ?int}
     */
    public static function listFor(int $userId, ?array $types, ?int $beforeId, int $limit): array
    {
        $limit = max(1, min(100, $limit));
        $where = '';
        $params = [$userId];
        if ($types !== null && $types !== []) {
            $where .= ' AND n.type IN (' . implode(',', array_fill(0, count($types), '?')) . ')';
            array_push($params, ...$types);
        }
        if ($beforeId !== null && $beforeId > 0) {
            $where .= ' AND n.id < ?';
            $params[] = $beforeId;
        }

        // 1) Solo ids (rápido con índice user_id/id). 2) Detalle solo de esa página.
        $idRows = self::fetchAll(
            "SELECT n.id FROM notifications n
             LEFT JOIN users a ON a.id = n.actor_id
             WHERE n.user_id = ? AND (n.actor_id IS NULL OR a.status = 'active')$where
             ORDER BY n.id DESC
             LIMIT " . ($limit + 1),
            $params
        );
        $hasMore = count($idRows) > $limit;
        $ids = array_map(static fn (array $r): int => (int) $r['id'], array_slice($idRows, 0, $limit));
        if ($ids === []) {
            return ['items' => [], 'hasMore' => false, 'nextBefore' => null];
        }

        $in = implode(',', array_fill(0, count($ids), '?'));
        $rows = self::fetchAll(
            self::LIST_SQL . " WHERE n.id IN ($in) ORDER BY n.id DESC",
            $ids
        );
        $items = array_map([self::class, 'present'], $rows);
        return [
            'items'      => $items,
            'hasMore'    => $hasMore,
            'nextBefore' => $hasMore && $items !== [] ? (int) end($items)['id'] : null,
        ];
    }

    /** Aviso propio por id, para abrirlo. */
    public static function findFor(int $userId, int $id): ?array
    {
        return self::fetchOne(
            'SELECT n.id, n.type, n.post_id, n.comment_id, n.song_id, n.ref_id, a.username, cm.slug AS community_slug,
                    ou.username AS owner_username
             FROM notifications n
             LEFT JOIN users a ON a.id = n.actor_id
             LEFT JOIN users ou ON ou.id = n.user_id
             LEFT JOIN communities cm ON cm.id = n.community_id
             WHERE n.id = ? AND n.user_id = ? LIMIT 1',
            [$id, $userId]
        );
    }

    public static function markRead(int $userId, int $id): void
    {
        self::execute('UPDATE notifications SET read_at = NOW() WHERE id = ? AND user_id = ? AND read_at IS NULL', [$id, $userId]);
    }

    public static function deleteOne(int $userId, int $id): bool
    {
        return self::execute('DELETE FROM notifications WHERE id = ? AND user_id = ?', [$id, $userId]) > 0;
    }

    public static function deleteFromActor(int $userId, int $actorId): int
    {
        if ($actorId < 1) {
            return 0;
        }
        return self::execute('DELETE FROM notifications WHERE user_id = ? AND actor_id = ?', [$userId, $actorId]);
    }

    /** Fila mínima para acciones sobre un aviso (eliminar, silenciar, no me importa). */
    public static function rowFor(int $userId, int $id): ?array
    {
        return self::fetchOne(
            'SELECT id, actor_id, post_id, type FROM notifications WHERE id = ? AND user_id = ? LIMIT 1',
            [$id, $userId]
        );
    }

    /** Devuelve cuántos avisos se marcaron. */
    public static function markAllRead(int $userId): int
    {
        return self::execute('UPDATE notifications SET read_at = NOW() WHERE user_id = ? AND read_at IS NULL', [$userId]);
    }

    /** Página a la que lleva un aviso. */
    public static function targetUrl(array $n): string
    {
        if (in_array($n['type'] ?? '', self::SONG_TYPES, true)) {
            return url('artist.php', ['status' => match ($n['type']) {
                'song_approved' => 'published',
                'song_rejected' => 'rejected',
                default         => 'removed',
            }]);
        }
        if (in_array($n['type'] ?? '', self::WALLET_TYPES, true)) {
            return url('wallet.php');
        }
        if (($n['type'] ?? '') === 'collaborator_enabled') {
            return url('wallet.php', ['tab' => 'collaborator']);
        }
        if (($n['type'] ?? '') === 'gift') {
            return url('gifts.php', ['tab' => 'received']);
        }
        if (in_array($n['type'] ?? '', self::AD_TYPES, true)) {
            return url('ads.php') . (!empty($n['ref_id']) ? '#anuncio-' . (int) $n['ref_id'] : '');
        }
        if (in_array($n['type'] ?? '', ['warning', 'appeal_accepted', 'appeal_rejected'], true)) {
            return url('appeals.php') . (($n['type'] ?? '') === 'warning' && !empty($n['ref_id']) ? '#advertencia-' . (int) $n['ref_id'] : '');
        }
        if (!empty($n['post_id'])) {
            return url('post.php', ['id' => (int) $n['post_id']]) . (!empty($n['comment_id']) ? '#comentario-' . (int) $n['comment_id'] : '');
        }
        if (in_array($n['type'] ?? '', ['profile_photo_like', 'profile_photo_comment'], true)) {
            return url('profile.php', [
                'u'     => $n['owner_username'] ?? null,
                'photo' => ((int) ($n['ref_id'] ?? 0) === 2) ? 'cover' : 'avatar',
            ]);
        }
        if (in_array($n['type'] ?? '', ['story_mention', 'new_story'], true) && !empty($n['username'])) {
            return url('stories.php', ['u' => $n['username']]);
        }
        if (($n['type'] ?? '') === 'suggest_user') {
            return url('explore.php', ['tab' => 'people']);
        }
        if (!empty($n['community_slug'])) {
            return url('community.php', [
                'c'   => $n['community_slug'],
                'tab' => ($n['type'] ?? '') === 'community_request' ? 'requests' : null,
            ]);
        }
        if (!empty($n['username'])) {
            return url('profile.php', ['u' => $n['username']]);
        }
        return url('notifications.php');
    }

    private static function present(array $r): array
    {
        $isComment = in_array($r['type'], ['comment', 'reply'], true) || ($r['type'] === 'mention' && $r['comment_id'] !== null);
        $community = ['community' => (string) ($r['community_name'] ?? t('una comunidad'))];
        $song = ['song' => (string) ($r['song_title'] ?? t('tu canción'))];
        $money = ['amount' => \Trevix\Services\WalletService::money((int) ($r['wallet_amount'] ?? 0))];
        $adRefund = ['amount' => \Trevix\Services\WalletService::money((int) ($r['ad_refunded'] ?? 0))];
        $text = match ($r['type']) {
            'song_approved'      => t('aprobó tu canción «{song}»: ya está en la biblioteca de música.', $song),
            'song_rejected'      => t('no aprobó tu canción «{song}».', $song),
            'song_removed'       => t('retiró tu canción «{song}» de la biblioteca.', $song),
            'like'               => t('le ha gustado tu publicación.'),
            'comment_like'       => t('le ha gustado tu comentario.'),
            'note_like'          => t('le ha gustado tu nota.'),
            'story_reaction'     => t('ha reaccionado a tu historia.'),
            'profile_photo_like' => ((int) ($r['ref_id'] ?? 0) === 2)
                ? t('le ha gustado tu foto de portada.')
                : t('le ha gustado tu foto de perfil.'),
            'comment'            => t('ha comentado tu publicación:'),
            'profile_photo_comment' => ((int) ($r['ref_id'] ?? 0) === 2)
                ? t('ha comentado tu foto de portada.')
                : t('ha comentado tu foto de perfil.'),
            'reply'              => t('ha respondido a tu comentario:'),
            'mention'            => $r['comment_id'] !== null ? t('te ha mencionado en un comentario:') : t('te ha mencionado en una publicación:'),
            'share'              => t('ha compartido tu publicación.'),
            'follow'             => t('te ha seguido.'),
            'follow_accepted'    => t('ha aceptado tu solicitud de seguimiento.'),
            'community'          => t('publicó en «{community}».', $community),
            'community_request'  => t('solicitó unirse a {community}.', $community),
            'community_accepted' => t('te aceptó en {community}.', $community),
            'community_staff_alert' => t('el equipo de TREVIX envió un aviso sobre {community}. Revisa el mensaje en la comunidad.', $community),
            'story_mention'      => t('te mencionó en su historia.'),
            'event_going'        => t('asistirá a tu evento.'),
            'featured'           => t('destacó tu publicación: aparece arriba en el inicio y en Destacados.'),
            'warning'            => t('te dio una advertencia. Revisa las normas de la comunidad o apélala si crees que es un error.'),
            'appeal_accepted'    => $r['appeal_type'] === 'suspension'
                ? t('aceptó tu apelación: levantamos la suspensión de tu cuenta.')
                : t('aceptó tu apelación: retiramos la advertencia.'),
            'appeal_rejected'    => t('revisó tu apelación y la sanción se mantiene.'),
            'verification_approved' => t('verificó tu cuenta: la insignia ya aparece junto a tu nombre.'),
            'verification_rejected' => t('no aprobó tu solicitud de verificado.'),
            'subscription'       => t('se suscribió a tu contenido de colaborador.'),
            'topup_approved'     => t('aprobó tu recarga de {amount}: ya está en tu monedero.', $money),
            'topup_rejected'     => t('no aprobó tu recarga de {amount}.', $money),
            'withdrawal_paid'    => t('pagó tu retiro de {amount}.', $money),
            'withdrawal_rejected' => t('no aprobó tu retiro de {amount}: el dinero volvió a tu monedero.', $money),
            'wallet_adjusted'    => (int) ($r['adjust_cents'] ?? 0) >= 0
                ? t('acreditó {amount} en tu monedero.', $money)
                : t('descontó {amount} de tu monedero.', $money),
            'collaborator_enabled' => t('habilitó tu cuenta como colaboradora: ya puedes activar tu plan de suscripción.'),
            'gift'               => (int) ($r['gift_earning'] ?? 0) > 0
                ? t('te envió un regalo: {gift}. Recibiste {amount} en tu monedero.', [
                    'gift' => (string) ($r['gift_name'] ?? ''), 'amount' => \Trevix\Services\WalletService::money((int) $r['gift_earning']),
                ])
                : t('te envió un regalo: {gift}.', ['gift' => (string) ($r['gift_name'] ?? '')]),
            'ad_approved'        => t('aprobó tu anuncio de OND-ADS: ya se está mostrando en el feed.'),
            'ad_rejected'        => ($r['ad_status'] ?? '') === 'removed'
                ? t('retiró tu anuncio de OND-ADS. Devolvimos {amount} a tu monedero.', $adRefund)
                : t('no aprobó tu anuncio de OND-ADS. Devolvimos {amount} a tu monedero.', $adRefund),
            'ad_finished'        => (int) ($r['ad_refunded'] ?? 0) > 0
                ? t('terminó de mostrar tu anuncio de OND-ADS: llegó a {n} personas. Devolvimos {amount} por los días con menos alcance.', $adRefund + ['n' => (int) ($r['ad_impressions'] ?? 0)])
                : t('terminó de mostrar tu anuncio de OND-ADS: llegó a {n} personas.', ['n' => (int) ($r['ad_impressions'] ?? 0)]),
            'oauth_app_approved' => t('aprobó tu app OAuth: ya puedes usar el inicio de sesión con TREVIX.'),
            'oauth_app_rejected' => t('no aprobó tu solicitud de app OAuth.'),
            'new_post'           => t('publicó algo nuevo.'),
            'new_note'           => t('compartió una nota.'),
            'new_story'          => t('subió una historia.'),
            'live_started'       => t('está en vivo ahora. Entra a mirar.'),
            'suggest_user'       => t('podría interesarte conectar.'),
            'suggest_community'  => t('te recomendamos unirte a «{community}».', $community),
            default              => t('tiene actividad nueva para ti.'),
        };
        $excerpt = $isComment ? $r['comment_body'] : (in_array($r['type'], ['mention', 'new_post'], true) ? $r['post_body'] : null);
        if ($r['type'] === 'new_note') {
            $excerpt = $r['note_body'] ?? null;
        }
        if (in_array($r['type'], ['song_rejected', 'song_removed'], true)) {
            $excerpt = $r['song_note'] !== null ? t('Motivo: {reason}', ['reason' => $r['song_note']]) : null;
        } elseif ($r['type'] === 'warning') {
            $excerpt = $r['warning_reason'] !== null ? t('Motivo: {reason}', ['reason' => $r['warning_reason']]) : null;
        } elseif ($r['type'] === 'verification_rejected') {
            $excerpt = $r['verification_note'] !== null ? t('Motivo: {reason}', ['reason' => $r['verification_note']]) : null;
        } elseif (in_array($r['type'], ['appeal_accepted', 'appeal_rejected'], true)) {
            $excerpt = !empty($r['appeal_note']) ? t('Nota del equipo: {note}', ['note' => $r['appeal_note']]) : null;
        } elseif (in_array($r['type'], ['topup_rejected', 'withdrawal_rejected', 'wallet_adjusted'], true)) {
            $excerpt = !empty($r['wallet_note']) ? t('Motivo: {reason}', ['reason' => $r['wallet_note']]) : null;
        } elseif ($r['type'] === 'ad_rejected') {
            $excerpt = !empty($r['ad_note']) ? t('Motivo: {reason}', ['reason' => $r['ad_note']]) : null;
        }

        return [
            'id'         => (int) $r['id'],
            'type'       => $r['type'],
            'actor'      => $r['actor_id'] !== null ? [
                'id'           => (int) $r['actor_id'],
                'username'     => $r['username'],
                'display_name' => $r['display_name'],
                'avatar_path'  => $r['avatar_path'],
                'is_verified'  => (int) $r['is_verified'],
                'is_private'   => (int) $r['is_private'],
            ] : null,
            'text'       => $text,
            'excerpt'    => $excerpt !== null && $excerpt !== '' ? mb_strimwidth(preg_replace('/\s+/u', ' ', plain_body($excerpt)), 0, 140, '…') : null,
            'thumb'      => $r['thumb'],
            'post_id'    => $r['post_id'] !== null ? (int) $r['post_id'] : null,
            'comment_id' => $r['comment_id'] !== null ? (int) $r['comment_id'] : null,
            'community_id' => $r['community_id'] !== null ? (int) $r['community_id'] : null,
            'song_id'    => $r['song_id'] !== null ? (int) $r['song_id'] : null,
            'ref_id'     => $r['ref_id'] !== null ? (int) $r['ref_id'] : null,
            'read'       => $r['read_at'] !== null,
            'created_at' => $r['created_at'],
            'url'        => url('notifications.php', ['open' => (int) $r['id']]),
        ];
    }
}
