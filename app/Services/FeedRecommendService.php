<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Controllers\FeedController;
use Trevix\Models\Community;
use Trevix\Models\Post;

/**
 * Publicaciones recomendadas para el feed (comunidades del usuario, intereses y novedad).
 */
final class FeedRecommendService
{
    /** @return list<array> */
    public static function posts(int $viewerId, int $limit = 12): array
    {
        if ($viewerId < 1) {
            return [];
        }
        $limit = max(1, min(20, $limit));
        $memberIds = Community::activeCommunityIdsForUser($viewerId);
        $affinity = InterestService::affinitySql($viewerId);
        $memberBoost = $memberIds !== []
            ? ' OR p.community_id IN (' . implode(',', array_map('intval', $memberIds)) . ')'
            : '';
        $seenPenalty = "AND NOT EXISTS (
            SELECT 1 FROM post_views pv WHERE pv.post_id = p.id AND pv.user_id = $viewerId AND pv.watched_seconds >= 8
        )";
        $where = "p.created_at > NOW() - INTERVAL 14 DAY
            AND p.community_id IS NOT NULL
            AND ($affinity > 2$memberBoost)
            $seenPenalty";
        $result = Post::feed($viewerId, [
            'where'  => $where,
            'order'  => 'custom',
            'orderBy'=> '(' . InterestService::factorSql($viewerId) . ') DESC, p.id DESC',
            'page'   => 1,
            'limit'  => $limit,
        ]);
        return $result['posts'];
    }
}