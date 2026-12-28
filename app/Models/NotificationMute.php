<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Silencios persistentes de avisos (personas, comunidades y grupos) y sugerencias descartadas. */
final class NotificationMute extends Model
{
    public const KINDS = ['user', 'community', 'group', 'dismiss_user', 'dismiss_group', 'dismiss_comm'];

    public static function add(int $userId, string $kind, int $refId): void
    {
        if ($userId < 1 || $refId < 1 || !in_array($kind, self::KINDS, true)) {
            return;
        }
        self::execute('INSERT IGNORE INTO notification_mutes (user_id, kind, ref_id) VALUES (?, ?, ?)', [$userId, $kind, $refId]);
    }

    public static function remove(int $userId, string $kind, int $refId): bool
    {
        return self::execute('DELETE FROM notification_mutes WHERE user_id = ? AND kind = ? AND ref_id = ?', [$userId, $kind, $refId]) > 0;
    }

    public static function has(int $userId, string $kind, ?int $refId): bool
    {
        if ($refId === null || $refId < 1) {
            return false;
        }
        return (bool) self::fetchValue('SELECT 1 FROM notification_mutes WHERE user_id = ? AND kind = ? AND ref_id = ?', [$userId, $kind, $refId]);
    }

    /** La persona o la comunidad están silenciadas. */
    public static function blocks(int $userId, int $actorId, ?int $communityId = null): bool
    {
        return (bool) self::fetchValue(
            "SELECT 1 FROM notification_mutes m WHERE m.user_id = ?
               AND ((m.kind = 'user' AND m.ref_id = ?) OR (m.kind = 'community' AND m.ref_id = ?))
             LIMIT 1",
            [$userId, $actorId, (int) $communityId]
        );
    }

    /** @return list<array{kind: string, ref_id: int, name: string, avatar: ?string}> */
    public static function listFor(int $userId): array
    {
        $rows = self::fetchAll(
            "SELECT m.kind, m.ref_id,
                    COALESCE(u.display_name, c.name, g.title) AS name,
                    COALESCE(u.avatar_path, c.avatar_path, g.avatar_path) AS avatar
             FROM notification_mutes m
             LEFT JOIN users u ON m.kind IN ('user', 'dismiss_user') AND u.id = m.ref_id
             LEFT JOIN communities c ON m.kind IN ('community', 'dismiss_comm') AND c.id = m.ref_id
             LEFT JOIN conversations g ON m.kind IN ('group', 'dismiss_group') AND g.id = m.ref_id
             WHERE m.user_id = ?
             ORDER BY m.created_at DESC LIMIT 200",
            [$userId]
        );
        $out = [];
        foreach ($rows as $r) {
            if ($r['name'] === null) {
                continue;
            }
            $out[] = ['kind' => (string) $r['kind'], 'ref_id' => (int) $r['ref_id'], 'name' => (string) $r['name'], 'avatar' => $r['avatar']];
        }
        return $out;
    }
}
