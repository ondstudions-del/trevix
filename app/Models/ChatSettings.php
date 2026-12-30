<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Ajustes de chat de una cuenta: filtro de spam y mensajes automáticos de bienvenida y ausencia. */
final class ChatSettings extends Model
{
    public const TEXT_MAX = 300;
    public const AWAY_HOURS = 12;

    public const SPAM_UNKNOWN = 0;
    public const SPAM_YES = 1;
    public const SPAM_NO = 2;

    public const MAP_AUDIENCES = ['friends', 'followers', 'nobody'];

    /** @return array{block_spam:bool, welcome_enabled:bool, welcome_text:string, away_enabled:bool, away_text:string, map_audience:string, map_consent:bool, map_available:bool} */
    public static function of(int $userId): array
    {
        $row = self::fetchOne('SELECT * FROM user_chat_settings WHERE user_id = ? LIMIT 1', [$userId]) ?? [];
        $audience = (string) ($row['map_audience'] ?? 'friends');
        return [
            'map_audience'    => in_array($audience, self::MAP_AUDIENCES, true) ? $audience : 'friends',
            'map_consent'     => !empty($row['map_consent_at']),
            'map_available'   => Post::viewerIsAdult($userId),
            'block_spam'      => !empty($row['block_spam']),
            'welcome_enabled' => !empty($row['welcome_enabled']),
            'welcome_text'    => (string) ($row['welcome_text'] ?? ''),
            'away_enabled'    => !empty($row['away_enabled']),
            'away_text'       => (string) ($row['away_text'] ?? ''),
        ];
    }

