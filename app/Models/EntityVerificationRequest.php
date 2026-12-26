<?php
declare(strict_types=1);

namespace Trevix\Models;

/** Solicitudes de verificado para comunidades y grupos (las pide el administrador principal). */
final class EntityVerificationRequest extends Model
{
    public const TYPES = ['community', 'group'];

    public const STATUSES = [
        'pending'   => 'En revisión',
        'approved'  => 'Aprobada',
        'rejected'  => 'Rechazada',
        'cancelled' => 'Cancelada',
    ];

    private const COLUMNS = 'r.id, r.subject_type, r.subject_id, r.requester_id, r.note, r.status,
        r.reviewed_by, r.reviewed_at, r.decision_note, r.created_at';

    public static function latest(string $type, int $subjectId): ?array
    {
        if (!in_array($type, self::TYPES, true) || $subjectId < 1) {
            return null;
        }
        return self::fetchOne(
            'SELECT ' . self::COLUMNS . ' FROM entity_verification_requests r
             WHERE r.subject_type = ? AND r.subject_id = ?
             ORDER BY r.id DESC LIMIT 1',
            [$type, $subjectId]
        );
    }

    public static function find(int $id): ?array
    {
        return self::fetchOne('SELECT ' . self::COLUMNS . ' FROM entity_verification_requests r WHERE r.id = ?', [$id]);
    }

    public static function create(string $type, int $subjectId, int $requesterId, ?string $note): int
    {
        self::execute(
            'INSERT INTO entity_verification_requests (subject_type, subject_id, requester_id, note, status)
             VALUES (?, ?, ?, ?, \'pending\')',
            [$type, $subjectId, $requesterId, $note]
        );
        return (int) self::db()->lastInsertId();
    }

    public static function cancelPending(string $type, int $subjectId): bool
    {
        return self::execute(
            "UPDATE entity_verification_requests SET status = 'cancelled'
             WHERE subject_type = ? AND subject_id = ? AND status = 'pending'",
            [$type, $subjectId]
        ) > 0;
    }

    public static function decide(int $id, string $status, int $reviewerId, ?string $note): bool
    {
        if (!in_array($status, ['approved', 'rejected'], true)) {
            return false;
        }
        return self::execute(
            "UPDATE entity_verification_requests
             SET status = ?, reviewed_by = ?, reviewed_at = NOW(), decision_note = ?
             WHERE id = ? AND status = 'pending'",
            [$status, $reviewerId, $note, $id]
        ) > 0;
    }

    /** @return array{requests: list<array>, hasMore: bool} */
    public static function pending(int $page, int $limit): array
    {
        $limit = max(1, min(50, $limit));
        $page = max(1, $page);
        $rows = self::fetchAll(
            'SELECT ' . self::COLUMNS . ', u.username AS requester_username, u.display_name AS requester_name,
                    u.avatar_path AS requester_avatar
             FROM entity_verification_requests r
             JOIN users u ON u.id = r.requester_id
             WHERE r.status = \'pending\'
             ORDER BY r.id ASC
             LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit)
        );
        return [
            'requests' => array_slice($rows, 0, $limit),
            'hasMore'  => count($rows) > $limit,
        ];
    }

    /** @return array{requests: list<array>, hasMore: bool} */
    public static function adminList(string $status, int $page, int $limit): array
    {
        if (!isset(self::STATUSES[$status])) {
            $status = 'pending';
        }
        $limit = max(1, min(50, $limit));
        $page = max(1, $page);
        $order = $status === 'pending' ? 'r.id ASC' : 'r.id DESC';
        $rows = self::fetchAll(
            'SELECT ' . self::COLUMNS . ',
                    u.username AS requester_username, u.display_name AS requester_name, u.avatar_path AS requester_avatar,
                    rev.username AS reviewer_username,
                    c.name AS community_name, c.slug AS community_slug, c.members_count AS community_members, c.is_verified AS community_verified,
                    c.avatar_path AS community_avatar, c.description AS community_description,
                    g.title AS group_title, g.is_verified AS group_verified, g.avatar_path AS group_avatar,
                    g.description AS group_description, g.visibility AS group_visibility, g.invite_code AS group_invite_code,
                    (SELECT COUNT(*) FROM conversation_participants cp WHERE cp.conversation_id = g.id AND cp.left_at IS NULL) AS group_members
             FROM entity_verification_requests r
             JOIN users u ON u.id = r.requester_id
             LEFT JOIN users rev ON rev.id = r.reviewed_by
             LEFT JOIN communities c ON r.subject_type = \'community\' AND c.id = r.subject_id
             LEFT JOIN conversations g ON r.subject_type = \'group\' AND g.id = r.subject_id AND g.type = \'group\'
             WHERE r.status = ?
             ORDER BY ' . $order . '
             LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit),
            [$status]
        );
        return [
            'requests' => array_slice($rows, 0, $limit),
            'hasMore'  => count($rows) > $limit,
        ];
    }

    /** @return array<string, int> */
    public static function counts(): array
    {
        $out = array_fill_keys(array_keys(self::STATUSES), 0);
        try {
            foreach (self::fetchAll('SELECT status, COUNT(*) AS n FROM entity_verification_requests GROUP BY status') as $row) {
                $st = (string) $row['status'];
                if (isset($out[$st])) {
                    $out[$st] = (int) $row['n'];
                }
            }
        } catch (\Throwable) {
        }
        return $out;
    }
}
