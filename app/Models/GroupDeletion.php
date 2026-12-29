<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Solicitudes de eliminación de grupos que esperan la revisión del equipo. */
final class GroupDeletion extends Model
{
    private const SELECT = 'SELECT gd.*, c.description, c.avatar_path, c.cover_path, c.e2ee, c.created_at AS group_created_at,
            r.username AS requester_username, r.display_name AS requester_name, r.avatar_path AS requester_avatar,
            v.username AS reviewer_username
         FROM group_deletions gd
         LEFT JOIN conversations c ON c.id = gd.conversation_id
         LEFT JOIN users r ON r.id = gd.requested_by
         LEFT JOIN users v ON v.id = gd.reviewed_by';

    /** Bloquea la fila del grupo mientras se cierra. Debe llamarse dentro de una transacción. */
    public static function lockGroup(int $groupId): void
    {
        self::fetchValue('SELECT id FROM conversations WHERE id = ? FOR UPDATE', [$groupId]);
    }

    /** Creador, administradores y moderadores activos. @return list<array{id:int, role:string}> */
    public static function staffOf(int $groupId): array
    {
        return array_map(
            static fn (array $r) => ['id' => (int) $r['user_id'], 'role' => (string) $r['role']],
            self::fetchAll(
                "SELECT user_id, role FROM conversation_participants
                 WHERE conversation_id = ? AND left_at IS NULL AND role IN ('owner', 'admin', 'moderator')
                 ORDER BY FIELD(role, 'owner', 'admin', 'moderator'), joined_at ASC",
                [$groupId]
            )
        );
    }

    /** Guarda la solicitud y cierra el grupo: nadie puede entrar ni escribir mientras se revisa. */
    public static function create(array $group, int $requesterId, int $members, array $staff): int
    {
        $groupId = (int) $group['id'];
        self::execute(
            'INSERT INTO group_deletions (conversation_id, group_id, title, requested_by, members_count, staff) VALUES (?, ?, ?, ?, ?, ?)',
            [$groupId, $groupId, $group['title'] ?? null, $requesterId, $members, json_encode($staff)]
        );
        $id = (int) self::db()->lastInsertId();
        self::execute('UPDATE conversation_participants SET left_at = NOW(), typing_at = NULL WHERE conversation_id = ? AND left_at IS NULL', [$groupId]);
        self::execute("UPDATE conversations SET visibility = 'private', invite_code = NULL WHERE id = ?", [$groupId]);
        self::execute('DELETE FROM conversation_requests WHERE conversation_id = ?', [$groupId]);
        $types = array_values(array_diff(NotificationCatalog::GROUPS, ['group_removed']));
        self::execute(
            'DELETE FROM notifications WHERE user_id IN (SELECT user_id FROM conversation_participants WHERE conversation_id = ?)
               AND ref_id = ? AND type IN (' . implode(',', array_fill(0, count($types), '?')) . ')',
            array_merge([$groupId, $groupId], $types)
        );
        return $id;
    }

    public static function find(int $id): ?array
    {
        return self::fetchOne(self::SELECT . ' WHERE gd.id = ? LIMIT 1', [$id]);
    }

    public static function list(string $status, int $page, int $limit): array
    {
        $limit = max(1, min(100, $limit));
        $offset = (max(1, $page) - 1) * $limit;
        $order = $status === 'pending' ? 'gd.created_at ASC, gd.id ASC' : 'gd.reviewed_at DESC, gd.id DESC';
        $rows = self::fetchAll(self::SELECT . " WHERE gd.status = ? ORDER BY $order LIMIT " . ($limit + 1) . " OFFSET $offset", [$status]);
        return ['items' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function pendingCount(): int
    {
        return (int) self::fetchValue("SELECT COUNT(*) FROM group_deletions WHERE status = 'pending'");
    }

    /** @return array{messages:int, media:int, encrypted:int} */
    public static function counts(int $groupId): array
    {
        $row = self::fetchOne(
            "SELECT COUNT(*) AS messages, COALESCE(SUM(media_path IS NOT NULL), 0) AS media, COALESCE(SUM(e2ee_epoch IS NOT NULL), 0) AS encrypted
             FROM messages WHERE conversation_id = ? AND kind = 'message' AND deleted_at IS NULL",
            [$groupId]
        ) ?? [];
        return [
            'messages'  => (int) ($row['messages'] ?? 0),
            'media'     => (int) ($row['media'] ?? 0),
            'encrypted' => (int) ($row['encrypted'] ?? 0),
        ];
    }

    /** Mensajes del grupo, del más reciente al más antiguo. */
    public static function messages(int $groupId, int $before, int $limit, bool $mediaOnly): array
    {
        $limit = max(1, min(100, $limit));
        $params = [$groupId];
        $where = "m.conversation_id = ? AND m.kind = 'message' AND m.deleted_at IS NULL";
        if ($before > 0) {
            $where .= ' AND m.id < ?';
            $params[] = $before;
        }
        if ($mediaOnly) {
            $where .= ' AND (m.media_path IS NOT NULL OR m.gif_url IS NOT NULL)';
        }
        $rows = self::fetchAll(
            "SELECT m.*, u.username AS sender_username, u.display_name AS sender_name, u.avatar_path AS sender_avatar, u.is_verified AS sender_verified
             FROM messages m LEFT JOIN users u ON u.id = m.sender_id
             WHERE $where ORDER BY m.id DESC LIMIT " . ($limit + 1),
            $params
        );
        return ['messages' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function message(int $groupId, int $messageId): ?array
    {
        return self::fetchOne('SELECT * FROM messages WHERE id = ? AND conversation_id = ? AND deleted_at IS NULL LIMIT 1', [$messageId, $groupId]);
    }

    /** Marca la solicitud como resuelta. false si otra persona ya la resolvió. */
    public static function resolve(int $id, int $reviewerId, string $decision, ?string $category, ?string $reason, array $parts, ?int $hours): bool
    {
        return self::execute(
            "UPDATE group_deletions SET status = 'resolved', decision = ?, category = ?, reason = ?, parts = ?, duration_hours = ?,
                    reviewed_by = ?, reviewed_at = NOW()
             WHERE id = ? AND status = 'pending'",
            [$decision, $category, $reason, $parts !== [] ? json_encode($parts) : null, $hours, $reviewerId, $id]
        ) === 1;
    }

    public static function setSanctioned(int $id, array $sanctioned): void
    {
        self::execute('UPDATE group_deletions SET sanctioned = ? WHERE id = ?', [json_encode($sanctioned, JSON_UNESCAPED_UNICODE), $id]);
    }
}
