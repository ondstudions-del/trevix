<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Core\Database;
use Trevix\Services\PushNotifier;

/**
 * Grafo social: seguir, solicitudes para cuentas privadas, listas de conexiones y sugerencias.
 * Los contadores followers_count / following_count solo cambian cuando la fila de follows realmente
 * se insertó o se borró, así no se desincronizan con dobles clics ni peticiones repetidas.
 */
final class Follow extends Model
{
    /** Columnas de usuario para listas (alias u). */
    public const USER_COLUMNS = 'u.id, u.username, u.display_name, u.avatar_path, u.bio, u.is_private, u.is_verified,
        u.followers_count, u.created_at';

    /** Cuenta activa y sin bloqueo con el usuario que mira (alias u). Usa 2 parámetros: el id del que mira. */
    public const VISIBLE_USER = "u.status = 'active' AND NOT EXISTS (SELECT 1 FROM blocks bk
        WHERE (bk.blocker_id = ? AND bk.blocked_id = u.id) OR (bk.blocker_id = u.id AND bk.blocked_id = ?))";

    // -------------------------------------------------------------------------
    // Relaciones
    // -------------------------------------------------------------------------

    /** Ids de seguidores activos (para avisos de live). */
    public static function followerIds(int $userId, int $limit = 100): array
    {
        $limit = max(1, min(500, $limit));
        $rows = self::fetchAll(
            'SELECT f.follower_id FROM follows f
             JOIN users u ON u.id = f.follower_id AND u.status = \'active\'
             WHERE f.following_id = ?
             ORDER BY f.created_at DESC
             LIMIT ' . $limit,
            [$userId]
        );
        return array_map(static fn (array $r): int => (int) $r['follower_id'], $rows);
    }

    /**
     * Relación del usuario que mira con cada persona de la lista.
     *
     * @return array<int, array{following: bool, requested: bool, follows_you: bool}>
     */
    public static function relationsFor(int $viewerId, array $userIds): array
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $userIds))));
        $out = [];
        foreach ($ids as $id) {
            $out[$id] = ['following' => false, 'requested' => false, 'follows_you' => false];
        }
        if ($ids === []) {
            return $out;
        }
        $marks = implode(',', array_fill(0, count($ids), '?'));
        $queries = [
            'following'   => "SELECT following_id FROM follows WHERE follower_id = ? AND following_id IN ($marks)",
            'follows_you' => "SELECT follower_id FROM follows WHERE following_id = ? AND follower_id IN ($marks)",
            'requested'   => "SELECT target_id FROM follow_requests WHERE requester_id = ? AND status = 'pending' AND target_id IN ($marks)",
        ];
        foreach ($queries as $key => $sql) {
            $stmt = self::db()->prepare($sql);
            $stmt->execute(array_merge([$viewerId], $ids));
            foreach ($stmt->fetchAll(\PDO::FETCH_COLUMN) as $id) {
                $out[(int) $id][$key] = true;
            }
        }
        return $out;
    }

    public static function relation(int $viewerId, int $userId): array
    {
        return self::relationsFor($viewerId, [$userId])[$userId];
    }

    /** Añade a cada usuario la clave "relation" para dibujar sus botones. */
    public static function withRelations(int $viewerId, array $users): array
    {
        $relations = self::relationsFor($viewerId, array_column($users, 'id'));
        foreach ($users as &$user) {
            $user['relation'] = $relations[(int) $user['id']] ?? ['following' => false, 'requested' => false, 'follows_you' => false];
        }
        return $users;
    }

    // -------------------------------------------------------------------------
    // Escritura
    // -------------------------------------------------------------------------

    /**
     * Seguir: en cuentas públicas crea la relación; en privadas deja una solicitud pendiente.
     *
     * @param array{id:int|string, is_private:int|string|bool} $target
     * @return string 'following' | 'requested'
     */
    public static function follow(int $followerId, array $target): string
    {
        $targetId = (int) $target['id'];
        return Database::transaction(static function () use ($followerId, $targetId, $target): string {
            if (User::follows($followerId, $targetId)) {
                return 'following';
            }
            if (!empty($target['is_private'])) {
                // Las asignaciones se evalúan en orden: created_at se calcula antes de cambiar status.
                self::execute(
                    "INSERT INTO follow_requests (requester_id, target_id) VALUES (?, ?)
                     ON DUPLICATE KEY UPDATE created_at = IF(status = 'pending', created_at, NOW()),
                         status = 'pending', responded_at = NULL",
                    [$followerId, $targetId]
                );
                PushNotifier::user($targetId);
                return 'requested';
            }
            if (self::link($followerId, $targetId)) {
                Notification::notify($targetId, $followerId, 'follow');
            }
            self::execute('DELETE FROM follow_requests WHERE requester_id = ? AND target_id = ?', [$followerId, $targetId]);
            return 'following';
        });
    }

    /** Dejar de seguir o cancelar una solicitud pendiente. */
    public static function unfollow(int $followerId, int $targetId): void
    {
        Database::transaction(static function () use ($followerId, $targetId): void {
            self::unlink($followerId, $targetId);
            self::execute('DELETE FROM follow_requests WHERE requester_id = ? AND target_id = ?', [$followerId, $targetId]);
            Notification::remove($targetId, $followerId, 'follow');
        });
    }

    /** El dueño de la cuenta aprueba una solicitud. Devuelve false si ya no estaba pendiente. */
    public static function accept(int $targetId, int $requesterId): bool
    {
        return Database::transaction(static function () use ($targetId, $requesterId): bool {
            $deleted = self::execute(
                "DELETE FROM follow_requests WHERE requester_id = ? AND target_id = ? AND status = 'pending'",
                [$requesterId, $targetId]
            );
            if ($deleted !== 1) {
                return false;
            }
            if (self::link($requesterId, $targetId)) {
                Notification::notify($requesterId, $targetId, 'follow_accepted');
            }
            return true;
        });
    }

    public static function reject(int $targetId, int $requesterId): bool
    {
        return self::execute(
            "DELETE FROM follow_requests WHERE requester_id = ? AND target_id = ? AND status = 'pending'",
            [$requesterId, $targetId]
        ) === 1;
    }

    /** Al pasar la cuenta a pública se aprueban todas las solicitudes pendientes. Devuelve cuántas. */
    public static function acceptAll(int $targetId): int
    {
        return Database::transaction(static function () use ($targetId): int {
            $requesters = self::db()->prepare(
                "SELECT requester_id FROM follow_requests WHERE target_id = ? AND status = 'pending' FOR UPDATE"
            );
            $requesters->execute([$targetId]);
            $accepted = 0;
            foreach ($requesters->fetchAll(\PDO::FETCH_COLUMN) as $requesterId) {
                if (self::link((int) $requesterId, $targetId)) {
                    Notification::notify((int) $requesterId, $targetId, 'follow_accepted');
                    $accepted++;
                }
            }
            self::execute("DELETE FROM follow_requests WHERE target_id = ? AND status = 'pending'", [$targetId]);
            return $accepted;
        });
    }

    /** El dueño de la cuenta quita a alguien de sus seguidores. */
    public static function removeFollower(int $ownerId, int $followerId): bool
    {
        return Database::transaction(static function () use ($ownerId, $followerId): bool {
            Notification::remove($ownerId, $followerId, 'follow');
            return self::unlink($followerId, $ownerId);
        });
    }

    /** Rompe toda relación entre dos cuentas (al bloquear). Debe llamarse dentro de una transacción. */
    public static function severBetween(int $a, int $b): void
    {
        self::unlink($a, $b);
        self::unlink($b, $a);
        self::execute(
            'DELETE FROM follow_requests WHERE (requester_id = ? AND target_id = ?) OR (requester_id = ? AND target_id = ?)',
            [$a, $b, $b, $a]
        );
    }

    /**
     * Antes de borrar una cuenta: descuenta de los contadores ajenos las relaciones que se eliminarán en cascada.
     * Cada pareja es única, así que cada fila resta exactamente 1.
     */
    public static function releaseCountersForUser(int $userId): void
    {
        self::execute(
            'UPDATE users u JOIN follows f ON f.following_id = u.id AND f.follower_id = ?
             SET u.followers_count = GREATEST(CAST(u.followers_count AS SIGNED) - 1, 0)',
            [$userId]
        );
        self::execute(
            'UPDATE users u JOIN follows f ON f.follower_id = u.id AND f.following_id = ?
             SET u.following_count = GREATEST(CAST(u.following_count AS SIGNED) - 1, 0)',
            [$userId]
        );
    }

    // -------------------------------------------------------------------------
    // Administración: seguidores agregados y cuentas ancladas
    // -------------------------------------------------------------------------

    /**
     * Ids de cuentas activas con esos @usuario, sin bloqueo con $targetId.
     *
     * @param list<string> $usernames
     * @return list<int>
     */
    public static function activeIdsByUsername(array $usernames, int $targetId): array
    {
        if ($usernames === []) {
            return [];
        }
        $in = implode(',', array_fill(0, count($usernames), '?'));
        $rows = self::fetchAll(
            "SELECT u.id FROM users u
             WHERE u.username IN ($in) AND u.id <> ? AND " . self::VISIBLE_USER,
            [...$usernames, $targetId, $targetId, $targetId]
        );
        return array_map(static fn (array $r): int => (int) $r['id'], $rows);
    }

    /**
     * Cuentas activas al azar que todavía no siguen a $targetId.
     *
     * @param list<int> $exclude
     * @return list<int>
     */
    public static function randomNonFollowerIds(int $targetId, int $limit, array $exclude = []): array
    {
        $limit = max(1, min(1000, $limit));
        $exclude = array_values(array_filter(array_map('intval', $exclude)));
        $notIn = $exclude !== [] ? ' AND u.id NOT IN (' . implode(',', $exclude) . ')' : '';
        $rows = self::fetchAll(
            "SELECT u.id FROM users u
             WHERE u.id <> ? AND u.role = 'user' AND " . self::VISIBLE_USER . "
               AND NOT EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = u.id AND f.following_id = ?)$notIn
             ORDER BY RAND() LIMIT $limit",
            [$targetId, $targetId, $targetId, $targetId]
        );
        return array_map(static fn (array $r): int => (int) $r['id'], $rows);
    }

    /**
     * Las cuentas $followerIds pasan a seguir a $targetId (aunque sea privada, sin solicitud ni aviso).
     *
     * @param list<int> $followerIds
     */
    public static function addFollowers(int $targetId, array $followerIds): int
    {
        $added = 0;
        foreach ($followerIds as $followerId) {
            $followerId = (int) $followerId;
            if ($followerId < 1 || $followerId === $targetId) {
                continue;
            }
            if (self::link($followerId, $targetId)) {
                $added++;
                self::execute('DELETE FROM follow_requests WHERE requester_id = ? AND target_id = ?', [$followerId, $targetId]);
            }
        }
        return $added;
    }

    /** @return list<int> */
    public static function anchoredIds(): array
    {
        $rows = self::fetchAll(
            "SELECT a.user_id FROM anchored_accounts a JOIN users u ON u.id = a.user_id AND u.status = 'active'
             ORDER BY a.created_at"
        );
        return array_map(static fn (array $r): int => (int) $r['user_id'], $rows);
    }

    /** Cuentas ancladas con sus datos, para el panel. */
    public static function anchoredList(): array
    {
        return self::fetchAll(
            'SELECT ' . self::USER_COLUMNS . ', a.created_at AS anchored_at, ab.username AS anchored_by
             FROM anchored_accounts a
             JOIN users u ON u.id = a.user_id
             LEFT JOIN users ab ON ab.id = a.added_by
             ORDER BY a.created_at'
        );
    }

    public static function isAnchored(int $userId): bool
    {
        return (bool) self::fetchValue('SELECT 1 FROM anchored_accounts WHERE user_id = ? LIMIT 1', [$userId]);
    }

    public static function setAnchored(int $userId, int $by, bool $anchored): bool
    {
        if ($anchored) {
            return self::execute('INSERT IGNORE INTO anchored_accounts (user_id, added_by) VALUES (?, ?)', [$userId, $by]) > 0;
        }
        return self::execute('DELETE FROM anchored_accounts WHERE user_id = ?', [$userId]) > 0;
    }

    private static function link(int $followerId, int $followingId): bool
    {
        if (self::execute('INSERT IGNORE INTO follows (follower_id, following_id) VALUES (?, ?)', [$followerId, $followingId]) !== 1) {
            return false;
        }
        self::execute('UPDATE users SET following_count = following_count + 1 WHERE id = ?', [$followerId]);
        self::execute('UPDATE users SET followers_count = followers_count + 1 WHERE id = ?', [$followingId]);
        return true;
    }

    private static function unlink(int $followerId, int $followingId): bool
    {
        if (self::execute('DELETE FROM follows WHERE follower_id = ? AND following_id = ?', [$followerId, $followingId]) !== 1) {
            return false;
        }
        self::execute('UPDATE users SET following_count = following_count - (following_count > 0) WHERE id = ?', [$followerId]);
        self::execute('UPDATE users SET followers_count = followers_count - (followers_count > 0) WHERE id = ?', [$followingId]);
        return true;
    }

    // -------------------------------------------------------------------------
    // Listas
    // -------------------------------------------------------------------------

    /**
     * Seguidores ('followers') o seguidos ('following') de un perfil, del más reciente al más antiguo,
     * sin cuentas inactivas ni bloqueadas respecto de quien mira.
     *
     * @return array{users: list<array>, hasMore: bool}
     */
    public static function connections(string $type, int $profileId, int $viewerId, int $page, int $limit): array
    {
        $join = $type === 'followers'
            ? 'JOIN follows f ON f.follower_id = u.id AND f.following_id = ?'
            : 'JOIN follows f ON f.following_id = u.id AND f.follower_id = ?';
        return self::page(
            'SELECT ' . self::USER_COLUMNS . " FROM users u $join WHERE " . self::VISIBLE_USER . ' ORDER BY f.created_at DESC, u.id DESC',
            [$profileId, $viewerId, $viewerId],
            $viewerId,
            $page,
            $limit
        );
    }

    /** @return array{users: list<array>, hasMore: bool} solicitudes pendientes recibidas, más recientes primero. */
    public static function pendingRequests(int $userId, int $page, int $limit): array
    {
        return self::page(
            'SELECT ' . self::USER_COLUMNS . ", fr.created_at AS requested_at
             FROM follow_requests fr JOIN users u ON u.id = fr.requester_id
             WHERE fr.target_id = ? AND fr.status = 'pending' AND " . self::VISIBLE_USER . '
             ORDER BY fr.created_at DESC, fr.id DESC',
            [$userId, $userId, $userId],
            $userId,
            $page,
            $limit
        );
    }

    /**
     * Para @mencionar: amistades (seguimiento mutuo), luego cuentas que sigue y luego seguidores, sin bloqueos.
     * Con $term solo las que empiezan por él (usuario) o lo contienen (nombre).
     *
     * @return list<array{id:int, username:string, display_name:string, avatar_path:?string, is_verified:int, relation:string}>
     */
    public static function mentionCandidates(int $userId, string $term, int $limit): array
    {
        $where = '';
        $params = [$userId, $userId, $userId, $userId, $userId, $userId, $userId];
        if ($term !== '') {
            $like = str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], mb_strtolower($term));
            $where = " AND (u.username LIKE ? OR u.display_name LIKE ?)";
            array_push($params, $like . '%', '%' . $like . '%');
        }
        $rows = self::fetchAll(
            "SELECT x.* FROM (
                SELECT u.id, u.username, u.display_name, u.avatar_path, u.is_verified,
                       EXISTS (SELECT 1 FROM follows a WHERE a.follower_id = ? AND a.following_id = u.id) AS i_follow,
                       EXISTS (SELECT 1 FROM follows b WHERE b.follower_id = u.id AND b.following_id = ?) AS follows_me
                FROM users u
                JOIN (SELECT following_id AS uid FROM follows WHERE follower_id = ?
                      UNION SELECT follower_id FROM follows WHERE following_id = ?) r ON r.uid = u.id
                WHERE u.status = 'active' AND u.id <> ?
                  AND NOT EXISTS (SELECT 1 FROM blocks bl WHERE (bl.blocker_id = ? AND bl.blocked_id = u.id) OR (bl.blocker_id = u.id AND bl.blocked_id = ?))
                  $where
             ) x
             ORDER BY (x.i_follow + x.follows_me) DESC, x.i_follow DESC, x.display_name
             LIMIT " . max(1, min(30, $limit)),
            $params
        );
        return array_map(static fn (array $r): array => [
            'id'           => (int) $r['id'],
            'username'     => (string) $r['username'],
            'display_name' => (string) $r['display_name'],
            'avatar_path'  => $r['avatar_path'],
            'is_verified'  => (int) $r['is_verified'],
            'relation'     => $r['i_follow'] && $r['follows_me'] ? 'friend' : ($r['i_follow'] ? 'following' : 'follower'),
        ], $rows);
    }

    /** Personas que el usuario aún no sigue, de la más cercana a la menos, con el motivo (ver People::suggestions). */
    public static function suggestions(int $viewerId, int $limit = 3): array
    {
        return People::suggestions($viewerId, $limit)['users'];
    }

    /** Ejecuta una consulta de usuarios paginada y le añade la relación con quien mira. */
    private static function page(string $sql, array $params, int $viewerId, int $page, int $limit): array
    {
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $rows = self::fetchAll($sql . ' LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit), $params);
        return [
            'users'   => self::withRelations($viewerId, array_slice($rows, 0, $limit)),
            'hasMore' => count($rows) > $limit,
        ];
    }
}
