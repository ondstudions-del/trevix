<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Core\Config;

/**
 * Cuenta conversacional automatizada (panel MICHAEL AI): resolución de la cuenta vinculada,
 * memoria por persona, estado por chat y estadísticas del panel.
 */
final class MichaelAi extends Model
{
    private static array|false|null $account = null;

    public static function account(): ?array
    {
        if (self::$account === null) {
            $username = mb_strtolower(trim((string) Config::get('app.michael_ai.username', '')));
            self::$account = $username !== ''
                ? (self::fetchOne(
                    "SELECT id, username, display_name, avatar_path, status, created_at
                     FROM users WHERE username = ? AND status = 'active' LIMIT 1",
                    [$username]
                ) ?? false)
                : false;
        }
        return self::$account ?: null;
    }

    public static function accountId(): ?int
    {
        $account = self::account();
        return $account !== null ? (int) $account['id'] : null;
    }

    public static function isAccount(int $userId): bool
    {
        return $userId > 0 && self::accountId() === $userId;
    }

    /** Contexto seguro de la persona (sin correo ni datos sensibles). */
    public static function userContext(int $userId): ?array
    {
        return self::fetchOne(
            "SELECT u.id, u.username, u.display_name, u.locale, u.created_at,
                    u.is_verified, u.is_private, u.followers_count, u.posts_count
             FROM users u WHERE u.id = ? AND u.status = 'active' LIMIT 1",
            [$userId]
        );
    }

    public static function lastMessageFrom(int $conversationId, int $userId): int
    {
        return (int) self::fetchValue(
            "SELECT COALESCE(MAX(id), 0) FROM messages
             WHERE conversation_id = ? AND sender_id = ? AND kind = 'message' AND deleted_at IS NULL",
            [$conversationId, $userId]
        );
    }

    public static function answeredAfter(int $conversationId, int $accountId, int $messageId): bool
    {
        return (bool) self::fetchValue(
            "SELECT 1 FROM messages
             WHERE conversation_id = ? AND sender_id = ? AND id > ? AND kind = 'message' LIMIT 1",
            [$conversationId, $accountId, $messageId]
        );
    }

    /** Alguien del equipo escribió desde la cuenta (no automático) en las últimas $hours horas. */
    public static function humanActive(int $conversationId, int $accountId, int $hours): bool
    {
        return $hours > 0 && (bool) self::fetchValue(
            "SELECT 1 FROM messages
             WHERE conversation_id = ? AND sender_id = ? AND sent_by_michael = 0 AND kind = 'message'
               AND created_at > NOW() - INTERVAL ? HOUR LIMIT 1",
            [$conversationId, $accountId, $hours]
        );
    }

    /** @return list<array> */
    public static function history(int $conversationId, int $limit): array
    {
        $rows = self::fetchAll(
            "SELECT id, sender_id, body, context, e2ee_epoch, media_path, media_mime, media_cleared_at, view_once,
                    gif_kind, gif_title, location_lat, location_name, song_id, story_id, shared_post_id,
                    sent_by_michael, created_at
             FROM messages
             WHERE conversation_id = ? AND kind = 'message' AND deleted_at IS NULL
               AND (expires_at IS NULL OR expires_at > NOW())
             ORDER BY id DESC LIMIT " . max(1, min(60, $limit)),
            [$conversationId]
        );
        return array_reverse($rows);
    }

    public static function markBot(int $messageId): void
    {
        self::execute('UPDATE messages SET sent_by_michael = 1 WHERE id = ?', [$messageId]);
    }

    public static function memory(int $userId): ?array
    {
        return self::fetchOne('SELECT * FROM michael_memory WHERE user_id = ? LIMIT 1', [$userId]);
    }

    public static function touchMemory(int $userId, int $inbound = 0, int $outbound = 0): void
    {
        self::execute(
            'INSERT INTO michael_memory (user_id, message_count, first_at, last_at)
             VALUES (?, ?, NOW(), NOW())
             ON DUPLICATE KEY UPDATE
                message_count = message_count + VALUES(message_count),
                last_at = NOW()',
            [$userId, max(0, $inbound + $outbound)]
        );
    }

