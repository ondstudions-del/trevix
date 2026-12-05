<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Mascota compartida y racha entre dos personas en un chat directo. */
final class ConversationPet extends Model
{
    public static function row(int $conversationId): ?array
    {
        return self::fetchOne('SELECT * FROM conversation_pets WHERE conversation_id = ? LIMIT 1', [$conversationId]);
    }

    public static function member(int $conversationId, int $userId): ?array
    {
        return self::fetchOne(
            'SELECT * FROM conversation_pet_users WHERE conversation_id = ? AND user_id = ? LIMIT 1',
            [$conversationId, $userId]
        );
    }

    /** @return list<array<string,mixed>> */
    public static function members(int $conversationId): array
    {
        return self::fetchAll('SELECT * FROM conversation_pet_users WHERE conversation_id = ?', [$conversationId]);
    }

    public static function partnerIds(int $conversationId): ?array
    {
        $pet = self::row($conversationId);
        if ($pet === null) {
            return null;
        }
        return [(int) $pet['user_a_id'], (int) $pet['user_b_id']];
    }

    public static function isDirectConversation(int $conversationId): bool
    {
        return (string) self::fetchValue('SELECT type FROM conversations WHERE id = ?', [$conversationId]) === 'direct';
    }

    public static function ensureInvite(int $conversationId, int $invitedBy): ?array
    {
        if (!self::isDirectConversation($conversationId)) {
            return null;
        }
        $ids = self::directParticipantIds($conversationId);
        if ($ids === null) {
            return null;
        }
        [$a, $b] = $ids;
        if (self::row($conversationId) !== null) {
            return self::row($conversationId);
        }
        self::execute(
            'INSERT INTO conversation_pets (conversation_id, status, invited_by, user_a_id, user_b_id) VALUES (?, ?, ?, ?, ?)',
            [$conversationId, 'invite', $invitedBy, $a, $b]
        );
        foreach ([$a, $b] as $uid) {
            self::execute(
                'INSERT INTO conversation_pet_users (conversation_id, user_id) VALUES (?, ?)',
                [$conversationId, $uid]
            );
        }
        return self::row($conversationId);
    }

    /** Crea la invitación o la reabre si estaba rechazada. */
    public static function ensureInviteOrReopen(int $conversationId, int $invitedBy): ?array
    {
        $row = self::ensureInvite($conversationId, $invitedBy);
        if ($row === null) {
            return null;
        }
        if (($row['status'] ?? '') === 'declined') {
            self::execute(
                "UPDATE conversation_pets SET status = 'invite', invited_by = ? WHERE conversation_id = ?",
                [$invitedBy, $conversationId]
            );
            self::execute(
                'UPDATE conversation_pet_users SET declined_at = NULL, accepted_at = NULL WHERE conversation_id = ?',
                [$conversationId]
            );
            return self::row($conversationId);
        }
        return $row;
    }

    /** @return array{0:int,1:int}|null */
    private static function directParticipantIds(int $conversationId): ?array
    {
        $rows = self::fetchAll(
            "SELECT user_id FROM conversation_participants WHERE conversation_id = ? AND left_at IS NULL ORDER BY user_id",
            [$conversationId]
        );
        if (count($rows) !== 2) {
            return null;
        }
        return [(int) $rows[0]['user_id'], (int) $rows[1]['user_id']];
    }

    public static function setAccepted(int $conversationId, int $userId): void
    {
        self::execute(
            'UPDATE conversation_pet_users SET accepted_at = COALESCE(accepted_at, NOW()), declined_at = NULL WHERE conversation_id = ? AND user_id = ?',
            [$conversationId, $userId]
        );
    }

    public static function setDeclined(int $conversationId, int $userId): void
    {
        self::execute(
            'UPDATE conversation_pet_users SET declined_at = NOW(), accepted_at = NULL WHERE conversation_id = ? AND user_id = ?',
            [$conversationId, $userId]
        );
        self::execute('UPDATE conversation_pets SET status = ? WHERE conversation_id = ?', ['declined', $conversationId]);
    }

    public static function activateIfReady(int $conversationId): bool
    {
        $members = self::members($conversationId);
        if (count($members) !== 2) {
            return false;
        }
        foreach ($members as $m) {
            if ($m['accepted_at'] === null || $m['declined_at'] !== null) {
                return false;
            }
        }
        self::execute(
            "UPDATE conversation_pets SET status = 'active', stage = 'egg', streak_days = 0 WHERE conversation_id = ? AND status = 'invite'",
            [$conversationId]
        );
        return true;
    }

    public static function markActiveDay(int $conversationId, int $userId, string $today): void
    {
        self::execute(
            'UPDATE conversation_pet_users SET active_on = ? WHERE conversation_id = ? AND user_id = ?',
            [$today, $conversationId, $userId]
        );
    }

    public static function bothActiveToday(int $conversationId, string $today): bool
    {
        $n = (int) self::fetchValue(
            'SELECT COUNT(*) FROM conversation_pet_users WHERE conversation_id = ? AND active_on = ?',
            [$conversationId, $today]
        );
        return $n >= 2;
    }

