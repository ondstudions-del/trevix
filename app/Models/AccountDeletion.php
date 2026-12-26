<?php
declare(strict_types=1);

namespace Trevix\Models;

/**
 * Cuentas en fase de eliminación: quedan ocultas y sin sesiones durante el periodo de espera, y luego se borran
 * por completo salvo que tengan una retención legal. Incluye los códigos de verificador y la constancia del borrado.
 */
final class AccountDeletion extends Model
{
    public const SOURCES = ['self' => 'La persona', 'staff' => 'El equipo', 'system' => 'El sistema'];

    private const COLUMNS = 'u.id, u.username, u.display_name, u.email, u.avatar_path, u.role, u.status, u.is_verified,
        u.deletion_requested_at, u.deletion_purge_at, u.deletion_source, u.deletion_by, u.deletion_reason,
        u.legal_hold_at, u.legal_hold_reason, u.created_at, u.last_seen_at, db.username AS deleted_by_username';

    public static function schedule(int $userId, string $source, ?int $actorId, ?string $reason, int $days): bool
    {
        return self::execute(
            "UPDATE users SET deletion_prev_status = status, status = 'pending_deletion', deletion_requested_at = NOW(),
                    deletion_purge_at = DATE_ADD(NOW(), INTERVAL ? DAY), deletion_source = ?, deletion_by = ?, deletion_reason = ?
             WHERE id = ? AND status IN ('active', 'deactivated', 'suspended')",
            [$days, $source, $actorId, $reason !== null ? mb_substr($reason, 0, 255) : null, $userId]
        ) > 0;
    }

    /** Cancela la eliminación: la cuenta vuelve a su estado anterior (si estaba suspendida, sigue suspendida). */
    public static function cancel(int $userId): bool
    {
        return self::execute(
            "UPDATE users SET status = IF(deletion_prev_status = 'suspended', 'suspended', 'active'),
                    deletion_requested_at = NULL, deletion_purge_at = NULL, deletion_source = NULL, deletion_by = NULL,
                    deletion_reason = NULL, deletion_prev_status = NULL
             WHERE id = ? AND status = 'pending_deletion'",
            [$userId]
        ) > 0;
    }

    public static function setHold(int $userId, ?string $reason): bool
    {
        return self::execute(
            $reason !== null
                ? 'UPDATE users SET legal_hold_at = NOW(), legal_hold_reason = ? WHERE id = ?'
                : 'UPDATE users SET legal_hold_at = NULL, legal_hold_reason = ? WHERE id = ?',
            [$reason !== null ? mb_substr($reason, 0, 255) : null, $userId]
        ) > 0;
    }

    public static function find(int $userId): ?array
    {
        return self::fetchOne(
            'SELECT ' . self::COLUMNS . ' FROM users u LEFT JOIN users db ON db.id = u.deletion_by WHERE u.id = ? LIMIT 1',
            [$userId]
        );
    }

    /**
     * Cuentas en fase de eliminación, la que se borra antes primero. $filter: all | hold (con retención legal).
     * @return array{users: list<array>, hasMore: bool}
     */
    public static function pendingList(string $filter, int $page, int $limit): array
    {
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $where = "u.status = 'pending_deletion'" . ($filter === 'hold' ? ' AND u.legal_hold_at IS NOT NULL' : '');
        $rows = self::fetchAll(
            'SELECT ' . self::COLUMNS . ',
                    (SELECT COUNT(*) FROM appeals ap WHERE ap.user_id = u.id AND ap.type = \'deletion\' AND ap.status = \'pending\') AS pending_appeals
             FROM users u LEFT JOIN users db ON db.id = u.deletion_by
             WHERE ' . $where . '
             ORDER BY u.deletion_purge_at ASC, u.id ASC
             LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit)
        );
        return ['users' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function pendingCount(): int
    {
        return (int) self::fetchValue("SELECT COUNT(*) FROM users WHERE status = 'pending_deletion'");
    }

    /** @return list<int> cuentas cuyo plazo venció y no tienen retención legal */
    public static function dueIds(int $limit): array
    {
        return array_map('intval', array_column(self::fetchAll(
            "SELECT id FROM users WHERE status = 'pending_deletion' AND deletion_purge_at <= NOW() AND legal_hold_at IS NULL
             ORDER BY deletion_purge_at ASC LIMIT " . max(1, min(20, $limit))
        ), 'id'));
    }

    // -------------------------------------------------------------------------
    // Códigos de verificador
    // -------------------------------------------------------------------------

    public static function createCode(int $userId, int $createdBy, string $codeHash, ?string $purpose, int $hours): void
    {
        self::execute(
            'INSERT INTO deletion_access_codes (user_id, created_by, code_hash, purpose, expires_at)
             VALUES (?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? HOUR))',
            [$userId, $createdBy, $codeHash, $purpose !== null ? mb_substr($purpose, 0, 255) : null, $hours]
        );
    }

    /** Canjea un código vigente y sin usar. Devuelve la cuenta a la que da acceso, o null. */
    public static function redeemCode(string $codeHash, int $verifierId): ?int
    {
        $row = self::fetchOne(
            'SELECT id, user_id FROM deletion_access_codes WHERE code_hash = ? AND used_at IS NULL AND expires_at > NOW() LIMIT 1',
            [$codeHash]
        );
        if ($row === null) {
            return null;
        }
        $ok = self::execute(
            'UPDATE deletion_access_codes SET used_by = ?, used_at = NOW() WHERE id = ? AND used_at IS NULL',
            [$verifierId, (int) $row['id']]
        ) > 0;
        return $ok ? (int) $row['user_id'] : null;
    }

    /** El verificador canjeó un código de esta cuenta hace menos de $hours horas. */
    public static function hasAccess(int $verifierId, int $userId, int $hours): bool
    {
        return self::fetchValue(
            'SELECT 1 FROM deletion_access_codes WHERE used_by = ? AND user_id = ? AND used_at > DATE_SUB(NOW(), INTERVAL ? HOUR) LIMIT 1',
            [$verifierId, $userId, $hours]
        ) !== false;
    }

    /** Accesos de verificadores a la cuenta (quién generó el código, quién entró y cuándo). */
    public static function accessLog(int $userId): array
    {
        return self::fetchAll(
            'SELECT c.id, c.purpose, c.created_at, c.expires_at, c.used_at,
                    cb.username AS created_by_username, ub.username AS used_by_username
             FROM deletion_access_codes c
             LEFT JOIN users cb ON cb.id = c.created_by
             LEFT JOIN users ub ON ub.id = c.used_by
             WHERE c.user_id = ? ORDER BY c.id DESC LIMIT 50',
            [$userId]
        );
    }

    public static function reviewCount(int $userId): int
    {
        return (int) self::fetchValue('SELECT COUNT(*) FROM deletion_access_codes WHERE user_id = ? AND used_at IS NOT NULL', [$userId]);
    }

    public static function logPurge(array $user, int $reviews): void
    {
        self::execute(
            'INSERT INTO account_deletion_log (user_id, username, email_hash, source, deleted_by, reason, requested_at, reviews)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            [
                (int) $user['id'],
                (string) $user['username'],
                !empty($user['email']) ? hash('sha256', mb_strtolower((string) $user['email'])) : null,
                $user['deletion_source'] ?? null,
                $user['deletion_by'] ?? null,
                $user['deletion_reason'] ?? null,
                $user['deletion_requested_at'] ?? null,
                $reviews,
            ]
        );
    }

