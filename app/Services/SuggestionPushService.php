<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Model;
use Trevix\Models\Notification;
use Trevix\Models\People;

/**
 * Envía avisos frecuentes de descubrimiento para mantener a la persona conectada:
 * publicaciones que le pueden interesar, sugerencias de amistad, grupos públicos y comunidades.
 * El cron corre 5 veces al día en horario diurno (máx. 1 aviso cada 5 h por usuario, rotando tipos).
 */
final class SuggestionPushService extends Model
{
    private const BATCH = 400;
    private const GLOBAL_HOURS = 5;
    private const POST_HOURS = 8;
    private const FRIEND_HOURS = 16;
    private const GROUP_HOURS = 20;
    private const COMMUNITY_HOURS = 20;
    private const REF_REPEAT_DAYS = 14;
    private const MIN_ACCOUNT_HOURS = 2;

    private const KINDS = ['post', 'friend', 'group', 'community'];

    /** @return array<string, int> */
    public static function run(int $batch = self::BATCH): array
    {
        $batch = max(1, min(500, $batch));
        $userIds = array_map('intval', array_column(self::fetchAll(
            'SELECT u.id FROM users u
             WHERE u.status = \'active\' AND u.notify_suggestions = 1
               AND u.created_at < DATE_SUB(NOW(), INTERVAL ' . (int) self::MIN_ACCOUNT_HOURS . ' HOUR)
               AND (
                 EXISTS (SELECT 1 FROM push_devices pd WHERE pd.user_id = u.id)
                 OR u.last_seen_at > DATE_SUB(NOW(), INTERVAL 30 DAY)
               )
               AND NOT EXISTS (
                 SELECT 1 FROM suggestion_push_sent s
                 WHERE s.user_id = u.id AND s.sent_at > DATE_SUB(NOW(), INTERVAL ' . (int) self::GLOBAL_HOURS . ' HOUR)
               )
             ORDER BY (
               SELECT COALESCE(MAX(s2.sent_at), \'1970-01-01\') FROM suggestion_push_sent s2 WHERE s2.user_id = u.id
             ) ASC, u.id ASC
             LIMIT ' . $batch
        ), 'id'));

        $stats = ['sent' => 0, 'skipped' => 0, 'post' => 0, 'friend' => 0, 'group' => 0, 'community' => 0];
        foreach ($userIds as $uid) {
            $kind = self::dispatch($uid);
            if ($kind === null) {
                ++$stats['skipped'];
                continue;
            }
            ++$stats['sent'];
            ++$stats[$kind];
        }
        $stats['followup'] = self::followUps(min(200, $batch));
        return $stats;
    }

    /** Recordatorio espaciado (una vez por semana) a cuentas inactivas con actividad pendiente. */
    private static function followUps(int $limit): int
    {
        $rows = self::fetchAll(
            "SELECT * FROM (SELECT u.id,
                    (SELECT COUNT(*) FROM notifications n WHERE n.user_id = u.id AND n.read_at IS NULL AND n.actor_id IS NOT NULL
                        AND n.type NOT IN ('suggest_user', 'suggest_community', 'suggest_group', 'suggest_post')) AS pending
             FROM users u
             WHERE u.status = 'active' AND u.notify_followups = 1
               AND u.last_seen_at < DATE_SUB(NOW(), INTERVAL 3 DAY) AND u.last_seen_at > DATE_SUB(NOW(), INTERVAL 30 DAY)
               AND EXISTS (SELECT 1 FROM push_devices pd WHERE pd.user_id = u.id)
               AND NOT EXISTS (SELECT 1 FROM suggestion_push_sent s WHERE s.user_id = u.id AND s.kind = 'followup'
                               AND s.sent_at > DATE_SUB(NOW(), INTERVAL 7 DAY))
             ) x WHERE x.pending >= 3
             LIMIT " . max(1, $limit)
        );
        foreach ($rows as $r) {
            $uid = (int) $r['id'];
            self::execute("DELETE FROM notifications WHERE user_id = ? AND type = 'followup'", [$uid]);
            Notification::notifySystem($uid, 'followup', $uid, ['count' => (int) $r['pending']]);
            self::logSent($uid, 'followup', $uid);
        }
        return count($rows);
    }

