<?php
declare(strict_types=1);

namespace Trevix\Models;

use Trevix\Core\Database;
use Trevix\Services\MediaUpload;

/**
 * Publicaciones y feeds. Toda lectura pasa por visibleTo(): una publicación solo se muestra si está
 * publicada, su autor está activo, no hay bloqueo entre ambos y la visibilidad (pública, seguidores,
 * solo yo) y la privacidad de la cuenta lo permiten.
 */
final class Post extends Model
{
    public const FORMATS = ['post', 'thread'];
    public const VISIBILITIES = ['public' => 'Público', 'followers' => 'Seguidores', 'private' => 'Solo yo', 'subscribers' => 'Suscriptores'];
    /** Edad mínima para ver contenido para adultos (+18). */
    public const ADULT_AGE = 18;

    /** Acontecimientos importantes: etiqueta e icono (assets/icons). */
    public const LIFE_EVENTS = [
        'job'          => ['Nuevo trabajo', 'briefcase'],
        'graduation'   => ['Graduación', 'graduation-cap'],
        'move'         => ['Mudanza a una nueva ciudad', 'house'],
        'relationship' => ['Nueva relación', 'heart'],
        'family'       => ['Nuevo miembro en la familia', 'users'],
        'travel'       => ['Viaje', 'map-pin'],
        'achievement'  => ['Logro personal', 'trophy'],
        'project'      => ['Nuevo proyecto', 'rocket'],
        'birthday'     => ['Cumpleaños', 'cake'],
        'other'        => ['Acontecimiento importante', 'star'],
    ];

    private const SELECT = 'SELECT p.id, p.user_id, p.community_id, p.shared_post_id, p.song_id, p.song_start, p.format, p.body, p.visibility, p.is_edited, p.is_adult, p.spoiler, p.temporary, p.expires_at,
            p.adult_label, p.adult_source,
            p.background, p.life_event, p.location_name, p.location_lat, p.location_lng, p.event_id, p.featured_at,
            p.gif_id, p.gif_kind, p.gif_url, p.gif_width, p.gif_height, p.gif_title,
            p.created_at, p.likes_count, p.comments_count, p.shares_count, p.saves_count,
            u.pinned_post_id AS author_pinned_post_id,
            u.username, u.display_name, u.avatar_path, u.is_verified, u.is_private, u.is_adult AS author_is_adult, u.adult_label AS author_adult_label,
            c.slug AS community_slug, c.name AS community_name, c.visibility AS community_visibility, c.kind AS community_kind, c.is_verified AS community_verified,
            EXISTS (SELECT 1 FROM likes l WHERE l.user_id = ? AND l.post_id = p.id) AS viewer_liked,
            EXISTS (SELECT 1 FROM saved_posts sp WHERE sp.user_id = ? AND sp.post_id = p.id) AS viewer_saved,
            EXISTS (SELECT 1 FROM follows vf WHERE vf.follower_id = ? AND vf.following_id = p.user_id) AS viewer_follows,
            EXISTS (SELECT 1 FROM collaborator_subscriptions vs
                WHERE vs.collaborator_id = p.user_id AND vs.subscriber_id = ? AND vs.expires_at > NOW()) AS viewer_subscribed
        FROM posts p
        JOIN users u ON u.id = p.user_id
        LEFT JOIN communities c ON c.id = p.community_id';