    public static function saveMemory(int $userId, ?string $nickname, ?string $preferences, ?string $summary): void
    {
        $nickname = $nickname !== null && $nickname !== '' ? mb_substr(trim($nickname), 0, 80) : null;
        $preferences = $preferences !== null && $preferences !== '' ? mb_substr(trim($preferences), 0, 4000) : null;
        $summary = $summary !== null && $summary !== '' ? mb_substr(trim($summary), 0, 4000) : null;
        self::execute(
            'INSERT INTO michael_memory (user_id, nickname, preferences, summary, message_count, first_at, last_at)
             VALUES (?, ?, ?, ?, 0, NOW(), NOW())
             ON DUPLICATE KEY UPDATE
                nickname = COALESCE(VALUES(nickname), nickname),
                preferences = COALESCE(VALUES(preferences), preferences),
                summary = COALESCE(VALUES(summary), summary),
                last_at = NOW()',
            [$userId, $nickname, $preferences, $summary]
        );
    }

    public static function clearMemory(int $userId): bool
    {
        return self::execute('DELETE FROM michael_memory WHERE user_id = ?', [$userId]) > 0;
    }

    public static function chatState(int $conversationId): ?array
    {
        return self::fetchOne('SELECT * FROM michael_chat_state WHERE conversation_id = ? LIMIT 1', [$conversationId]);
    }

    public static function ensureChat(int $conversationId, int $peerUserId): void
    {
        self::execute(
            'INSERT IGNORE INTO michael_chat_state (conversation_id, peer_user_id) VALUES (?, ?)',
            [$conversationId, $peerUserId]
        );
    }

    public static function bumpInbound(int $conversationId, int $peerUserId): void
    {
        self::ensureChat($conversationId, $peerUserId);
        self::execute(
            'UPDATE michael_chat_state
             SET inbound_count = inbound_count + 1, last_inbound_at = NOW(), updated_at = NOW()
             WHERE conversation_id = ?',
            [$conversationId]
        );
        self::touchMemory($peerUserId, 1, 0);
    }

    public static function bumpOutbound(int $conversationId, int $peerUserId): void
    {
        self::ensureChat($conversationId, $peerUserId);
        self::execute(
            'UPDATE michael_chat_state
             SET outbound_count = outbound_count + 1, last_outbound_at = NOW(), updated_at = NOW(), last_error = NULL
             WHERE conversation_id = ?',
            [$conversationId]
        );
        self::touchMemory($peerUserId, 0, 1);
    }

    public static function setChatError(int $conversationId, string $error): void
    {
        self::execute(
            'UPDATE michael_chat_state SET last_error = ?, updated_at = NOW() WHERE conversation_id = ?',
            [mb_substr($error, 0, 500), $conversationId]
        );
    }

    public static function setManualPause(int $conversationId, bool $paused): bool
    {
        return self::execute(
            'UPDATE michael_chat_state SET manual_pause = ?, updated_at = NOW() WHERE conversation_id = ?',
            [$paused ? 1 : 0, $conversationId]
        ) > 0;
    }

    public static function executeResume(int $conversationId): bool
    {
        return self::execute(
            'UPDATE michael_chat_state
             SET manual_pause = 0, auto_paused_until = NULL, updated_at = NOW()
             WHERE conversation_id = ?',
            [$conversationId]
        ) > 0;
    }

    public static function pauseAutomation(int $conversationId, int $peerUserId, int $hours): void
    {
        self::ensureChat($conversationId, $peerUserId);
        if ($hours <= 0) {
            return;
        }
        self::execute(
            'UPDATE michael_chat_state
             SET auto_paused_until = NOW() + INTERVAL ? HOUR, updated_at = NOW()
             WHERE conversation_id = ?',
            [$hours, $conversationId]
        );
    }

    public static function isPaused(int $conversationId, int $accountId, int $humanPauseHours): bool
    {
        $state = self::chatState($conversationId);
        if ($state !== null) {
            if ((int) $state['manual_pause'] === 1) {
                return true;
            }
            if (!empty($state['auto_paused_until']) && strtotime((string) $state['auto_paused_until']) > time()) {
                return true;
            }
        }
        return self::humanActive($conversationId, $accountId, $humanPauseHours);
    }

