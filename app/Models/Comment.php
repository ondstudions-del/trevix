<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Core\Database;
use Trevix\Services\Giphy;

/**
 * Comentarios con un nivel de respuestas (parent_id). posts.comments_count cuenta comentarios
 * y respuestas; comments.replies_count cuenta las respuestas directas de cada comentario.
 */
final class Comment extends Model
{
    private const SELECT = 'SELECT c.id, c.post_id, c.user_id, c.parent_id, c.body, c.replies_count, c.is_edited, c.created_at,
            c.gif_id, c.gif_kind, c.gif_url, c.gif_width, c.gif_height, c.gif_title, c.gift_send_id,
            c.media_path, c.media_width, c.media_height, c.likes_count, c.dislikes_count,
            gs.gift_name, gs.gift_kind, gs.media AS gift_media, gs.width AS gift_width, gs.height AS gift_height, gs.price_cents AS gift_price_cents,
            (SELECT cr.value FROM comment_reactions cr WHERE cr.comment_id = c.id AND cr.user_id = ?) AS viewer_value,
            u.username, u.display_name, u.avatar_path, u.is_verified
        FROM comments c JOIN users u ON u.id = c.user_id
        LEFT JOIN gift_sends gs ON gs.id = c.gift_send_id';

    public const REACTIONS = ['like' => 1, 'dislike' => -1];