    public static function save(int $userId, array $s): void
    {
        self::execute(
            'INSERT INTO user_chat_settings (user_id, block_spam, welcome_enabled, welcome_text, away_enabled, away_text)
             VALUES (?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE block_spam = VALUES(block_spam), welcome_enabled = VALUES(welcome_enabled),
                welcome_text = VALUES(welcome_text), away_enabled = VALUES(away_enabled), away_text = VALUES(away_text)',
            [$userId, (int) $s['block_spam'], (int) $s['welcome_enabled'], $s['welcome_text'], (int) $s['away_enabled'], $s['away_text']]
        );
        if (isset($s['map_audience'])) {
            self::execute(
                'UPDATE user_chat_settings SET map_audience = ?, map_consent_at = IF(? = 1, COALESCE(map_consent_at, NOW()), NULL) WHERE user_id = ?',
                [$s['map_audience'], empty($s['map_consent']) ? 0 : 1, $userId]
            );
        }
    }

    /** @return array{lat:float, lng:float, accuracy:?int, place:?string, updated_at:string}|null */
    public static function location(int $userId): ?array
    {
        $row = self::fetchOne('SELECT lat, lng, accuracy, place, updated_at FROM user_locations WHERE user_id = ? LIMIT 1', [$userId]);
        if ($row === null) {
            return null;
        }
        return [
            'lat'        => (float) $row['lat'],
            'lng'        => (float) $row['lng'],
            'accuracy'   => $row['accuracy'] !== null ? (int) $row['accuracy'] : null,
            'place'      => $row['place'],
            'updated_at' => (string) $row['updated_at'],
        ];
    }

    public static function saveLocation(int $userId, float $lat, float $lng, ?int $accuracy, ?string $place): void
    {
        self::execute(
            'INSERT INTO user_locations (user_id, lat, lng, accuracy, place, updated_at) VALUES (?, ?, ?, ?, ?, NOW())
             ON DUPLICATE KEY UPDATE lat = VALUES(lat), lng = VALUES(lng), accuracy = VALUES(accuracy), place = VALUES(place), updated_at = NOW()',
            [$userId, $lat, $lng, $accuracy, $place]
        );
    }

    public static function setLocationPlace(int $userId, float $lat, float $lng, string $place): void
    {
        self::execute(
            'UPDATE user_locations SET place = ? WHERE user_id = ? AND ABS(lat - ?) < 0.00001 AND ABS(lng - ?) < 0.00001',
            [mb_substr($place, 0, 120), $userId, $lat, $lng]
        );
    }

    public static function deleteLocation(int $userId): void
    {
        self::execute('DELETE FROM user_locations WHERE user_id = ?', [$userId]);
    }

    /** La otra persona de un chat directo con su estado de spam y respuestas automáticas. */
    public static function peer(int $conversationId, int $senderId): ?array
    {
        return self::fetchOne(
            "SELECT cp.user_id, cp.spam_state, cp.welcome_sent, cp.away_sent_at
             FROM conversations c
             JOIN conversation_participants cp ON cp.conversation_id = c.id AND cp.user_id <> ? AND cp.left_at IS NULL
             WHERE c.id = ? AND c.type = 'direct' LIMIT 1",
            [$senderId, $conversationId]
        );
    }

    public static function setSpam(int $conversationId, int $userId, int $state): void
    {
        self::execute(
            'UPDATE conversation_participants SET spam_state = ?, pinned_at = IF(? = 1, NULL, pinned_at)
             WHERE conversation_id = ? AND user_id = ?',
            [$state, $state, $conversationId, $userId]
        );
    }

    /** Quien escribe en un chat directo lo da por legítimo (y lo saca de Spam). */
    public static function trustedBySender(int $conversationId, int $senderId): void
    {
        self::execute(
            'UPDATE conversation_participants SET spam_state = 2 WHERE conversation_id = ? AND user_id = ? AND spam_state <> 2',
            [$conversationId, $senderId]
        );
    }

    /** Mensajes reales de $senderId en el chat y antigüedad en horas del primero. @return array{0:int, 1:int} */
    public static function history(int $conversationId, int $senderId): array
    {
        $row = self::fetchOne(
            "SELECT COUNT(*) AS n, COALESCE(TIMESTAMPDIFF(HOUR, MIN(created_at), NOW()), 0) AS hours
             FROM messages WHERE conversation_id = ? AND sender_id = ? AND kind = 'message'
               AND (context IS NULL OR context <> 'auto_reply')",
            [$conversationId, $senderId]
        );
        return [(int) ($row['n'] ?? 0), (int) ($row['hours'] ?? 0)];
    }

    /** Reserva la bienvenida de este chat; false si ya se envió. */
    public static function claimWelcome(int $conversationId, int $userId): bool
    {
        return self::execute(
            'UPDATE conversation_participants SET welcome_sent = 1 WHERE conversation_id = ? AND user_id = ? AND welcome_sent = 0',
            [$conversationId, $userId]
        ) === 1;
    }

    /** Reserva el mensaje de ausencia de este chat si pasaron AWAY_HOURS desde el anterior. */
    public static function claimAway(int $conversationId, int $userId): bool
    {
        return self::execute(
            'UPDATE conversation_participants SET away_sent_at = NOW() WHERE conversation_id = ? AND user_id = ?
               AND (away_sent_at IS NULL OR away_sent_at <= NOW() - INTERVAL ' . self::AWAY_HOURS . ' HOUR)',
            [$conversationId, $userId]
        ) === 1;
    }

    /** Respuesta automática en claro. No marca el chat como leído para quien la tiene configurada. */
    public static function autoReply(int $conversationId, int $ownerId, string $text): int
    {
        $id = Message::create($conversationId, $ownerId, $text, null, null, null, null, [
            'context'         => 'auto_reply',
            'expires_seconds' => Conversation::disappearSeconds($conversationId),
        ]);
        self::execute('UPDATE conversations SET last_message_id = ?, last_message_at = NOW() WHERE id = ?', [$id, $conversationId]);
        return $id;
    }

    /**
     * Puntuación de spam del remitente según su comportamiento (los chats cifrados no se leen).
     * $plain es el texto solo cuando el mensaje no va cifrado.
     */
    public static function spamScore(int $senderId, bool $forwarded, ?string $plain): int
    {
        $sender = self::fetchOne(
            'SELECT role, is_verified, TIMESTAMPDIFF(HOUR, created_at, NOW()) AS age FROM users WHERE id = ? LIMIT 1',
            [$senderId]
        );
        if ($sender === null || $sender['role'] !== 'user' || !empty($sender['is_verified'])) {
            return 0;
        }
        $score = 0;
        $age = (int) $sender['age'];
        $score += $age < 24 ? 2 : ($age < 72 ? 1 : 0);

        $recent = self::fetchOne(
            "SELECT COUNT(DISTINCT op.user_id) AS strangers, COALESCE(SUM(m.forwarded), 0) AS forwards
             FROM messages m
             JOIN conversations c ON c.id = m.conversation_id AND c.type = 'direct'
             JOIN conversation_participants op ON op.conversation_id = c.id AND op.user_id <> m.sender_id
             WHERE m.sender_id = ? AND m.created_at >= NOW() - INTERVAL 1 HOUR AND m.kind = 'message'
               AND (m.context IS NULL OR m.context <> 'auto_reply')
               AND NOT EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = op.user_id AND f.following_id = m.sender_id)",
            [$senderId]
        );
        $strangers = (int) ($recent['strangers'] ?? 0);
        $score += $strangers >= 8 ? 3 : ($strangers >= 4 ? 2 : 0);
        if ((int) ($recent['forwards'] ?? 0) >= 4) {
            $score += 2;
        } elseif ($forwarded) {
            $score += 1;
        }

        $reports = self::fetchOne(
            "SELECT COUNT(*) AS total, COALESCE(SUM(r.reason = 'spam'), 0) AS spam FROM reports r
             LEFT JOIN messages rm ON r.target_type = 'message' AND rm.id = r.target_id
             WHERE r.status <> 'dismissed' AND r.created_at >= NOW() - INTERVAL 60 DAY
               AND ((r.target_type = 'user' AND r.target_id = ?) OR (r.target_type = 'message' AND rm.sender_id = ?))",
            [$senderId, $senderId]
        );
        $total = (int) ($reports['total'] ?? 0);
        $score += $total >= 3 ? 3 : ((int) ($reports['spam'] ?? 0) >= 1 ? 2 : ($total >= 1 ? 1 : 0));

        if ($plain !== null && $plain !== '') {
            $score += self::linkScore($plain);
        }
        return $score;
    }