    private static function dispatch(int $userId): ?string
    {
        $last = self::lastSent($userId);
        $lastKind = (string) ($last['kind'] ?? '');
        $idx = array_search($lastKind, self::KINDS, true);
        $start = $idx === false ? 0 : (($idx + 1) % count(self::KINDS));
        $order = array_merge(array_slice(self::KINDS, $start), array_slice(self::KINDS, 0, $start));

        foreach ($order as $kind) {
            if (!self::kindCooldownOk($userId, $kind)) {
                continue;
            }
            $sent = match ($kind) {
                'post'      => self::sendPost($userId),
                'friend'    => self::sendFriend($userId),
                'group'     => self::sendGroup($userId),
                'community' => self::sendCommunity($userId),
            };
            if ($sent) {
                return $kind;
            }
        }
        return null;
    }

    /** Publicación popular o afín a los intereses del usuario que aún no ha visto/dado me gusta. */
    private static function sendPost(int $userId): bool
    {
        $rows = self::fetchAll(
            "SELECT p.id, p.user_id, (p.likes_count * 2 + p.comments_count * 3) AS buzz, " . InterestService::affinitySql($userId) . " AS affinity
             FROM posts p
             JOIN users u ON u.id = p.user_id AND u.status = 'active' AND u.is_private = 0 AND u.is_adult = 0
             LEFT JOIN communities c ON c.id = p.community_id
             WHERE p.visibility = 'public' AND p.status = 'published' AND p.is_adult = 0 AND p.spoiler = 0
               AND (p.expires_at IS NULL OR p.expires_at > NOW())
               AND (p.community_id IS NULL OR (c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0))
               AND p.user_id <> ?
               AND p.created_at > DATE_SUB(NOW(), INTERVAL 7 DAY)
               AND NOT EXISTS (SELECT 1 FROM likes pl WHERE pl.post_id = p.id AND pl.user_id = ?)
               AND NOT EXISTS (SELECT 1 FROM post_views pv WHERE pv.post_id = p.id AND pv.user_id = ?)
               AND NOT EXISTS (SELECT 1 FROM post_not_interested ni WHERE ni.post_id = p.id AND ni.user_id = ?)
               AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = ? AND n.post_id = p.id)
               AND NOT EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = ? AND f.following_id = p.user_id)
               AND NOT EXISTS (SELECT 1 FROM live_sessions ls WHERE ls.announce_post_id = p.id)
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = ? AND b.blocked_id = p.user_id) OR (b.blocker_id = p.user_id AND b.blocked_id = ?))
             ORDER BY (buzz * GREATEST(0.1, 1 + LEAST(affinity, 60) / 6)) DESC, buzz DESC
             LIMIT 12",
            array_fill(0, 8, $userId)
        );
        foreach ($rows as $row) {
            $postId = (int) $row['id'];
            $authorId = (int) $row['user_id'];
            if ($postId < 1 || $authorId < 1 || (float) $row['affinity'] < 0 || self::refRecentlySent($userId, 'post', $postId)) {
                continue;
            }
            if (\Trevix\Models\Post::findVisible($postId, $userId) !== null && Notification::notifySuggestPost($userId, $authorId, $postId)) {
                self::logSent($userId, 'post', $postId);
                return true;
            }
        }
        return false;
    }

    private static function sendFriend(int $userId): bool
    {
        $suggestions = People::suggestions($userId, 12)['users'];
        foreach ($suggestions as $u) {
            $targetId = (int) $u['id'];
            if ($targetId < 1 || !empty($u['is_adult']) || self::refRecentlySent($userId, 'friend', $targetId)) {
                continue;
            }
            if (Notification::notifySuggestUser($userId, $targetId)) {
                self::logSent($userId, 'friend', $targetId);
                return true;
            }
        }
        return false;
    }

    /** Grupo público activo al que el usuario todavía no pertenece. */
    private static function sendGroup(int $userId): bool
    {
        $rows = self::fetchAll(
            "SELECT c.id, ow.user_id AS owner_id, COUNT(cp.user_id) AS members, MAX(c.last_message_at) AS last_at,
                    SUM(EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = ? AND f.following_id = cp.user_id)) AS friends
             FROM conversations c
             JOIN conversation_participants cp ON cp.conversation_id = c.id AND cp.left_at IS NULL
             JOIN conversation_participants ow ON ow.conversation_id = c.id AND ow.role = 'owner' AND ow.left_at IS NULL
             JOIN users o ON o.id = ow.user_id AND o.status = 'active' AND o.is_adult = 0
             WHERE c.type = 'group'
               AND c.visibility = 'public'
               AND c.invite_code IS NOT NULL
               AND c.last_message_at > DATE_SUB(NOW(), INTERVAL 30 DAY)
               AND NOT EXISTS (
                 SELECT 1 FROM conversation_participants me
                 WHERE me.conversation_id = c.id AND me.user_id = ?
               )
               AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = ? AND b.blocked_id = ow.user_id) OR (b.blocker_id = ow.user_id AND b.blocked_id = ?))
               AND NOT EXISTS (SELECT 1 FROM notification_mutes nm WHERE nm.user_id = ? AND nm.kind IN ('group', 'dismiss_group') AND nm.ref_id = c.id)
             GROUP BY c.id, ow.user_id
             HAVING members >= 3
             ORDER BY friends DESC, members DESC, last_at DESC
             LIMIT 10",
            array_fill(0, 5, $userId)
        );
        foreach ($rows as $row) {
            $groupId = (int) $row['id'];
            $ownerId = (int) $row['owner_id'];
            if ($groupId < 1 || $ownerId < 1 || self::refRecentlySent($userId, 'group', $groupId)) {
                continue;
            }
            if (Notification::notifySuggestGroup($userId, $groupId, $ownerId)) {
                self::logSent($userId, 'group', $groupId);
                return true;
            }
        }
        return false;
    }

    private static function sendCommunity(int $userId): bool
    {
        $lists = [
            CommunityRecommendService::recommended($userId, 6),
            CommunityRecommendService::near($userId, 4),
            CommunityRecommendService::popular($userId, 6),
        ];
        foreach ($lists as $rows) {
            foreach ($rows as $c) {
                $communityId = (int) ($c['id'] ?? 0);
                $ownerId = (int) ($c['owner_id'] ?? 0);
                if ($communityId < 1 || $ownerId < 1 || self::refRecentlySent($userId, 'community', $communityId)) {
                    continue;
                }
                if (Notification::notifySuggestCommunity($userId, $communityId, $ownerId)) {
                    self::logSent($userId, 'community', $communityId);
                    return true;
                }
            }
        }
        return false;
    }

    private static function kindCooldownOk(int $userId, string $kind): bool
    {
        $hours = match ($kind) {
            'post'      => self::POST_HOURS,
            'friend'    => self::FRIEND_HOURS,
            'group'     => self::GROUP_HOURS,
            default     => self::COMMUNITY_HOURS,
        };
        return !(bool) self::fetchValue(
            'SELECT 1 FROM suggestion_push_sent WHERE user_id = ? AND kind = ? AND sent_at > DATE_SUB(NOW(), INTERVAL ? HOUR) LIMIT 1',
            [$userId, $kind, $hours]
        );
    }

    private static function refRecentlySent(int $userId, string $kind, int $refId): bool
    {
        return (bool) self::fetchValue(
            'SELECT 1 FROM suggestion_push_sent
             WHERE user_id = ? AND kind = ? AND ref_id = ? AND sent_at > DATE_SUB(NOW(), INTERVAL ? DAY) LIMIT 1',
            [$userId, $kind, $refId, self::REF_REPEAT_DAYS]
        );
    }

    /** @return array{kind: string, sent_at: string}|null */
    private static function lastSent(int $userId): ?array
    {
        return self::fetchOne(
            "SELECT kind, sent_at FROM suggestion_push_sent WHERE user_id = ? AND kind <> 'followup' ORDER BY sent_at DESC, id DESC LIMIT 1",
            [$userId]
        );
    }

    private static function logSent(int $userId, string $kind, int $refId): void
    {
        self::execute(
            'INSERT INTO suggestion_push_sent (user_id, kind, ref_id) VALUES (?, ?, ?)',
            [$userId, $kind, $refId]
        );
    }
}
