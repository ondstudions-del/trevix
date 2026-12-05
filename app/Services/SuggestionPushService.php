<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Model;
use Trevix\Models\Notification;
use Trevix\Models\People;

/**
 * Envía de vez en cuando avisos de personas y comunidades que podrían interesar, con pausas entre envíos
 * para no parecer spam. Pensado para un cron diario (p. ej. una vez al día).
 */
final class SuggestionPushService extends Model
{
    private const BATCH = 180;
    private const GLOBAL_HOURS = 36;
    private const FRIEND_HOURS = 72;
    private const COMMUNITY_HOURS = 96;
    private const REF_REPEAT_DAYS = 30;
    private const MIN_ACCOUNT_HOURS = 48;

    /** @return array{sent: int, skipped: int, friend: int, community: int} */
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

        $stats = ['sent' => 0, 'skipped' => 0, 'friend' => 0, 'community' => 0];
        foreach ($userIds as $uid) {
            $kind = self::dispatch($uid);
            if ($kind === null) {
                ++$stats['skipped'];
                continue;
            }
            ++$stats['sent'];
            ++$stats[$kind];
        }
        return $stats;
    }

    private static function dispatch(int $userId): ?string
    {
        $last = self::lastSent($userId);
        $preferCommunity = $last === null || ($last['kind'] ?? '') === 'friend';
        $order = $preferCommunity ? ['community', 'friend'] : ['friend', 'community'];
        foreach ($order as $kind) {
            if (!self::kindCooldownOk($userId, $kind)) {
                continue;
            }
            $sent = $kind === 'friend' ? self::sendFriend($userId) : self::sendCommunity($userId);
            if ($sent) {
                return $kind;
            }
        }
        return null;
    }

    private static function sendFriend(int $userId): bool
    {
        $suggestions = People::suggestions($userId, 8)['users'];
        foreach ($suggestions as $u) {
            $targetId = (int) $u['id'];
            if ($targetId < 1 || self::refRecentlySent($userId, 'friend', $targetId)) {
                continue;
            }
            if (Notification::notifySuggestUser($userId, $targetId)) {
                self::logSent($userId, 'friend', $targetId);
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
        $hours = $kind === 'friend' ? self::FRIEND_HOURS : self::COMMUNITY_HOURS;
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
            'SELECT kind, sent_at FROM suggestion_push_sent WHERE user_id = ? ORDER BY sent_at DESC, id DESC LIMIT 1',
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