    public static function stats(): array
    {
        $accountId = self::accountId();
        if ($accountId === null) {
            return [
                'conversations' => 0, 'sent' => 0, 'received' => 0, 'users' => 0,
                'active_day' => 0, 'active_week' => 0, 'bot_today' => 0, 'bot_week' => 0,
            ];
        }
        return [
            'conversations' => (int) self::fetchValue(
                "SELECT COUNT(*) FROM conversation_participants p
                 JOIN conversations c ON c.id = p.conversation_id AND c.type = 'direct'
                 WHERE p.user_id = ?",
                [$accountId]
            ),
            'sent' => (int) self::fetchValue(
                'SELECT COUNT(*) FROM messages WHERE sender_id = ? AND kind = \'message\' AND deleted_at IS NULL',
                [$accountId]
            ),
            'received' => (int) self::fetchValue(
                "SELECT COUNT(*) FROM messages m
                 JOIN conversation_participants p ON p.conversation_id = m.conversation_id AND p.user_id = ?
                 WHERE m.sender_id <> ? AND m.kind = 'message' AND m.deleted_at IS NULL",
                [$accountId, $accountId]
            ),
            'users' => (int) self::fetchValue('SELECT COUNT(*) FROM michael_memory', []),
            'active_day' => (int) self::fetchValue(
                'SELECT COUNT(*) FROM michael_memory WHERE last_at > NOW() - INTERVAL 1 DAY',
                []
            ),
            'active_week' => (int) self::fetchValue(
                'SELECT COUNT(*) FROM michael_memory WHERE last_at > NOW() - INTERVAL 7 DAY',
                []
            ),
            'bot_today' => (int) self::fetchValue(
                'SELECT COUNT(*) FROM messages WHERE sender_id = ? AND sent_by_michael = 1 AND created_at > NOW() - INTERVAL 1 DAY',
                [$accountId]
            ),
            'bot_week' => (int) self::fetchValue(
                'SELECT COUNT(*) FROM messages WHERE sender_id = ? AND sent_by_michael = 1 AND created_at > NOW() - INTERVAL 7 DAY',
                [$accountId]
            ),
        ];
    }

    /**
     * Chats directos de la cuenta vinculada para el panel.
     *
     * @return array{chats: list<array>, hasMore: bool}
     */
    public static function adminChats(?string $q, int $page, int $limit): array
    {
        $accountId = self::accountId();
        if ($accountId === null) {
            return ['chats' => [], 'hasMore' => false];
        }
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $params = [$accountId, $accountId];
        $where = 'p.user_id = ? AND c.type = \'direct\'';
        if ($q !== null && $q !== '') {
            $where .= ' AND (u.username LIKE ? OR u.display_name LIKE ?)';
            $like = '%' . str_replace(['%', '_'], ['\\%', '\\_'], $q) . '%';
            $params[] = $like;
            $params[] = $like;
        }
        $rows = self::fetchAll(
            "SELECT c.id AS conversation_id, c.last_message_at, c.last_message_id,
                    lm.body AS last_message_preview,
                    u.id AS peer_user_id, u.username, u.display_name, u.avatar_path, u.is_verified, u.status AS user_status,
                    s.manual_pause, s.auto_paused_until, s.inbound_count, s.outbound_count, s.last_error,
                    m.nickname, m.message_count AS memory_messages, m.last_at AS memory_last_at
             FROM conversation_participants p
             JOIN conversations c ON c.id = p.conversation_id
             JOIN conversation_participants p2 ON p2.conversation_id = c.id AND p2.user_id <> ?
             JOIN users u ON u.id = p2.user_id
             LEFT JOIN messages lm ON lm.id = c.last_message_id
             LEFT JOIN michael_chat_state s ON s.conversation_id = c.id
             LEFT JOIN michael_memory m ON m.user_id = u.id
             WHERE $where
             ORDER BY COALESCE(c.last_message_at, c.created_at) DESC, c.id DESC
             LIMIT " . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit),
            $params
        );
        return ['chats' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function logAdmin(?int $staffId, string $action, ?int $conversationId = null, ?int $peerUserId = null, string $detail = ''): void
    {
        self::execute(
            'INSERT INTO michael_admin_log (staff_id, action, conversation_id, peer_user_id, detail) VALUES (?, ?, ?, ?, ?)',
            [$staffId, mb_substr($action, 0, 64), $conversationId, $peerUserId, mb_substr($detail, 0, 500)]
        );
    }

    /** @return list<array> */
    public static function adminLogs(int $limit = 40): array
    {
        return self::fetchAll(
            'SELECT l.*, u.username AS staff_username, u.display_name AS staff_name
             FROM michael_admin_log l
             LEFT JOIN users u ON u.id = l.staff_id
             ORDER BY l.id DESC
             LIMIT ' . max(1, min(100, $limit))
        );
    }

    public static function deleteConversationTrail(int $conversationId): void
    {
        self::execute('DELETE FROM michael_chat_state WHERE conversation_id = ?', [$conversationId]);
    }
}