    private static function linkScore(string $text): int
    {
        if (!preg_match_all('~(?:https?://|www\.)[^\s<>"\']+~iu', $text, $m)) {
            return 0;
        }
        $links = array_unique($m[0]);
        $external = 0;
        foreach ($links as $link) {
            $url = preg_match('~^https?://~i', $link) ? $link : 'http://' . $link;
            $host = strtolower((string) parse_url($url, PHP_URL_HOST));
            if ($host === '' || $host === 'treviix.app' || str_ends_with($host, '.treviix.app')) {
                continue;
            }
            $external++;
            if (filter_var(trim($host, '[]'), FILTER_VALIDATE_IP) !== false
                || parse_url($url, PHP_URL_USER) !== null
                || str_contains($host, 'xn--')
                || in_array($host, ['bit.ly', 'tinyurl.com', 'cutt.ly', 'is.gd', 'rb.gy', 'shorturl.at', 't.ly', 'ow.ly', 'rebrand.ly', 'tiny.cc'], true)
                || preg_match('~\.(zip|mov|top|xyz|click|link|icu|buzz|tk|ml|ga|cf|gq|rest|cfd|sbs)$~', $host)
                || preg_match('~(login|verify|verific|password|wallet|casino|airdrop|prize|premio|free-?money)~i', $url)) {
                return 3;
            }
        }
        return $external >= 3 ? 3 : ($external > 0 ? 1 : 0);
    }
}