    public static function missionRow(int $conversationId, string $date, string $key): ?array
    {
        return self::fetchOne(
            'SELECT * FROM conversation_pet_missions WHERE conversation_id = ? AND mission_date = ? AND mission_key = ? LIMIT 1',
            [$conversationId, $date, $key]
        );
    }

    public static function bumpMission(int $conversationId, string $date, string $key, int $goal, int $delta = 1): void
    {
        self::execute(
            'INSERT INTO conversation_pet_missions (conversation_id, mission_date, mission_key, progress, goal)
             VALUES (?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE progress = LEAST(goal, progress + ?)',
            [$conversationId, $date, $key, min($goal, $delta), $goal, $delta]
        );
        self::execute(
            'UPDATE conversation_pet_missions SET completed_at = NOW()
             WHERE conversation_id = ? AND mission_date = ? AND mission_key = ? AND progress >= goal AND completed_at IS NULL',
            [$conversationId, $date, $key]
        );
    }

    public static function addGrowth(int $conversationId, int $points): void
    {
        if ($points < 1) {
            return;
        }
        self::execute(
            'UPDATE conversation_pets SET growth_points = growth_points + ? WHERE conversation_id = ? AND status = ?',
            [$points, $conversationId, 'active']
        );
        $pet = self::row($conversationId);
        if ($pet === null) {
            return;
        }
        $level = max(1, (int) $pet['growth_level']);
        $need = $level * 100;
        while ((int) $pet['growth_points'] >= $need) {
            $level++;
            self::execute(
                'UPDATE conversation_pets SET growth_level = ?, growth_points = growth_points - ? WHERE conversation_id = ?',
                [$level, $need, $conversationId]
            );
            $pet = self::row($conversationId);
            if ($pet === null) {
                return;
            }
            $need = $level * 100;
        }
    }

    public static function inviterCountry(int $conversationId): ?string
    {
        $country = self::fetchValue(
            'SELECT u.country FROM conversation_pets p
             LEFT JOIN users u ON u.id = p.invited_by
             WHERE p.conversation_id = ? LIMIT 1',
            [$conversationId]
        );
        return is_string($country) && $country !== '' ? $country : null;
    }

    public static function clearStreakDays(int $conversationId): void
    {
        self::execute(
            'UPDATE conversation_pets SET streak_days = 0 WHERE conversation_id = ? AND status = ?',
            [$conversationId, 'active']
        );
    }

    public static function updateStreak(int $conversationId, string $today): void
    {
        $pet = self::row($conversationId);
        if ($pet === null || $pet['status'] !== 'active') {
            return;
        }
        if (!self::bothActiveToday($conversationId, $today)) {
            return;
        }
        $last = $pet['last_streak_on'] ?? null;
        if ($last === $today) {
            return;
        }
        $yesterday = (new \DateTimeImmutable($today . ' 12:00:00'))->modify('-1 day')->format('Y-m-d');
        $days = (int) $pet['streak_days'];
        if ($last === null) {
            $days = 1;
        } elseif ($last === $yesterday) {
            $days++;
        } else {
            $days = 1;
        }
        $stage = (string) $pet['stage'];
        $hatched = $pet['hatched_at'];
        $hatchedNow = false;
        if ($days >= 3 && $stage === 'egg') {
            $stage = 'baby';
            $hatched = date('Y-m-d H:i:s');
            $hatchedNow = true;
        }
        self::execute(
            'UPDATE conversation_pets SET streak_days = ?, last_streak_on = ?, stage = ?, hatched_at = COALESCE(hatched_at, ?) WHERE conversation_id = ?',
            [$days, $today, $stage, $hatched, $conversationId]
        );
        if ($hatchedNow) {
            $actor = (int) self::fetchValue(
                'SELECT user_id FROM conversation_participants WHERE conversation_id = ? AND left_at IS NULL ORDER BY user_id LIMIT 1',
                [$conversationId]
            );
            if ($actor > 0) {
                Conversation::notice($conversationId, $actor, 'pet:hatched');
            }
        }
    }

    public static function deletePet(int $conversationId): void
    {
        self::execute('DELETE FROM conversation_pets WHERE conversation_id = ?', [$conversationId]);
    }

    public static function updateName(int $conversationId, ?string $name): void
    {
        self::execute('UPDATE conversation_pets SET pet_name = ? WHERE conversation_id = ?', [$name, $conversationId]);
    }

    public static function setHidden(int $conversationId, int $userId, bool $hidden): void
    {
        self::execute(
            'UPDATE conversation_pet_users SET pet_hidden = ? WHERE conversation_id = ? AND user_id = ?',
            [$hidden ? 1 : 0, $conversationId, $userId]
        );
    }

    public static function setAttentionPush(int $conversationId, int $userId, bool $on): void
    {
        self::execute(
            'UPDATE conversation_pet_users SET pet_attention_push = ? WHERE conversation_id = ? AND user_id = ?',
            [$on ? 1 : 0, $conversationId, $userId]
        );
    }
}