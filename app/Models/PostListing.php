<?php
declare(strict_types=1);

namespace Trevix\Models;

/**
 * Datos comerciales de una publicación en una comunidad de ventas (1:1 con posts).
 */
final class PostListing extends Model
{
    public const CONTACT_TYPES = ['whatsapp', 'message', 'phone', 'other'];

    public const PRODUCT_CATEGORIES = [
        'Electrónica', 'Moda', 'Hogar', 'Vehículos', 'Inmuebles', 'Servicios',
        'Alimentos', 'Belleza', 'Deportes', 'Otros',
    ];

    public static function find(int $postId): ?array
    {
        $row = self::fetchOne('SELECT * FROM post_listings WHERE post_id = ? LIMIT 1', [$postId]);
        return $row !== null ? self::present($row) : null;
    }

    /** @param array<int, int> $postIds */
    public static function mapForPosts(array $postIds): array
    {
        if ($postIds === []) {
            return [];
        }
        $placeholders = implode(',', array_fill(0, count($postIds), '?'));
        $rows = self::fetchAll("SELECT * FROM post_listings WHERE post_id IN ($placeholders)", $postIds);
        $out = [];
        foreach ($rows as $row) {
            $out[(int) $row['post_id']] = self::present($row);
        }
        return $out;
    }

    public static function upsert(int $postId, array $data): void
    {
        self::execute(
            'INSERT INTO post_listings (post_id, title, product_category, price_cents, currency, contact_type, contact_value,
                location_name, location_lat, location_lng)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE title = VALUES(title), product_category = VALUES(product_category), price_cents = VALUES(price_cents),
                currency = VALUES(currency), contact_type = VALUES(contact_type), contact_value = VALUES(contact_value),
                location_name = VALUES(location_name), location_lat = VALUES(location_lat), location_lng = VALUES(location_lng),
                updated_at = NOW()',
            [
                $postId,
                $data['title'],
                $data['product_category'],
                $data['price_cents'],
                $data['currency'],
                $data['contact_type'],
                $data['contact_value'],
                $data['location_name'],
                $data['location_lat'],
                $data['location_lng'],
            ]
        );
    }

  public static function delete(int $postId): void
    {
        self::execute('DELETE FROM post_listings WHERE post_id = ?', [$postId]);
    }

    /**
     * Productos en una comunidad de ventas (publicaciones visibles para quien mira).
     *
     * @return array{posts: list<int>, hasMore: bool}
     */
    public static function discoverInCommunity(
        int $communityId,
        int $viewerId,
        string $term,
        ?string $category,
        ?int $minCents,
        ?int $maxCents,
        int $page,
        int $limit
    ): array {
        $join = ' JOIN post_listings pl ON pl.post_id = p.id';
        $where = ['p.community_id = ?'];
        $params = [$communityId];
        if ($category !== null && in_array($category, self::PRODUCT_CATEGORIES, true)) {
            $where[] = 'pl.product_category = ?';
            $params[] = $category;
        }
        if ($minCents !== null && $minCents > 0) {
            $where[] = 'pl.price_cents >= ?';
            $params[] = $minCents;
        }
        if ($maxCents !== null && $maxCents > 0) {
            $where[] = 'pl.price_cents <= ?';
            $params[] = $maxCents;
        }
        $term = trim($term);
        if ($term !== '') {
            $like = '%' . self::likeEscape($term) . '%';
            $where[] = '(pl.title LIKE ? OR p.body LIKE ?)';
            array_push($params, $like, $like);
        }
        return Post::feed($viewerId, [
            'join'       => $join,
            'where'      => implode(' AND ', $where),
            'params'     => $params,
            'page'       => $page,
            'limit'      => $limit,
        ]);
    }

    private static function present(array $row): array
    {
        return [
            'post_id'           => (int) $row['post_id'],
            'title'             => $row['title'],
            'product_category'  => $row['product_category'],
            'price_cents'       => (int) $row['price_cents'],
            'currency'          => $row['currency'],
            'contact_type'      => $row['contact_type'],
            'contact_value'     => $row['contact_value'],
            'location'          => $row['location_name'] !== null ? [
                'name' => $row['location_name'],
                'lat'  => $row['location_lat'] !== null ? (float) $row['location_lat'] : null,
                'lng'  => $row['location_lng'] !== null ? (float) $row['location_lng'] : null,
            ] : null,
        ];
    }
}