    private const VISIBLE = "c.status = 'published' AND u.status = 'active' AND NOT EXISTS (
            SELECT 1 FROM blocks b WHERE (b.blocker_id = ? AND b.blocked_id = c.user_id) OR (b.blocker_id = c.user_id AND b.blocked_id = ?))";

    public static function find(int $id): ?array
    {
        return self::fetchOne(
            "SELECT id, post_id, user_id, parent_id, body, media_path, gif_id, gift_send_id, is_edited, created_at
             FROM comments WHERE id = ? AND status = 'published' LIMIT 1",
            [$id]
        );
    }

    /** Edita el texto de un comentario propio (sin límite de tiempo). Devuelve false si no aplica. */
    public static function editBody(int $id, int $userId, string $body): bool
    {
        $comment = self::find($id);
        if ($comment === null || (int) ($comment['user_id'] ?? 0) !== $userId) {
            return false;
        }
        // Se puede editar aunque haya foto/GIF (el adjunto se conserva).
        $changed = self::execute(
            'UPDATE comments SET body = ?, is_edited = 1 WHERE id = ? AND user_id = ? AND status = ?',
            [$body, $id, $userId, 'published']
        );
        return $changed === 1;
    }

    /** Comentario visible con la misma forma que el listado (para devolver tras editar). */
    public static function findShaped(int $id, int $viewerId): ?array
    {
        $row = self::fetchOne(
            self::SELECT . ' WHERE c.id = ? AND ' . self::VISIBLE . ' LIMIT 1',
            [$viewerId, $id, $viewerId, $viewerId]
        );
        return $row !== null ? self::shape($row) : null;
    }

    /**
     * Listado del panel: comentarios por texto o autor (@usuario), del más reciente al más antiguo.
     * @return array{comments: list<array>, hasMore: bool}
     */
    public static function adminList(string $term, int $page, int $limit): array
    {
        $where = ["c.status = 'published'"];
        $params = [];
        $term = trim($term);
        if (str_starts_with($term, '@')) {
            $where[] = 'u.username = ?';
            $params[] = mb_strtolower(substr($term, 1));
        } elseif ($term !== '') {
            $where[] = 'c.body LIKE ?';
            $params[] = '%' . self::likeEscape($term) . '%';
        }
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $rows = self::fetchAll(
            "SELECT c.id, c.post_id, c.user_id, c.parent_id, c.body, c.gif_url, c.gif_kind, c.created_at, c.replies_count,
                    u.username, u.display_name, u.avatar_path, u.role AS author_role,
                    (SELECT COUNT(*) FROM reports r WHERE r.target_type = 'comment' AND r.target_id = c.id AND r.status IN ('open', 'reviewing')) AS open_reports
             FROM comments c JOIN users u ON u.id = c.user_id
             WHERE " . implode(' AND ', $where) . '
             ORDER BY c.id DESC LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit),
            $params
        );
        return ['comments' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    public static function topLevelCount(int $postId): int
    {
        return (int) self::fetchValue(
            "SELECT COUNT(*) FROM comments WHERE post_id = ? AND parent_id IS NULL AND status = 'published'",
            [$postId]
        );
    }

    /** @param array|null $gif campos gif_* de Giphy::resolve */
    /** @param array|null $media path, width, height */
    public static function create(int $postId, int $userId, ?int $parentId, string $body, ?array $gif = null, ?array $media = null, ?int $giftSendId = null): int
    {
        return (int) Database::transaction(static function () use ($postId, $userId, $parentId, $body, $gif, $media, $giftSendId): int {
            self::execute(
                'INSERT INTO comments (post_id, user_id, parent_id, body, gif_id, gif_kind, gif_url, gif_width, gif_height, gif_title, gift_send_id, media_path, media_width, media_height)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $postId, $userId, $parentId, $body,
                    $gif['gif_id'] ?? null, $gif['gif_kind'] ?? null, $gif['gif_url'] ?? null,
                    $gif['gif_width'] ?? null, $gif['gif_height'] ?? null, $gif['gif_title'] ?? null,
                    $giftSendId,
                    $media['path'] ?? null, $media['width'] ?? null, $media['height'] ?? null,
                ]
            );
            $id = (int) self::db()->lastInsertId();
            self::execute('UPDATE posts SET comments_count = comments_count + 1 WHERE id = ?', [$postId]);
            if ($parentId !== null) {
                self::execute('UPDATE comments SET replies_count = replies_count + 1 WHERE id = ?', [$parentId]);
            }
            return $id;
        });
    }

    /** Borra el comentario y, en cascada, sus respuestas; ajusta los contadores. */
    public static function delete(array $comment): void
    {
        Database::transaction(static function () use ($comment): void {
            $id = (int) $comment['id'];
            $removed = 1 + (int) self::fetchValue('SELECT COUNT(*) FROM comments WHERE parent_id = ?', [$id]);

            self::execute(
                'UPDATE posts SET comments_count = GREATEST(CAST(comments_count AS SIGNED) - ?, 0) WHERE id = ?',
                [$removed, (int) $comment['post_id']]
            );
            if ($comment['parent_id'] !== null) {
                self::execute(
                    'UPDATE comments SET replies_count = replies_count - (replies_count > 0) WHERE id = ?',
                    [(int) $comment['parent_id']]
                );
            }
            self::execute('DELETE FROM comments WHERE id = ?', [$id]);
        });
    }

    /**
     * Comentarios principales de una publicación (del más antiguo al más reciente) con sus respuestas.
     * @return array{comments: list<array>, hasMore: bool}
     */
    public static function forPost(int $postId, int $viewerId, int $page, int $perPage): array
    {
        $rows = self::fetchAll(
            self::SELECT . ' WHERE c.post_id = ? AND c.parent_id IS NULL AND ' . self::VISIBLE
            . ' ORDER BY c.id ASC LIMIT ' . ($perPage + 1) . ' OFFSET ' . (max(0, $page - 1) * $perPage),
            [$viewerId, $postId, $viewerId, $viewerId]
        );
        $hasMore = count($rows) > $perPage;
        $rows = array_slice($rows, 0, $perPage);

        $replies = [];
        if ($rows !== []) {
            $ids = array_map(static fn (array $r) => (int) $r['id'], $rows);
            $marks = implode(',', array_fill(0, count($ids), '?'));
            foreach (self::fetchAll(
                self::SELECT . " WHERE c.parent_id IN ($marks) AND " . self::VISIBLE . ' ORDER BY c.id ASC',
                array_merge([$viewerId], $ids, [$viewerId, $viewerId])
            ) as $reply) {
                $replies[(int) $reply['parent_id']][] = self::shape($reply);
            }
        }

        $comments = [];
        foreach ($rows as $row) {
            $comment = self::shape($row);
            $comment['replies'] = $replies[$comment['id']] ?? [];
            $comments[] = $comment;
        }
        return ['comments' => $comments, 'hasMore' => $hasMore];
    }

    private static function reactionName(mixed $value): ?string
    {
        $name = array_search((int) $value, self::REACTIONS, true);
        return $value !== null && $name !== false ? $name : null;
    }

    /**
     * Me gusta, no me gusta o ninguno ($reaction null) de $userId en el comentario; los contadores solo cambian
     * cuando la fila cambia de verdad.
     * @return array{reaction: ?string, likes: int, dislikes: int}
     */
    public static function react(int $commentId, int $userId, ?string $reaction): array
    {
        return Database::transaction(static function () use ($commentId, $userId, $reaction): array {
            $old = self::fetchValue('SELECT value FROM comment_reactions WHERE comment_id = ? AND user_id = ? FOR UPDATE', [$commentId, $userId]);
            $old = $old !== null && $old !== false ? (int) $old : null;
            $new = $reaction !== null ? self::REACTIONS[$reaction] : null;
            if ($old !== $new) {
                if ($new === null) {
                    self::execute('DELETE FROM comment_reactions WHERE comment_id = ? AND user_id = ?', [$commentId, $userId]);
                } else {
                    self::execute(
                        'INSERT INTO comment_reactions (user_id, comment_id, value) VALUES (?, ?, ?)
                         ON DUPLICATE KEY UPDATE value = VALUES(value), created_at = NOW()',
                        [$userId, $commentId, $new]
                    );
                }
                $column = static fn (int $v): string => $v === 1 ? 'likes_count' : 'dislikes_count';
                if ($old !== null) {
                    $col = $column($old);
                    self::execute("UPDATE comments SET $col = $col - ($col > 0) WHERE id = ?", [$commentId]);
                }
                if ($new !== null) {
                    $col = $column($new);
                    self::execute("UPDATE comments SET $col = $col + 1 WHERE id = ?", [$commentId]);
                }
            }
            $counts = self::fetchOne('SELECT likes_count, dislikes_count FROM comments WHERE id = ?', [$commentId]);
            return [
                'reaction' => $reaction,
                'likes'    => (int) ($counts['likes_count'] ?? 0),
                'dislikes' => (int) ($counts['dislikes_count'] ?? 0),
            ];
        });
    }

    private static function shape(array $r): array
    {
        $gift = null;
        if (!empty($r['gift_send_id']) && !empty($r['gift_media'])) {
            $gift = [
                'send_id'   => (int) $r['gift_send_id'],
                'name'      => (string) $r['gift_name'],
                'kind'      => ($r['gift_kind'] ?? '') === 'gif' ? 'gif' : 'sticker',
                'media'     => (string) $r['gift_media'],
                'width'     => (int) ($r['gift_width'] ?? 0),
                'height'    => (int) ($r['gift_height'] ?? 0),
                'price_cents' => (int) ($r['gift_price_cents'] ?? 0),
            ];
        }
        return [
            'id'            => (int) $r['id'],
            'post_id'       => (int) $r['post_id'],
            'user_id'       => (int) $r['user_id'],
            'parent_id'     => $r['parent_id'] !== null ? (int) $r['parent_id'] : null,
            'body'          => $r['body'],
            'is_edited'     => !empty($r['is_edited']),
            'gif'           => Giphy::fromRow($r),
            'gift'          => $gift,
            'media'         => isset($r['media_path']) && $r['media_path'] !== null && $r['media_path'] !== ''
                ? ['path' => (string) $r['media_path'], 'width' => (int) ($r['media_width'] ?? 0), 'height' => (int) ($r['media_height'] ?? 0)]
                : null,
            'replies_count' => (int) $r['replies_count'],
            'likes_count'    => (int) $r['likes_count'],
            'dislikes_count' => (int) $r['dislikes_count'],
            'viewer_reaction' => self::reactionName($r['viewer_value']),
            'created_at'    => $r['created_at'],
            'user'          => [
                'id'           => (int) $r['user_id'],
                'username'     => $r['username'],
                'display_name' => $r['display_name'],
                'avatar_path'  => $r['avatar_path'],
                'is_verified'  => (bool) $r['is_verified'],
            ],
            'replies'       => [],
        ];
    }
}
