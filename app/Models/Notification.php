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
    public const MENTION_TYPES = ['mention', 'reply', 'comment', 'thread_reply', 'story_mention'];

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
        if (!$allowed || NotificationMute::blocks($userId, $actorId)) {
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
        if (!$allowed || NotificationMute::blocks($userId, $actorId) || NotificationMute::has($userId, 'dismiss_user', $actorId)) {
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
               AND EXISTS (SELECT 1 FROM communities c WHERE c.id = ? AND c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0)
               AND NOT EXISTS (SELECT 1 FROM community_members cm WHERE cm.community_id = ? AND cm.user_id = u.id)
               AND EXISTS (SELECT 1 FROM users o WHERE o.id = ? AND o.status = 'active')
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $communityId, $communityId, $ownerId, $ownerId, $ownerId]
        );
        if (!$allowed || $ownerId === $userId || NotificationMute::blocks($userId, $ownerId, $communityId)
            || NotificationMute::has($userId, 'dismiss_comm', $communityId)) {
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

    /** Sugerencia de grupo público periódica. */
    public static function notifySuggestGroup(int $userId, int $groupId, int $actorId): bool
    {
        if ($userId < 1 || $groupId < 1 || $actorId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_suggestions = 1
               AND EXISTS (SELECT 1 FROM conversations c WHERE c.id = ? AND c.type = 'group' AND c.visibility = 'public')
               AND NOT EXISTS (SELECT 1 FROM conversation_participants cp WHERE cp.conversation_id = ? AND cp.user_id = ? AND cp.left_at IS NULL)
               AND EXISTS (SELECT 1 FROM users o WHERE o.id = ? AND o.status = 'active')
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $groupId, $groupId, $userId, $actorId, $actorId, $actorId]
        );
        if (!$allowed || NotificationMute::blocks($userId, $actorId) || NotificationMute::has($userId, 'group', $groupId)
            || NotificationMute::has($userId, 'dismiss_group', $groupId)) {
            return false;
        }
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND read_at IS NULL', [$userId, 'suggest_group']);
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND ref_id = ?', [$userId, 'suggest_group', $groupId]);
        $created = self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id) VALUES (?, ?, ?, ?)',
            [$userId, $actorId, 'suggest_group', $groupId]
        );
        if ($created < 1) {
            return false;
        }
        PushNotifier::user($userId);
        return true;
    }

    /** Sugerencia de publicación que puede interesar al usuario. */
    public static function notifySuggestPost(int $userId, int $authorId, int $postId): bool
    {
        if ($userId < 1 || $authorId < 1 || $postId < 1 || $userId === $authorId) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_suggestions = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $authorId, $authorId]
        );
        if (!$allowed || NotificationMute::blocks($userId, $authorId)) {
            return false;
        }
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND read_at IS NULL', [$userId, 'suggest_post']);
        self::execute('DELETE FROM notifications WHERE user_id = ? AND type = ? AND post_id = ?', [$userId, 'suggest_post', $postId]);
        $created = self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, post_id) VALUES (?, ?, ?, ?)',
            [$userId, $authorId, 'suggest_post', $postId]
        );
        if ($created < 1) {
            return false;
        }
        PushNotifier::user($userId);
        return true;
    }

    /** Aviso a quien sigue una cuenta (sin campana) cuando publica algo nuevo (máx. 1 cada 3 h por receptor). */
    public static function notifyFriendPost(int $userId, int $authorId, int $postId): bool
    {
        if ($userId < 1 || $authorId < 1 || $postId < 1 || $userId === $authorId) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_posts = 1
               AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = u.id AND n.post_id = ? AND n.actor_id = ?)
               AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = u.id AND n.type = 'friend_post' AND n.created_at > DATE_SUB(NOW(), INTERVAL 3 HOUR))
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $postId, $authorId, $authorId, $authorId]
        );
        if (!$allowed || NotificationMute::blocks($userId, $authorId)) {
            return false;
        }
        $created = self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, post_id) VALUES (?, ?, ?, ?)',
            [$userId, $authorId, 'friend_post', $postId]
        );
        if ($created < 1) {
            return false;
        }
        PushNotifier::user($userId);
        return true;
    }

    /** Historia de alguien que sigues sin la campana (máx. 1 cada 6 h por receptor). */
    public static function notifyFriendStory(int $userId, int $authorId, int $storyId): bool
    {
        if ((bool) self::fetchValue(
            "SELECT 1 FROM notifications WHERE user_id = ? AND ((type = 'friend_story' AND created_at > DATE_SUB(NOW(), INTERVAL 6 HOUR))
               OR (actor_id = ? AND type IN ('story_mention', 'new_story') AND ref_id = ?)) LIMIT 1",
            [$userId, $authorId, $storyId]
        )) {
            return false;
        }
        return self::notifyRef($userId, $authorId, 'friend_story', $storyId);
    }

    /**
     * Actividad de una comunidad con límite de frecuencia por receptor y comunidad.
     */
    public static function notifyCommunityActivity(int $userId, int $actorId, string $type, int $communityId, ?int $postId = null, ?int $commentId = null, int $hours = 2): bool
    {
        if ((bool) self::fetchValue(
            'SELECT 1 FROM notifications WHERE user_id = ? AND type = ? AND community_id = ? AND created_at > DATE_SUB(NOW(), INTERVAL ? HOUR) LIMIT 1',
            [$userId, $type, $communityId, $hours]
        )) {
            return false;
        }
        return self::notify($userId, $actorId, $type, $postId, $commentId, $communityId);
    }

    /** Quienes comentaron en una publicación de comunidad, del más reciente al más antiguo. @return list<int> */
    public static function communityParticipants(int $postId, int $communityId, int $excludeId, int $limit = 20): array
    {
        return array_map('intval', array_column(self::fetchAll(
            "SELECT c.user_id FROM comments c
             JOIN community_members cm ON cm.community_id = ? AND cm.user_id = c.user_id AND cm.status = 'active'
             WHERE c.post_id = ? AND c.user_id <> ? AND c.status = 'published'
             GROUP BY c.user_id ORDER BY MAX(c.id) DESC LIMIT " . max(1, $limit),
            [$communityId, $postId, $excludeId]
        ), 'user_id'));
    }

    /** Guarda datos extra del último aviso de ese tipo. */
    public static function setMeta(int $userId, string $type, array $meta, ?int $communityId = null): void
    {
        self::execute(
            'UPDATE notifications SET meta = ? WHERE user_id = ? AND type = ? AND (? IS NULL OR community_id = ?) ORDER BY id DESC LIMIT 1',
            [json_encode($meta, JSON_UNESCAPED_UNICODE), $userId, $type, $communityId, $communityId]
        );
    }

    /** Aviso de evento de grupo (añadido, solicitud, aceptado, admin, moderador). */
    public static function notifyGroupEvent(int $userId, int $actorId, string $type, int $groupId): bool
    {
        if (NotificationMute::has($userId, 'group', $groupId)) {
            return false;
        }
        if (!in_array($type, ['group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator'], true)
            || $userId < 1 || $actorId < 1 || $groupId < 1 || $userId === $actorId) {
            return false;
        }
        return self::notifyRef($userId, $actorId, $type, $groupId);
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
        if (!$allowed || NotificationMute::blocks($userId, $actorId, $communityId)) {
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
    public const SYSTEM_TYPES = ['warning', 'verification_approved', 'verification_rejected', 'entity_verification_approved', 'entity_verification_rejected', 'appeal_accepted', 'appeal_rejected',
        'topup_approved', 'topup_rejected', 'withdrawal_paid', 'withdrawal_rejected', 'wallet_adjusted', 'collaborator_enabled',
        'ad_approved', 'ad_rejected', 'ad_finished', 'oauth_app_approved', 'oauth_app_rejected', 
        'content_hidden', 'content_restored', 'content_removed', 'account_restricted', 'account_unrestricted',
        'account_suspended', 'account_banned', 'account_restored', 'warning_revoked', 'role_changed',
        'verified_granted', 'verified_removed', 'community_status',
        'community_banned', 'community_unbanned', 'community_post_removed', 'group_removed', 'group_deleted',
        'report_reviewing', 'report_resolved', 'report_dismissed', 'appeal_received', 'support_closed',
        'announcement', 'followup', 'birthday'];

    /** Avisos de ODA-DS (ref_id = la campaña). */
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
    public static function notifySystem(int $userId, string $type, int $refId, array $meta = [], ?int $communityId = null): void
    {
        if (!in_array($type, self::SYSTEM_TYPES, true) || $userId < 1) {
            return;
        }
        $gate = in_array($type, NotificationCatalog::FOLLOWUPS, true) ? ' AND notify_followups = 1' : '';
        $created = self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, ref_id, community_id, meta)
             SELECT id, NULL, ?, ?, ?, ? FROM users WHERE id = ? AND status = 'active'$gate",
            [$type, $refId, $communityId, $meta !== [] ? json_encode($meta, JSON_UNESCAPED_UNICODE) : null, $userId]
        );
        if ($created > 0) {
            PushNotifier::user($userId);
        }
    }

    /** Suspensión o baneo: queda en la bandeja sin reenviarse por el flujo normal. */
    public static function recordAccountBlock(int $userId, string $type, array $meta): void
    {
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id, meta, push_done) VALUES (?, NULL, ?, ?, ?, 1)',
            [$userId, $type, $userId, json_encode($meta, JSON_UNESCAPED_UNICODE)]
        );
    }

    /** Guarda en la bandeja un anuncio del panel que ya se envió por push. @param list<int> $userIds */
    public static function recordAnnouncement(array $userIds, int $campaignId, array $meta): void
    {
        $userIds = array_values(array_unique(array_filter(array_map('intval', $userIds))));
        if ($userIds === []) {
            return;
        }
        self::execute(
            "INSERT INTO notifications (user_id, actor_id, type, ref_id, meta, push_done)
             SELECT u.id, NULL, 'announcement', ?, ?, 1 FROM users u
             WHERE u.id IN (" . implode(',', array_fill(0, count($userIds), '?')) . ") AND u.status = 'active'
               AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = u.id AND n.type = 'announcement' AND n.ref_id = ?)",
            array_merge([$campaignId, json_encode($meta, JSON_UNESCAPED_UNICODE)], $userIds, [$campaignId])
        );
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
        if (!$allowed || NotificationMute::blocks($userId, $actorId)) {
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
     * Live empezó: aviso (ref_id = session_id) que llega al teléfono por el flujo común.
     * Sustituye el aviso live_started previo del mismo host si seguía sin leer.
     */
    public static function insertLiveStarted(int $userId, int $actorId, int $sessionId, ?int $communityId = null): bool
    {
        if ($userId === $actorId || $userId < 1 || $actorId < 1 || $sessionId < 1) {
            return false;
        }
        $allowed = (bool) self::fetchValue(
            "SELECT 1 FROM users u WHERE u.id = ? AND u.status = 'active' AND u.notify_live = 1
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = u.id AND b.blocked_id = ?) OR (b.blocker_id = ? AND b.blocked_id = u.id))
             LIMIT 1",
            [$userId, $actorId, $actorId]
        );
        if (!$allowed || NotificationMute::blocks($userId, $actorId, $communityId)) {
            return false;
        }
        self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND actor_id = ? AND type = ? AND read_at IS NULL',
            [$userId, $actorId, 'live_started']
        );
        self::execute(
            'INSERT INTO notifications (user_id, actor_id, type, ref_id, community_id) VALUES (?, ?, ?, ?, ?)',
            [$userId, $actorId, 'live_started', $sessionId, $communityId]
        );
        PushNotifier::user($userId);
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

    public static function removeCommunityPost(int $postId): void
    {
        self::execute("DELETE FROM notifications WHERE post_id = ? AND type IN ('community', 'community_comment')", [$postId]);
    }

    public static function removeForGroup(int $groupId, int $actorId, string $type): void
    {
        self::execute('DELETE FROM notifications WHERE ref_id = ? AND actor_id = ? AND type = ?', [$groupId, $actorId, $type]);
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
        if (defined('TREVIX_API')) {
            \Trevix\Services\BirthdayService::later();
        }
        return (int) self::fetchValue(
            "SELECT COUNT(*) FROM notifications n LEFT JOIN users a ON a.id = n.actor_id
             WHERE n.user_id = ? AND n.read_at IS NULL AND (n.actor_id IS NULL OR a.status = 'active')",
            [$userId]
        );
    }

    private const LIST_SQL = "SELECT n.id, n.type, n.post_id, n.comment_id, n.community_id, n.song_id, n.ref_id, n.read_at, n.created_at, n.meta,
                    p.shared_post_id AS post_shared, p.event_id AS post_event, p.gif_kind AS post_gif, p.song_id AS post_song, p.life_event AS post_life,
                    GREATEST(COALESCE(p.is_adult, 0), COALESCE(sp.is_adult, 0), IF(st.id IS NOT NULL, COALESCE(a.is_adult, 0), 0)) AS post_adult,
                    GREATEST(COALESCE(p.spoiler, 0), COALESCE(sp.spoiler, 0)) AS post_spoiler, pvm.width AS video_w, pvm.height AS video_h,
                    pp.post_id AS post_poll, ev.title AS post_event_title, ps.title AS post_song_title,
                    pc.id AS post_community_id, pc.name AS post_community_name,
                    cm.members_count AS community_members, cm.description AS community_description, cm.is_verified AS community_verified,
                    grp.description AS group_description, grp.is_verified AS group_verified,
                    st.media_type AS story_media, st.body AS story_body, st.is_live AS story_live,
                    ls.status AS live_status, ls.title AS live_title, ls.is_adult AS live_adult,
                    csa.message AS staff_alert, c.media_path AS comment_media, cgs.gift_name AS comment_gift,
                    CASE WHEN n.type IN ('suggest_group') THEN (SELECT COUNT(*) FROM conversation_participants gp WHERE gp.conversation_id = n.ref_id AND gp.left_at IS NULL) END AS group_members,
                    CASE WHEN n.type = 'suggest_user' THEN (SELECT COUNT(*) FROM follows mf1 JOIN follows mf2 ON mf2.follower_id = mf1.following_id
                        WHERE mf1.follower_id = n.user_id AND mf2.following_id = n.actor_id) END AS mutual_count,
                    CASE WHEN n.type IN ('follow', 'suggest_user') THEN EXISTS (SELECT 1 FROM follows fo WHERE fo.follower_id = n.user_id AND fo.following_id = n.actor_id) END AS actor_following,
                    CASE WHEN n.type IN ('suggest_community', 'community_invite') THEN EXISTS (SELECT 1 FROM community_members jm WHERE jm.community_id = n.community_id AND jm.user_id = n.user_id)
                         WHEN n.type = 'suggest_group' THEN EXISTS (SELECT 1 FROM conversation_participants jg WHERE jg.conversation_id = n.ref_id AND jg.user_id = n.user_id AND jg.left_at IS NULL) END AS joined,
                    ap.type AS appeal_type, ap.resolution_note AS appeal_note,
                    a.id AS actor_id, a.username, a.display_name, a.avatar_path, a.is_verified, a.is_private,
                    ou.username AS owner_username,
                    COALESCE(NULLIF(p.body, ''), sp.body) AS post_body,
                    COALESCE(NULLIF(c.body, ''), CASE c.gif_kind WHEN 'sticker' THEN 'Sticker' WHEN 'gif' THEN 'GIF' END) AS comment_body,
                    cm.name AS community_name, cm.slug AS community_slug, cm.avatar_path AS community_avatar, sg.title AS song_title, sg.review_note AS song_note,
                    uw.reason AS warning_reason, vr.decision_note AS verification_note,
                    evr.subject_type AS ev_entity_type, evr.decision_note AS ev_note,
                    COALESCE(evc.name, evg.title) AS ev_entity_name, evr.subject_id AS ev_entity_id,
                    COALESCE(evc.avatar_path, evg.avatar_path) AS ev_entity_avatar,
                    evc.slug AS ev_community_slug, evg.invite_code AS ev_group_invite,
                    COALESCE(evc.is_verified, evg.is_verified) AS ev_entity_verified,
                    COALESCE(wt.credited_cents, wt.amount_cents, ww.amount_cents, ABS(wx.amount_cents)) AS wallet_amount,
                    COALESCE(wt.decision_note, ww.decision_note, wx.note) AS wallet_note, wx.amount_cents AS adjust_cents,
                    gs.gift_name, gs.earning_cents AS gift_earning, nt.body AS note_body, xg.tree_id AS xmas_tree_id,
                    adc.status AS ad_status, adc.review_note AS ad_note, adc.refunded_cents AS ad_refunded, adc.impressions AS ad_impressions,
                    grp.title AS group_title, grp.avatar_path AS group_avatar, grp.invite_code AS group_invite_code,
                    CASE
                        WHEN n.type = 'suggest_community' THEN cm.avatar_path
                        WHEN n.type IN ('suggest_group', 'group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator', 'group_removed') THEN grp.avatar_path
                        WHEN n.type IN ('new_story', 'friend_story', 'story_mention', 'story_reaction') THEN IF(st.media_type = 'image', st.media_path, NULL)
                        WHEN n.type = 'live_started' THEN NULLIF(ls.cover_url, '')
                        WHEN n.type IN ('entity_verification_approved', 'entity_verification_rejected') THEN COALESCE(evc.avatar_path, evg.avatar_path)
                        WHEN n.type IN ('verification_approved', 'verification_rejected') THEN ou.avatar_path
                        WHEN n.type IN ('profile_photo_like', 'profile_photo_comment') AND n.ref_id = 2 THEN ou.cover_path
                        WHEN n.type IN ('profile_photo_like', 'profile_photo_comment') THEN ou.avatar_path
                        ELSE COALESCE(pm.path, pvm.poster_path, ev.cover_path, IF(p.gif_kind = 'gif', p.gif_url, NULL), ps.cover_path, sg.cover_path,
                             IF(n.type IN ('community_request', 'community_accepted', 'community_invite', 'community_joined', 'community_role', 'community_staff_alert'), cm.avatar_path, NULL))
                    END AS thumb,
                    (SELECT pm3.type FROM post_media pm3
                      WHERE pm3.post_id = COALESCE(sp.id, p.id)
                      ORDER BY CASE pm3.type WHEN 'video' THEN 0 WHEN 'image' THEN 1 ELSE 2 END, pm3.position
                      LIMIT 1) AS post_media_type,
                    COALESCE(sp.format, p.format) AS post_format,
                    (SELECT COUNT(*) FROM post_media pmc
                      WHERE pmc.post_id = COALESCE(sp.id, p.id)) AS post_media_count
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
             LEFT JOIN post_media pvm ON pvm.post_id = COALESCE(sp.id, p.id) AND pvm.type = 'video' AND pvm.position = (
                SELECT MIN(pmv.position) FROM post_media pmv
                WHERE pmv.post_id = COALESCE(sp.id, p.id) AND pmv.type = 'video'
             )
             LEFT JOIN user_warnings uw ON n.type = 'warning' AND uw.id = n.ref_id
             LEFT JOIN verification_requests vr ON n.type = 'verification_rejected' AND vr.id = n.ref_id
             LEFT JOIN entity_verification_requests evr ON n.type IN ('entity_verification_approved', 'entity_verification_rejected') AND evr.id = n.ref_id
             LEFT JOIN communities evc ON evr.subject_type = 'community' AND evc.id = evr.subject_id
             LEFT JOIN conversations evg ON evr.subject_type = 'group' AND evg.id = evr.subject_id
             LEFT JOIN appeals ap ON n.type IN ('appeal_accepted', 'appeal_rejected') AND ap.id = n.ref_id
             LEFT JOIN wallet_topups wt ON n.type IN ('topup_approved', 'topup_rejected') AND wt.id = n.ref_id
             LEFT JOIN wallet_withdrawals ww ON n.type IN ('withdrawal_paid', 'withdrawal_rejected') AND ww.id = n.ref_id
             LEFT JOIN wallet_transactions wx ON n.type = 'wallet_adjusted' AND wx.id = n.ref_id
             LEFT JOIN gift_sends gs ON n.type = 'gift' AND gs.id = n.ref_id
             LEFT JOIN user_notes nt ON n.type = 'new_note' AND nt.id = n.ref_id
             LEFT JOIN xmas_gifts xg ON n.type = 'xmas_gift' AND xg.id = n.ref_id
             LEFT JOIN ad_campaigns adc ON n.type IN ('ad_approved', 'ad_rejected', 'ad_finished') AND adc.id = n.ref_id
             LEFT JOIN conversations grp ON n.type IN ('suggest_group', 'group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator', 'group_removed') AND grp.id = n.ref_id
             LEFT JOIN post_polls pp ON pp.post_id = p.id
             LEFT JOIN events ev ON ev.id = p.event_id
             LEFT JOIN songs ps ON ps.id = p.song_id
             LEFT JOIN communities pc ON pc.id = p.community_id
             LEFT JOIN gift_sends cgs ON cgs.id = c.gift_send_id
             LEFT JOIN stories st ON n.type IN ('new_story', 'friend_story', 'story_mention', 'story_reaction') AND st.id = n.ref_id
             LEFT JOIN live_sessions ls ON n.type = 'live_started' AND ls.id = n.ref_id
             LEFT JOIN community_staff_alerts csa ON n.type = 'community_staff_alert' AND csa.id = n.ref_id";

    /**
     * Avisos sin leer posteriores a $afterId, del más antiguo al más reciente (avisos del teléfono), cada uno con
     * la pantalla de la app que abre ("link", relativa: post.php?id=5).
     *
     * @return list<array>
     */
    public static function unreadSince(int $userId, int $afterId, int $limit): array
    {
        $rows = self::fetchAll(
            self::LIST_SQL . " WHERE n.user_id = ? AND n.id > ? AND n.read_at IS NULL AND n.push_done = 0 AND (n.actor_id IS NULL OR a.status = 'active')
             ORDER BY n.id ASC LIMIT " . max(1, min(50, $limit)),
            [$userId, $afterId]
        );
        return array_map(static fn (array $r) => self::present($r), $rows);
    }

    /** Pantalla de la app para un aviso (las rutas que entiende el enlace trevix://open/...). */
    private static function appLink(array $r): string
    {
        $type = (string) $r['type'];
        $meta = self::meta($r);
        $photoKind = ((int) ($r['ref_id'] ?? 0) === 2) ? 'cover' : 'avatar';
        return match (true) {
            $type === 'birthday'                                  => 'birthday.php?id=' . (int) ($r['ref_id'] ?? 0),
            in_array($type, self::WALLET_TYPES, true)             => 'wallet.php',
            $type === 'collaborator_enabled'                      => 'wallet.php?tab=collaborator',
            $type === 'gift'                                      => 'gifts.php?tab=received',
            $type === 'xmas_gift' && !empty($r['xmas_tree_id'])   => 'xmas.php?tree=' . (int) $r['xmas_tree_id'],
            $type === 'xmas_gift', $type === 'xmas_open'          => 'xmas.php?mine=1',
            in_array($type, self::AD_TYPES, true)                 => 'ads.php',
            in_array($type, ['profile_photo_like', 'profile_photo_comment'], true)
                => 'profile.php?photo=' . $photoKind,
            in_array($type, NotificationCatalog::ACCOUNT_STATUS, true) => 'appeals.php',
            $type === 'verification_rejected'                      => 'notifications.php?tab=verification',
            $type === 'subscription'                               => 'wallet.php?tab=subscribers',
            $type === 'song_approved' && !empty($r['song_id'])     => 'music.php?id=' . (int) $r['song_id'],
            $type === 'announcement' && !empty($meta['link'])      => (string) $meta['link'],
            $type === 'support_closed' && !empty($meta['conversation_id']) => 'messages.php?c=' . (int) $meta['conversation_id'],
            $type === 'content_restored' && !empty($r['ref_id'])   => 'post.php?id=' . (int) $r['ref_id'],
            $type === 'verified_granted' && !empty($r['owner_username']) => 'profile.php?u=' . rawurlencode((string) $r['owner_username']),
            $type === 'community_status' && !empty($meta['slug'])  => 'community.php?c=' . rawurlencode((string) $meta['slug']),
            $type === 'community_request' && !empty($r['community_slug']) => 'community.php?c=' . rawurlencode((string) $r['community_slug']) . '&tab=requests',
            $type === 'story_reaction' && !empty($r['owner_username']) => 'stories.php?u=' . rawurlencode((string) $r['owner_username']),
            $type === 'suggest_community' && !empty($r['community_slug'])
                                                                   => 'community.php?c=' . rawurlencode((string) $r['community_slug']),
            $type === 'suggest_group' && !empty($r['group_invite_code'])
                                                                   => 'g.php?c=' . rawurlencode((string) $r['group_invite_code']),
            in_array($type, ['group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator'], true) && !empty($r['ref_id'])
                                                                   => 'messages.php?c=' . (int) $r['ref_id'],
            str_starts_with($type, 'entity_verification_') && !empty($r['ev_community_slug'])
                                                                   => 'community.php?c=' . rawurlencode((string) $r['ev_community_slug']),
            str_starts_with($type, 'entity_verification_') && ($r['ev_entity_type'] ?? '') === 'group' && !empty($r['ev_entity_id'])
                                                                   => 'messages.php?c=' . (int) $r['ev_entity_id'],
            $type === 'verification_approved' && !empty($r['owner_username'])
                                                                   => 'profile.php?u=' . rawurlencode((string) $r['owner_username']),
            in_array($type, ['new_story', 'friend_story', 'story_mention'], true) && !empty($r['username']) => 'stories.php?u=' . rawurlencode((string) $r['username']),
            $type === 'live_started' && !empty($r['ref_id']) && ($r['live_status'] ?? '') === 'active' => 'livekit-live.php?id=' . (int) $r['ref_id']
                . (!empty($r['username']) ? '&u=' . rawurlencode((string) $r['username']) : ''),
            in_array($type, self::SONG_TYPES, true), in_array($type, self::SYSTEM_TYPES, true) => 'notifications.php',
            $r['post_id'] !== null                                => 'post.php?id=' . (int) $r['post_id']
                . ($r['comment_id'] !== null ? '&comment=' . (int) $r['comment_id'] : ''),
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
                    ou.username AS owner_username, grp.invite_code AS group_invite_code,
                    evr.subject_type AS ev_entity_type, evr.subject_id AS ev_entity_id, evc.slug AS ev_community_slug
             FROM notifications n
             LEFT JOIN users a ON a.id = n.actor_id
             LEFT JOIN users ou ON ou.id = n.user_id
             LEFT JOIN communities cm ON cm.id = n.community_id
             LEFT JOIN conversations grp ON n.type IN (\'suggest_group\', \'group_added\', \'group_request\', \'group_accepted\', \'group_admin\', \'group_moderator\', \'group_removed\') AND grp.id = n.ref_id
             LEFT JOIN entity_verification_requests evr ON n.type IN (\'entity_verification_approved\', \'entity_verification_rejected\') AND evr.id = n.ref_id
             LEFT JOIN communities evc ON evr.subject_type = \'community\' AND evc.id = evr.subject_id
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
            'SELECT id, actor_id, post_id, comment_id, community_id, ref_id, type FROM notifications WHERE id = ? AND user_id = ? LIMIT 1',
            [$id, $userId]
        );
    }

    public static function deleteFromCommunity(int $userId, int $communityId): int
    {
        return self::execute('DELETE FROM notifications WHERE user_id = ? AND community_id = ? AND actor_id IS NOT NULL', [$userId, $communityId]);
    }

    public static function deleteFromGroup(int $userId, int $groupId): int
    {
        $types = array_values(array_diff(NotificationCatalog::GROUPS, ['group_removed']));
        return self::execute(
            'DELETE FROM notifications WHERE user_id = ? AND ref_id = ? AND type IN (' . implode(',', array_fill(0, count($types), '?')) . ')',
            array_merge([$userId, $groupId], $types)
        );
    }

    private static function meta(array $r): array
    {
        $raw = $r['meta'] ?? null;
        $data = is_string($raw) && $raw !== '' ? json_decode($raw, true) : null;
        return is_array($data) ? $data : [];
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
        if (in_array($n['type'] ?? '', ['xmas_gift', 'xmas_open'], true)) {
            return url('xmas.php', ['mine' => 1]);
        }
        if (in_array($n['type'] ?? '', self::AD_TYPES, true)) {
            return url('ads.php') . (!empty($n['ref_id']) ? '#anuncio-' . (int) $n['ref_id'] : '');
        }
        if (str_starts_with((string) ($n['type'] ?? ''), 'entity_verification_')) {
            if (!empty($n['ev_community_slug'])) {
                return url('community.php', ['c' => $n['ev_community_slug']]);
            }
            if (($n['ev_entity_type'] ?? '') === 'group' && !empty($n['ev_entity_id'])) {
                return url('messages.php', ['c' => (int) $n['ev_entity_id']]);
            }
        }
        if (($n['type'] ?? '') === 'verification_approved' && !empty($n['owner_username'])) {
            return url('profile.php', ['u' => $n['owner_username']]);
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
        if (in_array($n['type'] ?? '', ['account_restricted', 'account_unrestricted', 'account_suspended', 'account_banned', 'account_restored', 'warning_revoked', 'content_hidden', 'content_removed', 'appeal_received'], true)) {
            return url('appeals.php');
        }
        if (($n['type'] ?? '') === 'content_restored' && !empty($n['ref_id'])) {
            return url('post.php', ['id' => (int) $n['ref_id']]);
        }
        if (($n['type'] ?? '') === 'story_reaction' && !empty($n['owner_username'])) {
            return url('stories.php', ['u' => $n['owner_username']]);
        }
        if (($n['type'] ?? '') === 'friend_story' && !empty($n['username'])) {
            return url('stories.php', ['u' => $n['username']]);
        }
        if (($n['type'] ?? '') === 'suggest_group' && !empty($n['group_invite_code'])) {
            return url('g.php', ['c' => $n['group_invite_code']]);
        }
        if (in_array($n['type'] ?? '', ['group_added', 'group_request', 'group_accepted', 'group_admin', 'group_moderator'], true) && !empty($n['ref_id'])) {
            return url('messages.php', ['c' => (int) $n['ref_id']]);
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
        $type = (string) $r['type'];
        $meta = self::meta($r);
        $content = NotificationCatalog::content($r);
        $isComment = in_array($type, ['comment', 'reply', 'thread_reply', 'comment_like', 'community_comment'], true) || ($type === 'mention' && $r['comment_id'] !== null);
        if ($isComment && ($r['comment_body'] ?? null) === null) {
            $r['comment_body'] = !empty($r['comment_gift'])
                ? t('Regalo: {gift}', ['gift' => (string) $r['comment_gift']])
                : (!empty($r['comment_media']) ? t('Foto') : null);
        } elseif ($isComment && !empty($r['comment_media'])) {
            $r['comment_body'] = t('Foto') . ' · ' . $r['comment_body'];
        }
        $community = ['community' => (string) ($r['community_name'] ?? t('una comunidad'))];
        $song = ['song' => (string) ($r['song_title'] ?? t('tu canción'))];
        $money = ['amount' => \Trevix\Services\WalletService::money((int) ($r['wallet_amount'] ?? 0))];
        $adRefund = ['amount' => \Trevix\Services\WalletService::money((int) ($r['ad_refunded'] ?? 0))];
        $text = NotificationCatalog::text($type, $r, $meta, $content) ?? match ($r['type']) {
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
            'community_invite'   => t('te está invitando a unirte a la comunidad {community}.', $community),
            'community_staff_alert' => t('el equipo de TREVIX envió un aviso sobre {community}. Revisa el mensaje en la comunidad.', $community),
            'story_mention'      => t('te mencionó en su historia.'),
            'event_going'        => t('asistirá a tu evento.'),
            'featured'           => t('destacó tu publicación: aparece arriba en el inicio y en Destacados.'),
            'warning'            => t('te dio una advertencia. Revisa las normas de la comunidad o apélala si crees que es un error.'),
            'appeal_accepted'    => match ($r['appeal_type'] ?? '') {
                'suspension' => t('aceptó tu apelación: levantamos la suspensión de tu cuenta.'),
                'deletion'   => t('aceptó tu apelación: cancelamos la eliminación de tu cuenta.'),
                default      => t('aceptó tu apelación: retiramos la advertencia.'),
            },
            'follow_request'     => t('quiere seguirte.'),
            'system'             => t('te envió un aviso.'),
            'appeal_rejected'    => t('revisó tu apelación y la sanción se mantiene.'),
            'verification_approved' => t('verificó tu cuenta: la insignia ya aparece junto a tu nombre.'),
            'verification_rejected' => t('no aprobó tu solicitud de verificado.'),
            'entity_verification_approved' => ($r['ev_entity_type'] ?? '') === 'group'
                ? t('verificó tu grupo «{name}»: la insignia ya aparece junto al nombre.', ['name' => (string) ($r['ev_entity_name'] ?? '')])
                : t('verificó tu comunidad «{name}»: la insignia ya aparece junto al nombre.', ['name' => (string) ($r['ev_entity_name'] ?? '')]),
            'entity_verification_rejected' => ($r['ev_entity_type'] ?? '') === 'group'
                ? t('no aprobó la verificación de tu grupo «{name}».', ['name' => (string) ($r['ev_entity_name'] ?? '')])
                : t('no aprobó la verificación de tu comunidad «{name}».', ['name' => (string) ($r['ev_entity_name'] ?? '')]),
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
            'ad_approved'        => t('aprobó tu anuncio de ODA-DS: ya se está mostrando en el feed.'),
            'ad_rejected'        => ($r['ad_status'] ?? '') === 'removed'
                ? t('retiró tu anuncio de ODA-DS. Devolvimos {amount} a tu monedero.', $adRefund)
                : t('no aprobó tu anuncio de ODA-DS. Devolvimos {amount} a tu monedero.', $adRefund),
            'ad_finished'        => (int) ($r['ad_refunded'] ?? 0) > 0
                ? t('terminó de mostrar tu anuncio de ODA-DS: llegó a {n} personas. Devolvimos {amount} por los días con menos alcance.', $adRefund + ['n' => (int) ($r['ad_impressions'] ?? 0)])
                : t('terminó de mostrar tu anuncio de ODA-DS: llegó a {n} personas.', ['n' => (int) ($r['ad_impressions'] ?? 0)]),
            'oauth_app_approved' => t('aprobó tu app OAuth: ya puedes usar el inicio de sesión con TREVIX.'),
            'oauth_app_rejected' => t('no aprobó tu solicitud de app OAuth.'),
            'xmas_gift'          => t('🎁 ¡Has recibido un regalo de Navidad! Te dejó un regalo bajo tu árbol.'),
            'xmas_open'          => t('🎄 ¡ES HORA DE ABRIR TUS REGALOS! Entra a tu árbol y descubre quién te regaló.'),
            'new_note'           => t('compartió una nota nueva.'),
            'new_story'          => t('subió una historia nueva.'),
            'live_started'       => t('está en vivo ahora. Entra a mirar.'),
            'suggest_user'       => t('podría interesarte conectar en TREVIX.'),
            'suggest_community'  => t('te recomendamos unirte a la comunidad «{community}».', $community),
            'suggest_group'      => t('te recomendamos unirte al grupo «{group}».', ['group' => (string) ($r['group_title'] ?? 'TREVIX')]),
            'suggest_post'       => t('publicó algo que te puede interesar.'),
            'group_added'        => t('te añadió al grupo «{group}».', ['group' => (string) ($r['group_title'] ?? 'TREVIX')]),
            'group_request'      => t('pidió unirse al grupo «{group}».', ['group' => (string) ($r['group_title'] ?? 'TREVIX')]),
            'group_accepted'     => t('aceptó tu solicitud en «{group}».', ['group' => (string) ($r['group_title'] ?? 'TREVIX')]),
            'group_admin'        => t('te nombró administrador de «{group}».', ['group' => (string) ($r['group_title'] ?? 'TREVIX')]),
            default              => $r['actor_id'] !== null ? t('interactuó contigo.') : t('te envió un aviso.'),
        };
        $excerpt = $isComment ? $r['comment_body'] : (in_array($r['type'], ['mention', 'new_post', 'friend_post', 'suggest_post'], true)
            ? (($r['post_body'] ?? null) ?: (($r['post_event_title'] ?? null) ?: ($r['post_song_title'] ?? null)))
            : NotificationCatalog::excerpt($type, $r, $meta));
        if ($r['type'] === 'new_note') {
            $excerpt = $r['note_body'] ?? null;
        }
        if (in_array($r['type'], ['song_rejected', 'song_removed'], true)) {
            $excerpt = $r['song_note'] !== null ? t('Motivo: {reason}', ['reason' => $r['song_note']]) : null;
        } elseif ($r['type'] === 'warning') {
            $excerpt = $r['warning_reason'] !== null ? t('Motivo: {reason}', ['reason' => $r['warning_reason']]) : null;
        } elseif ($r['type'] === 'verification_rejected') {
            $excerpt = $r['verification_note'] !== null ? t('Motivo: {reason}', ['reason' => $r['verification_note']]) : null;
        } elseif ($r['type'] === 'entity_verification_rejected') {
            $excerpt = !empty($r['ev_note']) ? t('Motivo: {reason}', ['reason' => $r['ev_note']]) : null;
        } elseif (in_array($r['type'], ['appeal_accepted', 'appeal_rejected'], true)) {
            $excerpt = !empty($r['appeal_note']) ? t('Nota del equipo: {note}', ['note' => $r['appeal_note']]) : null;
        } elseif (in_array($r['type'], ['topup_rejected', 'withdrawal_rejected', 'wallet_adjusted'], true)) {
            $excerpt = !empty($r['wallet_note']) ? t('Motivo: {reason}', ['reason' => $r['wallet_note']]) : null;
        } elseif ($r['type'] === 'ad_rejected') {
            $excerpt = !empty($r['ad_note']) ? t('Motivo: {reason}', ['reason' => $r['ad_note']]) : null;
        }

        $entity = null;
        if (!empty($r['ev_entity_id'])) {
            $entity = [
                'kind'        => (string) $r['ev_entity_type'],
                'id'          => (int) $r['ev_entity_id'],
                'name'        => (string) ($r['ev_entity_name'] ?? ''),
                'avatar'      => $r['ev_entity_avatar'] ?? null,
                'slug'        => $r['ev_community_slug'] ?? null,
                'invite_code' => $r['ev_group_invite'] ?? null,
                'verified'    => !empty($r['ev_entity_verified']),
            ];
        } elseif ($type === 'suggest_community' && !empty($r['community_id'])) {
            $entity = [
                'kind' => 'community', 'id' => (int) $r['community_id'], 'name' => (string) $r['community_name'],
                'avatar' => $r['community_avatar'], 'slug' => $r['community_slug'], 'invite_code' => null,
                'verified' => !empty($r['community_verified']),
            ];
        } elseif ($type === 'suggest_group' && !empty($r['group_invite_code'])) {
            $entity = [
                'kind' => 'group', 'id' => (int) $r['ref_id'], 'name' => (string) $r['group_title'],
                'avatar' => $r['group_avatar'], 'slug' => null, 'invite_code' => $r['group_invite_code'],
                'verified' => !empty($r['group_verified']),
            ];
        }
        $hideActor = $entity !== null && str_starts_with($type, 'suggest_');
        $sensitive = !empty($r['post_adult']) || !empty($r['post_spoiler']) || !empty($r['live_adult']);
        $out = [
            'id'         => (int) $r['id'],
            'type'       => $r['type'],
            'actor'      => $r['actor_id'] !== null && !$hideActor ? [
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
            'entity'     => $entity,
            'content'    => $content,
            'group'      => NotificationCatalog::group($type),
            'label'      => NotificationCatalog::label($type, $content),
            'link'       => self::appLink($r),
            'sensitive'  => $sensitive,
            'live_active'=> $type === 'live_started' && ($r['live_status'] ?? '') === 'active',
            'joined'     => !empty($r['joined']),
            'actor_following' => !empty($r['actor_following']),
            'community_name'  => $r['community_name'] ?? $r['post_community_name'] ?? null,
            'post_id'    => $r['post_id'] !== null ? (int) $r['post_id'] : null,
            'comment_id' => $r['comment_id'] !== null ? (int) $r['comment_id'] : null,
            'community_id' => $r['community_id'] !== null ? (int) $r['community_id'] : null,
            'song_id'    => $r['song_id'] !== null ? (int) $r['song_id'] : null,
            'ref_id'     => $r['ref_id'] !== null ? (int) $r['ref_id'] : null,
            'read'       => $r['read_at'] !== null,
            'created_at' => $r['created_at'],
            'url'        => url('notifications.php', ['open' => (int) $r['id']]),
        ];
        $out['actions'] = NotificationCatalog::actions($out);
        return $out;
    }
}