    // -------------------------------------------------------------------------
    // Revisión del verificador (solo lectura)
    // -------------------------------------------------------------------------

    public static function reviewCounts(int $userId): array
    {
        return self::fetchOne(
            "SELECT
                (SELECT COUNT(*) FROM posts WHERE user_id = ?) AS posts,
                (SELECT COUNT(*) FROM comments WHERE user_id = ?) AS comments,
                (SELECT COUNT(*) FROM messages WHERE sender_id = ? AND kind = 'message') AS messages,
                (SELECT COUNT(*) FROM messages WHERE sender_id = ? AND kind = 'message' AND e2ee_epoch IS NOT NULL) AS encrypted_messages,
                (SELECT COUNT(*) FROM conversation_participants cp JOIN conversations c ON c.id = cp.conversation_id
                  WHERE cp.user_id = ? AND c.type = 'group' AND cp.left_at IS NULL) AS groups_count,
                (SELECT COUNT(*) FROM communities WHERE owner_id = ? AND status <> 'deleted') AS communities_owned",
            [$userId, $userId, $userId, $userId, $userId, $userId]
        ) ?? [];
    }

    public static function reviewPosts(int $userId, int $limit = 40): array
    {
        return self::fetchAll(
            'SELECT p.id, p.body, p.status, p.created_at,
                    (SELECT COUNT(*) FROM post_media pm WHERE pm.post_id = p.id) AS media_count
             FROM posts p WHERE p.user_id = ? ORDER BY p.id DESC LIMIT ' . max(1, min(100, $limit)),
            [$userId]
        );
    }

    public static function reviewGroups(int $userId): array
    {
        return self::fetchAll(
            "SELECT c.id, c.title, c.visibility, c.e2ee, c.created_at, cp.role, cp.joined_at, cp.left_at,
                    (c.created_by <=> ?) AS is_creator,
                    (SELECT COUNT(*) FROM conversation_participants x WHERE x.conversation_id = c.id AND x.left_at IS NULL) AS members
             FROM conversation_participants cp JOIN conversations c ON c.id = cp.conversation_id
             WHERE cp.user_id = ? AND c.type = 'group'
             ORDER BY cp.joined_at DESC LIMIT 100",
            [$userId, $userId]
        );
    }

    public static function reviewCommunities(int $userId): array
    {
        return self::fetchAll(
            "SELECT c.id, c.name, c.slug, c.status, cm.role, c.members_count, c.created_at
             FROM community_members cm JOIN communities c ON c.id = cm.community_id
             WHERE cm.user_id = ? AND c.status <> 'deleted' ORDER BY c.id DESC LIMIT 100",
            [$userId]
        );
    }

    /** Mensajes enviados: los cifrados de extremo a extremo solo muestran que existen (el servidor no puede leerlos). */
    public static function reviewMessages(int $userId, int $limit = 150): array
    {
        return self::fetchAll(
            "SELECT m.id, m.conversation_id, c.type AS conversation_type, c.title AS conversation_title,
                    IF(m.e2ee_epoch IS NULL, m.body, NULL) AS body, (m.e2ee_epoch IS NOT NULL) AS encrypted,
                    m.media_mime, m.deleted_at, m.created_at,
                    (SELECT u2.username FROM conversation_participants p2 JOIN users u2 ON u2.id = p2.user_id
                      WHERE p2.conversation_id = c.id AND p2.user_id <> m.sender_id LIMIT 1) AS other_username
             FROM messages m JOIN conversations c ON c.id = m.conversation_id
             WHERE m.sender_id = ? AND m.kind = 'message'
             ORDER BY m.id DESC LIMIT " . max(1, min(300, $limit)),
            [$userId]
        );
    }
}