    /**
     * Condición SQL de visibilidad para el usuario $viewerId (alias p = posts, u = users, c = communities).
     * Las publicaciones de una comunidad siguen las reglas de la comunidad (activa y pública, o el lector
     * es miembro activo) en lugar de la visibilidad y privacidad de la cuenta del autor.
     * Las de «Suscriptores» aparecen en el feed y el perfil (bloqueadas si no hay suscripción vigente);
     * en cuentas privadas solo si ya sigues o estás suscrito.
     * Las de contenido para adultos (+18) solo las ven las cuentas mayores de edad según su fecha de nacimiento
     * (sin fecha cuenta como menor); la app muestra una advertencia antes de revelar el medio.
     */
    private static function visibleTo(int $viewerId): array
    {
        $sql = "p.status = 'published' AND u.status = 'active' AND (p.user_id = ? OR (
                NOT EXISTS (SELECT 1 FROM blocks b
                    WHERE (b.blocker_id = ? AND b.blocked_id = p.user_id) OR (b.blocker_id = p.user_id AND b.blocked_id = ?))
                AND ((p.is_adult = 0 AND COALESCE(u.is_adult, 0) = 0) OR EXISTS (SELECT 1 FROM users va
                    WHERE va.id = ? AND va.birth_date IS NOT NULL AND va.birth_date <= CURDATE() - INTERVAL " . self::ADULT_AGE . " YEAR))
                AND (
                    (p.community_id IS NULL AND (
                        (p.visibility = 'public'
                            AND (u.is_private = 0
                                OR EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = ? AND f.following_id = p.user_id)))
                        OR (p.visibility = 'followers'
                            AND EXISTS (SELECT 1 FROM follows f2 WHERE f2.follower_id = ? AND f2.following_id = p.user_id)
                            AND (u.is_private = 0
                                OR EXISTS (SELECT 1 FROM follows f3 WHERE f3.follower_id = ? AND f3.following_id = p.user_id)))
                        OR (p.visibility = 'subscribers'
                            AND (u.is_private = 0
                                OR EXISTS (SELECT 1 FROM follows f4 WHERE f4.follower_id = ? AND f4.following_id = p.user_id)
                                OR EXISTS (SELECT 1 FROM collaborator_subscriptions cs
                                    WHERE cs.collaborator_id = p.user_id AND cs.subscriber_id = ? AND cs.expires_at > NOW())))
                    ))
                    OR (p.community_id IS NOT NULL AND c.status = 'active'
                        AND (c.visibility = 'public' OR EXISTS (SELECT 1 FROM community_members cm
                            WHERE cm.community_id = p.community_id AND cm.user_id = ? AND cm.status = 'active')))
                )
                AND (p.expires_at IS NULL OR p.expires_at > NOW())
            ))";
        return [$sql, array_fill(0, 10, $viewerId)];
    }

    /** Si la cuenta tiene la edad para ver contenido para adultos (para mostrar u ocultar la opción al publicar). */
    public static function viewerIsAdult(int $userId): bool
    {
        return $userId > 0 && (bool) self::fetchValue(
            'SELECT birth_date IS NOT NULL AND birth_date <= CURDATE() - INTERVAL ' . self::ADULT_AGE . ' YEAR FROM users WHERE id = ?',
            [$userId]
        );
    }

    /**
     * Registra que $viewerId vio estas publicaciones (una vez por persona; las propias no cuentan). Se usa al
     * entregar un feed o el detalle de una publicación.
     */
    public static function recordViews(array $postIds, int $viewerId): void
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $postIds))));
        if ($viewerId < 1 || $ids === []) {
            return;
        }
        $marks = implode(',', array_fill(0, count($ids), '?'));
        self::execute(
            "INSERT IGNORE INTO post_views (post_id, user_id)
             SELECT id, ? FROM posts WHERE id IN ($marks) AND user_id <> ?",
            array_merge([$viewerId], $ids, [$viewerId])
        );
    }

    /**
     * Guarda el tiempo más largo que $viewerId tuvo la publicación en pantalla (también cuenta como vista).
     * Devuelve los segundos que había antes.
     */
    public static function recordWatch(int $postId, int $viewerId, int $seconds): int
    {
        $before = (int) self::fetchValue('SELECT watched_seconds FROM post_views WHERE post_id = ? AND user_id = ?', [$postId, $viewerId]);
        self::execute(
            'INSERT INTO post_views (post_id, user_id, watched_seconds) VALUES (?, ?, ?)
             ON DUPLICATE KEY UPDATE watched_seconds = GREATEST(watched_seconds, VALUES(watched_seconds))',
            [$postId, $viewerId, max(0, min(3600, $seconds))]
        );
        return $before;
    }

    // -------------------------------------------------------------------------
    // Lectura
    // -------------------------------------------------------------------------

    /** Publicación visible para el usuario, ya preparada para la vista. */
    public static function findVisible(int $id, int $viewerId): ?array
    {
        $posts = self::byIds([$id], $viewerId);
        return $posts[$id] ?? null;
    }

    /** Fila cruda (sin filtros de visibilidad) para comprobaciones de propiedad. */
    public static function pinnedId(int $userId): int
    {
        return (int) self::fetchValue('SELECT pinned_post_id FROM users WHERE id = ? LIMIT 1', [$userId]);
    }

    /** Ancla una publicación en el perfil de su autor (reemplaza la anterior) o la desancla. */
    public static function setPinned(int $userId, int $postId, bool $pinned): void
    {
        if ($pinned) {
            self::execute('UPDATE users SET pinned_post_id = ? WHERE id = ?', [$postId, $userId]);
        } else {
            self::execute('UPDATE users SET pinned_post_id = NULL WHERE id = ? AND pinned_post_id = ?', [$userId, $postId]);
        }
    }

    public static function findRaw(int $id): ?array
    {
        return self::fetchOne(
            'SELECT id, user_id, community_id, shared_post_id, song_id, event_id, format, body, visibility, status, featured_at FROM posts WHERE id = ? LIMIT 1',
            [$id]
        );
    }

    /**
     * Consulta paginada de un feed.
     *
     * @param array{where?:string, params?:array, join?:string, joinParams?:array, order?:string, orderBy?:string, before?:int, page?:int, limit?:int} $q
     *   order: 'recent' (cursor por id) | 'score' (popularidad, paginación por página)
     *          | 'saved' (fecha de guardado, por página; requiere un join con alias "saved")
     *          | 'featured' (destacadas, la más reciente primero) | 'custom' (orderBy fijo del código, nunca del usuario).
     * @return array{posts: list<array>, next: ?array} next = parámetros GET para la siguiente página.
     */
    public static function feed(int $viewerId, array $q = []): array
    {
        [$visSql, $visParams] = self::visibleTo($viewerId);
        $limit = max(1, min(50, (int) ($q['limit'] ?? 15)));
        $order = $q['order'] ?? 'recent';

        $sql = self::SELECT . ' ' . ($q['join'] ?? '') . ' WHERE ' . $visSql;
        $params = array_merge([$viewerId, $viewerId, $viewerId, $viewerId], $q['joinParams'] ?? [], $visParams);

        if (!empty($q['where'])) {
            $sql .= ' AND (' . $q['where'] . ')';
            $params = array_merge($params, $q['params'] ?? []);
        }

        $page = max(1, (int) ($q['page'] ?? 1));
        if ($order === 'recent') {
            $before = (int) ($q['before'] ?? 0);
            if ($before > 0) {
                $sql .= ' AND p.id < ?';
                $params[] = $before;
            }
            $sql .= ' ORDER BY p.id DESC LIMIT ' . ($limit + 1);
        } else {
            $sql .= match ($order) {
                'saved'    => ' ORDER BY saved.created_at DESC, p.id DESC',
                'featured' => ' ORDER BY p.featured_at DESC, p.id DESC',
                'custom'   => ' ORDER BY ' . $q['orderBy'],
                default    => ' ORDER BY (p.likes_count * 2 + p.comments_count * 3 + p.shares_count * 4 + p.saves_count) DESC, p.id DESC',
            };
            $sql .= ' LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit);
        }

        $rows = self::fetchAll($sql, $params);
        $hasMore = count($rows) > $limit;
        $rows = array_slice($rows, 0, $limit);
        $posts = self::hydrate($rows, $viewerId);
        self::recordViews(array_column($posts, 'id'), $viewerId);

        $next = null;
        if ($hasMore && $rows !== []) {
            $next = $order === 'recent' ? ['before' => (int) end($rows)['id']] : ['page' => $page + 1];
        }
        return ['posts' => $posts, 'next' => $next];
    }

    /** Datos ligeros de las publicaciones visibles de un filtro para ordenarlas en PHP. No registra visualizaciones. */
    public static function rankCandidates(int $viewerId, array $q, int $limit): array
    {
        [$visSql, $visParams] = self::visibleTo($viewerId);
        $src = 'COALESCE(p.shared_post_id, p.id)';
        return self::fetchAll(
            "SELECT p.id, p.user_id, p.community_id, p.shared_post_id, p.format, p.visibility, p.is_adult,
                    p.likes_count, p.comments_count, p.shares_count, p.saves_count,
                    CHAR_LENGTH(COALESCE(p.body, '')) AS body_length,
                    TIMESTAMPDIFF(MINUTE, p.created_at, NOW()) AS age_minutes,
                    u.is_verified, u.country, u.locale,
                    (SELECT GROUP_CONCAT(pt.topic_id) FROM post_topics pt WHERE pt.post_id = $src) AS topic_ids,
                    (SELECT GROUP_CONCAT(ph.hashtag_id) FROM post_hashtags ph WHERE ph.post_id = $src) AS hashtag_ids,
                    (SELECT m.type FROM post_media m WHERE m.post_id = $src ORDER BY m.position LIMIT 1) AS media_type,
                    (SELECT COUNT(*) FROM post_media m2 WHERE m2.post_id = $src) AS media_count
             FROM posts p
             JOIN users u ON u.id = p.user_id
             LEFT JOIN communities c ON c.id = p.community_id
             WHERE $visSql AND ({$q['where']})
             ORDER BY p.id DESC LIMIT " . max(1, $limit),
            array_merge($visParams, $q['params'] ?? [])
        );
    }

    /** Ids visibles de un filtro, más antiguos que $beforeId, del más reciente al más antiguo. */
    public static function rankOverflow(int $viewerId, array $q, int $beforeId, int $limit): array
    {
        [$visSql, $visParams] = self::visibleTo($viewerId);
        $rows = self::fetchAll(
            "SELECT p.id FROM posts p JOIN users u ON u.id = p.user_id LEFT JOIN communities c ON c.id = p.community_id
             WHERE $visSql AND ({$q['where']}) AND p.id < ? ORDER BY p.id DESC LIMIT " . max(1, $limit),
            array_merge($visParams, $q['params'] ?? [], [$beforeId])
        );
        return array_map('intval', array_column($rows, 'id'));
    }

    /** Las publicaciones $ids que siguen siendo visibles, en ese mismo orden. */
    public static function rankedPage(int $viewerId, array $q, array $ids): array
    {
        $ids = array_values(array_unique(array_map('intval', $ids)));
        if ($ids === []) {
            return [];
        }
        $result = self::feed($viewerId, [
            'where'   => '(' . $q['where'] . ') AND p.id IN (' . implode(',', $ids) . ')',
            'params'  => $q['params'] ?? [],
            'order'   => 'custom',
            'orderBy' => 'FIELD(p.id, ' . implode(',', $ids) . ')',
            'limit'   => count($ids),
        ]);
        return $result['posts'];
    }

    /**
     * Publicaciones visibles de otras cuentas posteriores a $afterId con el filtro de una pestaña (aviso «nuevas
     * publicaciones» del inicio). Cuenta hasta 99; no registra visualizaciones.
     */
    /** Quita ids que el cliente ya tiene en pantalla (evita avisos fantasma en «Para ti» mezclado). */
    public static function excludeLoadedIds(array $q, array $ids): array
    {
        $ids = array_values(array_unique(array_filter(array_map('intval', $ids), static fn (int $id) => $id > 0)));
        if ($ids === []) {
            return $q;
        }
        $ids = array_slice($ids, 0, 800);
        $marks = implode(',', array_fill(0, count($ids), '?'));
        $q['where'] = '(' . ($q['where'] ?? '1 = 1') . ') AND p.id NOT IN (' . $marks . ')';
        $q['params'] = array_merge($q['params'] ?? [], $ids);
        return $q;
    }

    /**
     * @param int $sinceUnix >0: solo publicaciones con created_at posterior (app móvil). 0: id &gt; $afterId (web legacy).
     */
    public static function countNewer(int $viewerId, array $q, int $afterId, array $excludeIds = [], int $sinceUnix = 0): int
    {
        $q = self::excludeLoadedIds($q, $excludeIds);
        [$visSql, $visParams] = self::visibleTo($viewerId);
        $sql = 'SELECT p.id FROM posts p JOIN users u ON u.id = p.user_id LEFT JOIN communities c ON c.id = p.community_id
                WHERE ' . $visSql . ' AND p.user_id <> ?';
        $params = array_merge($visParams, [$viewerId]);
        if ($afterId > 0) {
            $sql .= ' AND p.id > ?';
            $params[] = $afterId;
        }
        if ($sinceUnix > 0) {
            $sql .= ' AND p.created_at > FROM_UNIXTIME(?)';
            $params[] = $sinceUnix;
        }
        if (!empty($q['where'])) {
            $sql .= ' AND (' . $q['where'] . ')';
            $params = array_merge($params, $q['params'] ?? []);
        }
        return (int) self::fetchValue('SELECT COUNT(*) FROM (' . $sql . ' LIMIT 99) t', $params);
    }

    /** Publicaciones del aviso «nuevas», del id más alto al más bajo (no registra visualizaciones). */
    public static function listNewer(int $viewerId, array $q, int $afterId, int $limit = 25, array $excludeIds = [], int $sinceUnix = 0): array
    {
        $q = self::excludeLoadedIds($q, $excludeIds);
        $limit = max(1, min(30, $limit));
        $tailParts = ['p.user_id <> ?'];
        $tailParams = [$viewerId];
        if ($afterId > 0) {
            $tailParts[] = 'p.id > ?';
            $tailParams[] = $afterId;
        }
        if ($sinceUnix > 0) {
            $tailParts[] = 'p.created_at > FROM_UNIXTIME(?)';
            $tailParams[] = $sinceUnix;
        }
        $tail = implode(' AND ', $tailParts);
        $where = !empty($q['where']) ? '(' . $q['where'] . ') AND ' . $tail : $tail;
        $params = array_merge($q['params'] ?? [], $tailParams);
        return self::feed($viewerId, [
            'where'  => $where,
            'params' => $params,
            'order'  => 'recent',
            'limit'  => $limit,
        ] + $q);
    }

    /**
     * Filtro de «Guardado» por tipo: 'reels' (con video), 'posts' (sin video) o todo.
     *
     * @return array{where?:string}
     */
    public static function kindFilter(string $kind): array
    {
        $video = "EXISTS (SELECT 1 FROM post_media km WHERE km.post_id = p.id AND km.type = 'video')";
        return match ($kind) {
            'reels' => ['where' => $video],
            'posts' => ['where' => 'NOT ' . $video],
            default => [],
        };
    }

    /** Guardados del usuario, del más reciente al más antiguo (solo los que aún puede ver). */
    public static function saved(int $userId, int $page, int $limit, array $kind = []): array
    {
        return self::feed($userId, $kind + [
            'join'       => 'JOIN saved_posts saved ON saved.post_id = p.id AND saved.user_id = ?',
            'joinParams' => [$userId],
            'order'      => 'saved',
            'page'       => $page,
            'limit'      => $limit,
        ]);
    }

    /** Publicaciones que le gustaron, del me gusta más reciente al más antiguo (solo las que aún puede ver). */
    public static function liked(int $userId, int $page, int $limit, array $kind = []): array
    {
        return self::feed($userId, $kind + [
            'join'       => 'JOIN likes saved ON saved.post_id = p.id AND saved.user_id = ?',
            'joinParams' => [$userId],
            'order'      => 'saved',
            'page'       => $page,
            'limit'      => $limit,
        ]);
    }

    /** Publicaciones propias con visibilidad «Solo yo», la más reciente primero. */
    public static function privateOwn(int $userId, array $paging, array $kind = []): array
    {
        $where = "p.user_id = ? AND p.visibility = 'private'";
        $params = [$userId];
        if (isset($kind['where'])) {
            $where .= ' AND ' . $kind['where'];
        }
        return self::feed($userId, ['where' => $where, 'params' => $params] + $paging);
    }

    /**
     * Búsqueda de publicaciones por texto (FULLTEXT; con LIKE si solo hay palabras muy cortas),
     * de la más reciente a la más antigua y con las mismas reglas de visibilidad que el feed.
     */
    public static function search(int $viewerId, string $term, array $paging): array
    {
        $boolean = self::booleanSearch($term);
        $condition = $boolean !== ''
            ? ['where' => 'MATCH (p.body) AGAINST (? IN BOOLEAN MODE)', 'params' => [$boolean]]
            : ['where' => 'p.body LIKE ?', 'params' => ['%' . self::likeEscape(trim($term)) . '%']];
        return self::feed($viewerId, $condition + $paging);
    }

    /** Publicaciones con imágenes recientes y públicas (sección "Descubre" de Explorar). */
    public static function recentMedia(int $viewerId, int $limit = 12): array
    {
        return self::feed($viewerId, [
            'where'  => "p.visibility = 'public' AND EXISTS (SELECT 1 FROM post_media pm WHERE pm.post_id = p.id AND pm.type = 'image')",
            'limit'  => $limit,
        ])['posts'];
    }

    /**
     * Reels: todas las publicaciones con video que puede ver el usuario, mezcladas por sus intereses (hashtags, temas
     * y la predicción de la IA), interacción, frescura y cuentas que sigue, con una variación propia de cada sesión
     * ($seed) para que el orden no se repita. Los nuevos (48 h) de sus intereses van antes; los que marcó con
     * «No me importa» no salen. El orden es estable para un mismo $seed, así la paginación no repite ni salta videos.
     */
    public static function reels(int $viewerId, int $seed, int $page, int $limit, int $excludeId = 0): array
    {
        $viewer = (int) $viewerId;
        $seed = abs($seed) % 1000000;
        $order = "(p.created_at > NOW() - INTERVAL 48 HOUR AND " . \Trevix\Services\InterestService::affinitySql($viewer) . " > 0) DESC,
                (" . \Trevix\Services\InterestService::factorSql($viewer) . "
                * (p.likes_count * 2 + p.comments_count * 3 + p.shares_count * 4 + p.saves_count + 3)
                / POW(TIMESTAMPDIFF(HOUR, p.created_at, NOW()) + 6, 0.8)
                * (1 + 0.6 * EXISTS (SELECT 1 FROM follows rf WHERE rf.follower_id = $viewer AND rf.following_id = p.user_id))
                * (0.4 + CRC32(CONCAT(p.id, ':', $seed)) / 4294967295 * 1.2)) DESC, p.id DESC";
        return self::feed($viewerId, [
            'where'   => "EXISTS (SELECT 1 FROM post_media pm WHERE pm.post_id = p.id AND pm.type = 'video') AND p.id <> ?
                          AND NOT EXISTS (SELECT 1 FROM post_not_interested ni WHERE ni.user_id = ? AND ni.post_id = p.id)",
            'params'  => [$excludeId, $viewer],
            'order'   => 'custom',
            'orderBy' => $order,
            'page'    => $page,
            'limit'   => $limit,
        ]);
    }

    /**
     * Tarjetas breves de publicaciones compartidas en los chats, solo las que $viewerId puede ver (las demás no
     * aparecen y el chat dice «ya no está disponible»). @return array<int, array>
     */
    public static function cardsByIds(array $ids, int $viewerId): array
    {
        $ids = array_values(array_filter(array_map('intval', $ids)));
        if ($ids === [] || $viewerId < 1) {
            return [];
        }
        $out = [];
        foreach (self::byIds($ids, $viewerId, false) as $id => $post) {
            $first = $post['media'][0] ?? null;
            $video = $first !== null && $first['type'] === 'video';
            $out[$id] = [
                'id'         => $id,
                'available'  => true,
                'format'     => $post['format'],
                'is_reel'    => $video,
                'user'       => $post['user'],
                'body'       => mb_strimwidth((string) preg_replace('/\s+/u', ' ', $post['body']), 0, 160, '…'),
                'background' => $post['background'],
                'thumb'      => $first === null ? null : ($video ? $first['poster'] : $first['src']),
                'media_count' => count($post['media']),
                'is_adult'   => $post['is_adult'],
            ];
        }
        return $out;
    }

    /** @return array<int, array> publicaciones visibles indexadas por id. */
    private static function byIds(array $ids, int $viewerId, bool $withShared = true): array
    {
        $ids = array_values(array_unique(array_map('intval', $ids)));
        if ($ids === []) {
            return [];
        }
        [$visSql, $visParams] = self::visibleTo($viewerId);
        $marks = implode(',', array_fill(0, count($ids), '?'));
        $rows = self::fetchAll(
            self::SELECT . " WHERE p.id IN ($marks) AND " . $visSql,
            array_merge([$viewerId, $viewerId, $viewerId, $viewerId], $ids, $visParams)
        );

        $out = [];
        foreach (self::hydrate($rows, $viewerId, $withShared) as $post) {
            $out[$post['id']] = $post;
        }
        return $out;
    }

    /** Convierte filas SQL en el formato que usan las tarjetas: autor, adjuntos y publicación compartida. */
    private static function hydrate(array $rows, int $viewerId, bool $withShared = true): array
    {
        if ($rows === []) {
            return [];
        }
        $ids = array_map(static fn (array $r) => (int) $r['id'], $rows);
        $media = self::mediaFor($ids);
        $songs = Song::cardsFor(array_column($rows, 'song_id'));
        $events = Event::cardsFor(array_column($rows, 'event_id'), $viewerId);
        $polls = PostPoll::forPosts($ids, $viewerId);
        $listings = \Trevix\Models\PostListing::mapForPosts($ids);

        $shared = [];
        if ($withShared) {
            $sharedIds = array_filter(array_map(static fn (array $r) => (int) $r['shared_post_id'], $rows));
            $shared = self::byIds($sharedIds, $viewerId, false);
        }
        $views = self::viewCounts(array_map(
            static fn (array $r) => (int) $r['id'],
            array_filter($rows, static fn (array $r) => (int) $r['user_id'] === $viewerId)
        ));

        $posts = [];
        foreach ($rows as $r) {
            $id = (int) $r['id'];
            $sharedId = (int) $r['shared_post_id'];
            $postMedia = $media[$id] ?? [];
            // song_start se conserva aunque la canción se elimine (song_id pasa a NULL): así una publicación
            // que solo tenía música no se confunde con un compartido cuyo original desapareció.
            $hadSong = $r['song_start'] !== null;
            $ownContent = $r['body'] !== null || $postMedia !== [] || $hadSong || $r['gif_url'] !== null
                || $r['event_id'] !== null || $r['life_event'] !== null;
            $isRepost = $sharedId > 0 || !$ownContent;
            $lifeEvent = self::LIFE_EVENTS[$r['life_event'] ?? ''] ?? null;
            $songId = (int) $r['song_id'];
            $song = $hadSong ? ($songs[$songId] ?? Song::unavailable($songId)) + ['start' => (int) $r['song_start']] : null;

            $posts[] = [
                'id'             => $id,
                'user_id'        => (int) $r['user_id'],
                'user'           => [
                    'id'           => (int) $r['user_id'],
                    'username'     => $r['username'],
                    'display_name' => $r['display_name'],
                    'avatar_path'  => $r['avatar_path'],
                    'is_verified'  => (bool) $r['is_verified'],
                    'is_private'   => (bool) $r['is_private'],
                    'viewer_follows' => (bool) $r['viewer_follows'],
                ],
                'format'         => $r['format'],
                'background'     => !empty($r['background']) ? $r['background'] : null,
                'body'           => (string) ($r['body'] ?? ''),
                'life_event'     => $lifeEvent !== null ? ['key' => $r['life_event'], 'label' => $lifeEvent[0], 'icon' => $lifeEvent[1]] : null,
                'location'       => $r['location_name'] !== null ? [
                    'name' => $r['location_name'],
                    'lat'  => $r['location_lat'] !== null ? (float) $r['location_lat'] : null,
                    'lng'  => $r['location_lng'] !== null ? (float) $r['location_lng'] : null,
                ] : null,
                'gif'            => \Trevix\Services\Giphy::fromRow($r),
                'event'          => $events[(int) $r['event_id']] ?? null,
                'featured'       => $r['featured_at'] !== null,
                'pinned'         => isset($r['author_pinned_post_id']) && (int) $r['author_pinned_post_id'] === (int) $r['id'],
                'is_adult'       => !empty($r['is_adult']) || !empty($r['author_is_adult']),
                'adult_label'    => self::resolveAdultLabel($r),
                'spoiler'        => !empty($r['spoiler']),
                'temporary'      => !empty($r['temporary']),
                'expires_at'     => $r['expires_at'] ?? null,
                'poll'           => $polls[$id] ?? null,
                'visibility'     => $r['visibility'],
                'created_at'     => $r['created_at'],
                'is_edited'      => (bool) $r['is_edited'],
                'community'      => $r['community_slug'] ? [
                    'id'         => (int) $r['community_id'],
                    'slug'       => $r['community_slug'],
                    'name'       => $r['community_name'],
                    'visibility' => $r['community_visibility'],
                    'kind'       => $r['community_kind'] ?? 'club',
                    'is_verified' => !empty($r['community_verified']),
                ] : null,
                'listing'        => $listings[$id] ?? null,
                'scheduled_at'   => $r['scheduled_at'] ?? null,
                'schedule_meta'  => isset($r['schedule_meta']) ? (json_decode((string) $r['schedule_meta'], true) ?: []) : [],
                'media'          => $postMedia,
                'song'           => $song,
                'shared'         => $shared[$sharedId] ?? null,
                'shared_missing' => $isRepost && !isset($shared[$sharedId]),
                'likes_count'    => (int) $r['likes_count'],
                'comments_count' => (int) $r['comments_count'],
                'shares_count'   => (int) $r['shares_count'],
                'saves_count'    => (int) $r['saves_count'],
                'views_count'    => $viewerId > 0 && (int) $r['user_id'] === $viewerId ? ($views[$id] ?? 0) : null,
                'viewer_liked'   => (bool) $r['viewer_liked'],
                'viewer_saved'   => (bool) $r['viewer_saved'],
                'viewer_subscribed' => (bool) ($r['viewer_subscribed'] ?? false),
                'replies'        => [],
            ];
        }
        return $posts;
    }

    /**
     * Personas distintas que vieron cada publicación (solo se calcula para las del propio lector).
     * @return array<int, int>
     */
    private static function viewCounts(array $postIds): array
    {
        if ($postIds === []) {
            return [];
        }
        $marks = implode(',', array_fill(0, count($postIds), '?'));
        $out = [];
        foreach (self::fetchAll("SELECT post_id, COUNT(*) AS n FROM post_views WHERE post_id IN ($marks) GROUP BY post_id", array_values($postIds)) as $row) {
            $out[(int) $row['post_id']] = (int) $row['n'];
        }
        return $out;
    }

    /** @return array<int, list<array{type:string,src:string,alt:string}>> */
    private static function mediaFor(array $postIds): array
    {
        $marks = implode(',', array_fill(0, count($postIds), '?'));
        $rows = self::fetchAll(
            "SELECT id, post_id, type, path, poster_path, alt_text, width, height, duration_seconds, filter, song_sync
             FROM post_media WHERE post_id IN ($marks) ORDER BY post_id, position",
            $postIds
        );
        $out = [];
        foreach ($rows as $m) {
            $out[(int) $m['post_id']][] = [
                'id'       => (int) $m['id'],
                'type'     => $m['type'],
                'src'      => $m['path'],
                'poster'   => $m['poster_path'],
                'alt'      => (string) ($m['alt_text'] ?? ''),
                'width'    => $m['width'] !== null ? (int) $m['width'] : null,
                'height'   => $m['height'] !== null ? (int) $m['height'] : null,
                'duration' => $m['duration_seconds'] !== null ? (int) $m['duration_seconds'] : null,
                'filter'   => $m['filter'] ?: null,
                'song_sync' => !empty($m['song_sync']),
            ];
        }
        return $out;
    }

    // -------------------------------------------------------------------------
    // Escritura
    // -------------------------------------------------------------------------

    /**
     * Crea la publicación con sus adjuntos y hashtags en una transacción.
     * $media es el resultado de MediaUpload::storeAll(); $song, el de MusicService::resolveForUse().
     * $extras (ya validados por PostService): background, life_event, location (name, lat, lng), gif (columnas gif_*), event_id,
     * is_adult (marcada +18 por el autor) y poll (options: list<string>, days: int).
     */
    public static function create(
        int $userId,
        string $format,
        ?string $body,
        string $visibility,
        array $media,
        ?int $sharedPostId,
        ?int $communityId = null,
        ?array $song = null,
        array $extras = []
    ): int {
        return (int) Database::transaction(static function () use ($userId, $format, $body, $visibility, $media, $sharedPostId, $communityId, $song, $extras): int {
            $gif = $extras['gif'] ?? null;
            $location = $extras['location'] ?? null;
            self::execute(
                'INSERT INTO posts (user_id, community_id, shared_post_id, song_id, song_start, event_id, format, background, life_event, body,
                                    location_name, location_lat, location_lng, gif_id, gif_kind, gif_url, gif_width, gif_height, gif_title, visibility,
                                    is_adult, adult_source, adult_label, spoiler, temporary, expires_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $userId, $communityId, $sharedPostId, $song['id'] ?? null, $song['start'] ?? null, $extras['event_id'] ?? null,
                    $format, $extras['background'] ?? null, $extras['life_event'] ?? null, $body,
                    $location['name'] ?? null, $location['lat'] ?? null, $location['lng'] ?? null,
                    $gif['gif_id'] ?? null, $gif['gif_kind'] ?? null, $gif['gif_url'] ?? null,
                    $gif['gif_width'] ?? null, $gif['gif_height'] ?? null, $gif['gif_title'] ?? null,
                    $visibility,
                    !empty($extras['is_adult']) ? 1 : 0,
                    !empty($extras['is_adult']) ? 'author' : null,
                    !empty($extras['is_adult']) ? 'adult' : null,
                    !empty($extras['spoiler']) ? 1 : 0,
                    !empty($extras['temporary']) ? 1 : 0,
                    !empty($extras['temporary']) ? date('Y-m-d H:i:s', time() + 86400) : null,
                ]
            );
            $postId = (int) self::db()->lastInsertId();
            if (!empty($extras['poll'])) {
                PostPoll::create($postId, $extras['poll']['options'], (int) $extras['poll']['days']);
            }
            $scheduled = !empty($extras['scheduled_at']);
            if ($scheduled) {
                self::execute(
                    "UPDATE posts SET status = 'scheduled', scheduled_at = ?, schedule_meta = ? WHERE id = ?",
                    [$extras['scheduled_at'], json_encode($extras['schedule_meta'] ?? []), $postId]
                );
            } else {
                if ($song !== null) {
                    Song::incrementUses((int) $song['id']);
                }
                if ($communityId !== null) {
                    self::execute('UPDATE communities SET posts_count = posts_count + 1 WHERE id = ?', [$communityId]);
                }
            }

            foreach (array_values($media) as $position => $m) {
                self::execute(
                    'INSERT INTO post_media (post_id, type, path, poster_path, mime_type, size_bytes, width, height, duration_seconds, filter, song_sync, position)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [
                        $postId, $m['type'], $m['path'], $m['poster_path'] ?? null, $m['mime_type'], $m['size_bytes'],
                        $m['width'], $m['height'], $m['duration_seconds'] ?? null, $m['filter'] ?? null, !empty($m['song_sync']) ? 1 : 0, $position,
                    ]
                );
            }

            if ($scheduled) {
                return $postId;
            }
            Hashtag::sync($postId, (string) $body);
            self::execute('UPDATE users SET posts_count = posts_count + 1 WHERE id = ?', [$userId]);
            if ($sharedPostId !== null) {
                self::incrementShares($sharedPostId);
            }
            return $postId;
        });
    }

    // -------------------------------------------------------------------------
    // Programadas
    // -------------------------------------------------------------------------

    /** Publicaciones programadas de $userId, la más próxima primero. */
    public static function scheduledOf(int $userId): array
    {
        $rows = self::fetchAll(
            str_replace('SELECT p.id,', 'SELECT p.id, p.scheduled_at, p.schedule_meta,', self::SELECT)
            . " WHERE p.user_id = ? AND p.status = 'scheduled' ORDER BY p.scheduled_at ASC, p.id ASC LIMIT 50",
            [$userId, $userId, $userId, $userId, $userId]
        );
        return self::hydrate($rows, $userId);
    }

    public static function scheduledCount(int $userId): int
    {
        return (int) self::fetchValue("SELECT COUNT(*) FROM posts WHERE user_id = ? AND status = 'scheduled'", [$userId]);
    }

    public static function findScheduled(int $id): ?array
    {
        return self::fetchOne("SELECT * FROM posts WHERE id = ? AND status = 'scheduled' LIMIT 1", [$id]);
    }

    /** @return list<int> */
    public static function dueScheduled(int $limit): array
    {
        return array_map('intval', array_column(self::fetchAll(
            "SELECT id FROM posts WHERE status = 'scheduled' AND scheduled_at <= NOW() ORDER BY scheduled_at ASC LIMIT " . max(1, $limit)
        ), 'id'));
    }

    public static function reschedule(int $id, string $at): bool
    {
        self::execute("UPDATE posts SET scheduled_at = ?, schedule_meta = JSON_REMOVE(COALESCE(schedule_meta, '{}'), '$.failed') WHERE id = ? AND status = 'scheduled'", [$at, $id]);
        return self::findScheduled($id) !== null;
    }

    /** Deja la programada sin fecha automática para que su autor decida qué hacer. */
    public static function failScheduled(int $id, string $reason): void
    {
        self::execute(
            "UPDATE posts SET scheduled_at = NULL, schedule_meta = JSON_SET(COALESCE(schedule_meta, '{}'), '$.failed', ?) WHERE id = ? AND status = 'scheduled'",
            [$reason, $id]
        );
    }

    /**
     * Publica una programada. Se crea una fila nueva para que reciba un id reciente, porque los feeds se ordenan
     * por id. Devuelve el id publicado o null si ya no estaba programada.
     */
    public static function publishScheduled(int $id, bool $onlyDue): ?int
    {
        return Database::transaction(static function () use ($id, $onlyDue): ?int {
            $row = self::fetchOne(
                "SELECT * FROM posts WHERE id = ? AND status = 'scheduled'" . ($onlyDue ? ' AND scheduled_at <= NOW()' : '') . ' FOR UPDATE',
                [$id]
            );
            if ($row === null) {
                return null;
            }
            $waited = (int) self::fetchValue('SELECT TIMESTAMPDIFF(SECOND, created_at, NOW()) FROM posts WHERE id = ?', [$id]);
            $skip = ['id', 'status', 'scheduled_at', 'schedule_meta', 'created_at', 'updated_at', 'expires_at', 'ai_checked_at'];
            $columns = array_values(array_diff(array_keys($row), $skip));
            $list = implode(', ', array_map(static fn (string $c) => "`$c`", $columns));
            self::execute("INSERT INTO posts ($list) SELECT $list FROM posts WHERE id = ?", [$id]);
            $newId = (int) self::db()->lastInsertId();
            if (!empty($row['temporary'])) {
                self::execute('UPDATE posts SET expires_at = NOW() + INTERVAL 1 DAY WHERE id = ?', [$newId]);
            }
            self::execute('UPDATE post_media SET post_id = ? WHERE post_id = ?', [$newId, $id]);
            self::execute('UPDATE post_listings SET post_id = ? WHERE post_id = ?', [$newId, $id]);
            if (self::execute('INSERT INTO post_polls (post_id, ends_at) SELECT ?, ends_at + INTERVAL ? SECOND FROM post_polls WHERE post_id = ?', [$newId, max(0, $waited), $id]) > 0) {
                self::execute('UPDATE post_poll_options SET post_id = ? WHERE post_id = ?', [$newId, $id]);
            }
            self::execute('DELETE FROM posts WHERE id = ?', [$id]);

            if (!empty($row['song_id'])) {
                Song::incrementUses((int) $row['song_id']);
            }
            if (!empty($row['community_id'])) {
                self::execute('UPDATE communities SET posts_count = posts_count + 1 WHERE id = ?', [(int) $row['community_id']]);
            }
            Hashtag::sync($newId, (string) ($row['body'] ?? ''));
            self::execute('UPDATE users SET posts_count = posts_count + 1 WHERE id = ?', [(int) $row['user_id']]);
            if (!empty($row['shared_post_id'])) {
                self::incrementShares((int) $row['shared_post_id']);
            }
            return $newId;
        });
    }

    /** Archivos de una publicación tal como se guardaron. */
    public static function mediaRows(int $id): array
    {
        return self::fetchAll('SELECT * FROM post_media WHERE post_id = ? ORDER BY position', [$id]);
    }

    /** Suma un compartido (repost, externo o envío por chat). */
    public static function incrementShares(int $postId): void
    {
        if ($postId < 1) {
            return;
        }
        self::execute('UPDATE posts SET shares_count = shares_count + 1 WHERE id = ?', [$postId]);
    }

    /**
     * Edita texto y visibilidad. Con $songChanged también reemplaza la canción ($song null = quitarla);
     * $newSongUse indica que es una canción distinta de la anterior y suma un uso.
     */
    public static function update(int $postId, ?string $body, string $visibility, bool $songChanged = false, ?array $song = null, bool $newSongUse = false): void
    {
        Database::transaction(static function () use ($postId, $body, $visibility, $songChanged, $song, $newSongUse): void {
            self::execute(
                'UPDATE posts SET body = ?, visibility = ?, is_edited = 1, edited_at = NOW() WHERE id = ?',
                [$body, $visibility, $postId]
            );
            if ($songChanged) {
                self::execute('UPDATE posts SET song_id = ?, song_start = ? WHERE id = ?', [$song['id'] ?? null, $song['start'] ?? null, $postId]);
                if ($song !== null && $newSongUse) {
                    Song::incrementUses((int) $song['id']);
                }
            }
            Hashtag::sync($postId, (string) $body);
        });
    }

    /**
     * Quita fotos/videos propios de la publicación (solo para el autor). Devuelve las rutas a borrar del disco.
     *
     * @param list<int> $mediaIds
     * @return list<array{path:?string,poster:?string}>
     */
    public static function removeMedia(int $postId, array $mediaIds): array
    {
        $mediaIds = array_values(array_unique(array_filter(array_map('intval', $mediaIds), static fn (int $id): bool => $id > 0)));
        if ($mediaIds === []) {
            return [];
        }
        $marks = implode(',', array_fill(0, count($mediaIds), '?'));
        $rows = self::fetchAll(
            "SELECT id, path, poster_path FROM post_media WHERE post_id = ? AND id IN ($marks)",
            array_merge([$postId], $mediaIds)
        );
        if ($rows === []) {
            return [];
        }
        $ids = array_map(static fn (array $r): int => (int) $r['id'], $rows);
        $idMarks = implode(',', array_fill(0, count($ids), '?'));
        self::execute("DELETE FROM post_media WHERE post_id = ? AND id IN ($idMarks)", array_merge([$postId], $ids));
        self::renumberMedia($postId);
        return array_map(static fn (array $r): array => [
            'path' => $r['path'] ?? null,
            'poster' => $r['poster_path'] ?? null,
        ], $rows);
    }

    /**
     * Añade imágenes al final de la publicación (ya validadas por MediaUpload::storeAll).
     *
     * @param list<array{type:string,path:string,poster_path?:?string,mime_type?:?string,size_bytes?:?int,width?:?int,height?:?int,duration_seconds?:?int,filter?:?string,song_sync?:bool}> $media
     */
    public static function appendMedia(int $postId, array $media): void
    {
        if ($media === []) {
            return;
        }
        $position = (int) self::fetchValue('SELECT COALESCE(MAX(position), -1) FROM post_media WHERE post_id = ?', [$postId]) + 1;
        foreach (array_values($media) as $m) {
            self::execute(
                'INSERT INTO post_media (post_id, type, path, poster_path, mime_type, size_bytes, width, height, duration_seconds, filter, song_sync, position)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $postId,
                    $m['type'],
                    $m['path'],
                    $m['poster_path'] ?? null,
                    $m['mime_type'] ?? null,
                    $m['size_bytes'] ?? null,
                    $m['width'] ?? null,
                    $m['height'] ?? null,
                    $m['duration_seconds'] ?? null,
                    $m['filter'] ?? null,
                    !empty($m['song_sync']) ? 1 : 0,
                    $position++,
                ]
            );
        }
        self::execute('UPDATE posts SET is_edited = 1, edited_at = NOW() WHERE id = ?', [$postId]);
    }

    public static function renumberMedia(int $postId): void
    {
        $rows = self::fetchAll('SELECT id FROM post_media WHERE post_id = ? ORDER BY position, id', [$postId]);
        foreach ($rows as $i => $row) {
            self::execute('UPDATE post_media SET position = ? WHERE id = ?', [$i, (int) $row['id']]);
        }
    }

    public static function mediaCount(int $postId): int
    {
        return (int) self::fetchValue('SELECT COUNT(*) FROM post_media WHERE post_id = ?', [$postId]);
    }

    public static function hasVideoMedia(int $postId): bool
    {
        return (int) self::fetchValue("SELECT COUNT(*) FROM post_media WHERE post_id = ? AND type = 'video'", [$postId]) > 0;
    }

    /** El sonido original del video pasa a ser la canción de la publicación (desde el inicio) y cuenta como su primer uso. */
    public static function attachOriginalSound(int $postId, int $songId): void
    {
        self::execute('UPDATE posts SET song_id = ?, song_start = 0 WHERE id = ? AND song_id IS NULL', [$songId, $postId]);
        Song::incrementUses($songId);
    }

    /** Borra la publicación, ajusta contadores y elimina sus archivos del disco. */
    public static function delete(array $post): void
    {
        $postId = (int) $post['id'];
        $paths = [];
        foreach (self::fetchAll('SELECT path, poster_path FROM post_media WHERE post_id = ?', [$postId]) as $row) {
            $paths[] = $row['path'];
            $paths[] = $row['poster_path'];
        }

        // Una publicación oculta por moderación ya se descontó de los contadores al ocultarla.
        $counted = ($post['status'] ?? 'published') === 'published';
        Song::releaseOrigin($postId);

        Database::transaction(static function () use ($post, $postId, $counted): void {
            Hashtag::detachAll($postId);
            if (!empty($post['shared_post_id']) && ($post['status'] ?? '') !== 'scheduled') {
                self::execute('UPDATE posts SET shares_count = shares_count - (shares_count > 0) WHERE id = ?', [(int) $post['shared_post_id']]);
            }
            if ($counted && !empty($post['community_id'])) {
                self::execute('UPDATE communities SET posts_count = posts_count - (posts_count > 0) WHERE id = ?', [(int) $post['community_id']]);
            }
            if ($counted) {
                self::execute('UPDATE users SET posts_count = posts_count - (posts_count > 0) WHERE id = ?', [(int) $post['user_id']]);
            }
            self::execute('DELETE FROM posts WHERE id = ?', [$postId]);
        });

        foreach ($paths as $path) {
            MediaUpload::delete($path);
        }
        // Un evento vive con su publicación: al borrarla se borran el evento, sus respuestas y la portada.
        if (!empty($post['event_id'])) {
            \Trevix\Services\ImageUpload::delete(Event::delete((int) $post['event_id']));
        }
    }

    /** Destaca (o deja de destacar) una publicación. Devuelve true si cambió. */
    public static function setFeatured(int $postId, ?int $adminId): bool
    {
        return $adminId !== null
            ? self::execute("UPDATE posts SET featured_at = NOW(), featured_by = ? WHERE id = ? AND featured_at IS NULL AND status = 'published'", [$adminId, $postId]) > 0
            : self::execute('UPDATE posts SET featured_at = NULL, featured_by = NULL WHERE id = ? AND featured_at IS NOT NULL', [$postId]) > 0;
    }

    /**
     * Destacadas visibles para quien mira (arriba del inicio y sección Destacados de Explorar), sin las que marcó con
     * «No me importa».
     */
    public static function featured(int $viewerId, int $page = 1, int $limit = 3): array
    {
        return self::feed($viewerId, [
            'where'  => "p.featured_at IS NOT NULL AND p.visibility = 'public' AND (p.community_id IS NULL OR c.visibility = 'public')
                AND NOT EXISTS (SELECT 1 FROM post_not_interested ni WHERE ni.user_id = ? AND ni.post_id = p.id)",
            'params' => [$viewerId],
            'order'  => 'featured',
            'page'  => $page,
            'limit' => $limit,
        ]);
    }

    /**
     * Moderación: oculta (published → hidden) o restaura (hidden → published) una publicación.
     * Mientras está oculta no cuenta en las publicaciones de su autor ni de su comunidad.
     */
    public static function setModerationStatus(array $post, string $status): bool
    {
        $from = $status === 'hidden' ? 'published' : 'hidden';
        $delta = $status === 'hidden' ? '- (posts_count > 0)' : '+ 1';
        return Database::transaction(static function () use ($post, $status, $from, $delta): bool {
            $changed = self::execute('UPDATE posts SET status = ? WHERE id = ? AND status = ?', [$status, (int) $post['id'], $from]);
            if ($changed === 0) {
                return false;
            }
            self::execute("UPDATE users SET posts_count = posts_count $delta WHERE id = ?", [(int) $post['user_id']]);
            if (!empty($post['community_id'])) {
                self::execute("UPDATE communities SET posts_count = posts_count $delta WHERE id = ?", [(int) $post['community_id']]);
            }
            return true;
        });
    }

    /** Moderación: marca o quita +18 / contenido explícito en una publicación. */
    public static function setAdultFlag(int $postId, bool $on, string $label = 'adult'): bool
    {
        $label = $label === 'explicit' ? 'explicit' : 'adult';
        if (!$on) {
            return self::execute(
                'UPDATE posts SET is_adult = 0, adult_source = NULL, adult_label = NULL WHERE id = ? AND status <> \'removed\'',
                [$postId]
            ) > 0;
        }
        return self::execute(
            'UPDATE posts SET is_adult = 1, adult_source = \'moderator\', adult_label = ? WHERE id = ? AND status <> \'removed\'',
            [$label, $postId]
        ) > 0;
    }

    /** @param array<string, mixed> $r */
    private static function resolveAdultLabel(array $r): ?string
    {
        if (empty($r['is_adult']) && empty($r['author_is_adult'])) {
            return null;
        }
        $label = (string) ($r['adult_label'] ?? '');
        if ($label === 'explicit' || $label === 'adult') {
            return $label;
        }
        $author = (string) ($r['author_adult_label'] ?? '');
        if ($author === 'explicit' || $author === 'adult') {
            return $author;
        }
        return 'adult';
    }

    /**
     * Listado del panel: publicaciones por estado, texto o autor (@usuario), de la más reciente a la más antigua.
     * @return array{posts: list<array>, hasMore: bool}
     */
    public static function adminList(string $term, ?string $status, int $page, int $limit): array
    {
        $where = ["p.status NOT IN ('removed', 'scheduled')"];
        $params = [];
        $term = trim($term);
        if (str_starts_with($term, '@')) {
            $where[] = 'u.username = ?';
            $params[] = mb_strtolower(substr($term, 1));
        } elseif ($term !== '') {
            $where[] = 'p.body LIKE ?';
            $params[] = '%' . self::likeEscape($term) . '%';
        }
        if ($status === 'featured') {
            $where[] = "p.featured_at IS NOT NULL AND p.status = 'published'";
        } elseif ($status !== null) {
            $where[] = 'p.status = ?';
            $params[] = $status;
        }
        $limit = max(1, min(100, $limit));
        $page = max(1, $page);
        $rows = self::fetchAll(
            "SELECT p.id, p.user_id, p.community_id, p.shared_post_id, p.format, p.body, p.visibility, p.status, p.created_at,
                    p.likes_count, p.comments_count, p.gif_url, p.gif_kind, p.featured_at,
                    u.username, u.display_name, u.avatar_path, u.role AS author_role,
                    c.name AS community_name, c.slug AS community_slug, c.visibility AS community_visibility,
                    (SELECT COUNT(*) FROM post_media pm WHERE pm.post_id = p.id) AS media_count,
                    (SELECT COUNT(*) FROM reports r WHERE r.target_type = 'post' AND r.target_id = p.id AND r.status IN ('open', 'reviewing')) AS open_reports
             FROM posts p JOIN users u ON u.id = p.user_id LEFT JOIN communities c ON c.id = p.community_id
             WHERE " . implode(' AND ', $where) . '
             ORDER BY p.id DESC LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit),
            $params
        );
        return ['posts' => array_slice($rows, 0, $limit), 'hasMore' => count($rows) > $limit];
    }

    /** Rutas de todos los adjuntos de un usuario (para limpiar el disco al eliminar la cuenta). */
    public static function mediaPathsByUser(int $userId): array
    {
        $paths = [];
        foreach (self::fetchAll('SELECT pm.path, pm.poster_path FROM post_media pm JOIN posts p ON p.id = pm.post_id WHERE p.user_id = ?', [$userId]) as $row) {
            $paths[] = $row['path'];
            if ($row['poster_path'] !== null) {
                $paths[] = $row['poster_path'];
            }
        }
        return $paths;
    }

    /**
     * Antes de borrar una cuenta: descuenta de los contadores ajenos todo lo que se eliminará en cascada
     * (hashtags, compartidos, me gusta, guardados, comentarios y respuestas).
     */
    public static function releaseCountersForUser(int $userId): void
    {
        foreach (['likes' => 'likes_count', 'saved_posts' => 'saves_count'] as $table => $column) {
            self::execute(
                "UPDATE posts t JOIN (SELECT post_id AS id, COUNT(*) AS n FROM $table WHERE user_id = ? GROUP BY post_id) x ON x.id = t.id
                 SET t.$column = GREATEST(CAST(t.$column AS SIGNED) - x.n, 0)",
                [$userId]
            );
        }
        self::execute(
            'UPDATE posts t JOIN (
                SELECT c.post_id AS id, COUNT(*) AS n FROM comments c
                LEFT JOIN comments parent ON parent.id = c.parent_id
                WHERE c.user_id = ? OR parent.user_id = ? GROUP BY c.post_id
             ) x ON x.id = t.id
             SET t.comments_count = GREATEST(CAST(t.comments_count AS SIGNED) - x.n, 0)',
            [$userId, $userId]
        );
        self::execute(
            'UPDATE comments t JOIN (
                SELECT parent_id AS id, COUNT(*) AS n FROM comments WHERE user_id = ? AND parent_id IS NOT NULL GROUP BY parent_id
             ) x ON x.id = t.id
             SET t.replies_count = GREATEST(CAST(t.replies_count AS SIGNED) - x.n, 0)',
            [$userId]
        );
        self::execute(
            'UPDATE hashtags h JOIN (
                SELECT ph.hashtag_id, COUNT(*) AS n FROM post_hashtags ph JOIN posts p ON p.id = ph.post_id
                WHERE p.user_id = ? GROUP BY ph.hashtag_id
             ) x ON x.hashtag_id = h.id
             SET h.posts_count = GREATEST(CAST(h.posts_count AS SIGNED) - x.n, 0)',
            [$userId]
        );
        self::execute(
            'UPDATE posts t JOIN (
                SELECT shared_post_id AS id, COUNT(*) AS n FROM posts WHERE user_id = ? AND shared_post_id IS NOT NULL GROUP BY shared_post_id
             ) x ON x.id = t.id
             SET t.shares_count = GREATEST(CAST(t.shares_count AS SIGNED) - x.n, 0)',
            [$userId]
        );
    }

    /**
     * Publicaciones públicas de una cuenta para el portal corporativo (sin sesión; excluye +18 y comunidades).
     *
     * @return array{posts: list<array>, hasMore: bool}
     */
    public static function publicMarketingByUser(int $authorId, int $page, int $limit, ?string $bodySearch = null): array
    {
        $limit = max(1, min(30, $limit));
        $page = max(1, $page);
        $viewerId = 0;
        $sql = self::SELECT . " WHERE p.user_id = ? AND p.status = 'published' AND p.visibility = 'public'
            AND p.community_id IS NULL AND p.is_adult = 0 AND u.status = 'active'";
        $params = array_merge(array_fill(0, 4, $viewerId), [$authorId]);
        if ($bodySearch !== null && $bodySearch !== '') {
            $sql .= ' AND LOWER(p.body) LIKE LOWER(?)';
            $params[] = '%' . $bodySearch . '%';
        }
        $sql .= ' ORDER BY p.created_at DESC, p.id DESC LIMIT ' . ($limit + 1) . ' OFFSET ' . (($page - 1) * $limit);
        $rows = self::fetchAll($sql, $params);
        $hasMore = count($rows) > $limit;
        $rows = array_slice($rows, 0, $limit);
        return ['posts' => self::hydrate($rows, $viewerId), 'hasMore' => $hasMore];
    }
}
