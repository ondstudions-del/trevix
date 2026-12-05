<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Community;
use Trevix\Models\Topic;
use Trevix\Models\UserProfile;

/**
 * Recomendación de comunidades: cerca, intereses, populares y nuevas (sin consultas pesadas en cada scroll).
 */
final class CommunityRecommendService
{
    private const NOT_BLOCKED = 'NOT EXISTS (SELECT 1 FROM blocks b
        WHERE (b.blocker_id = ? AND b.blocked_id = c.owner_id) OR (b.blocker_id = c.owner_id AND b.blocked_id = ?))';

    /** @return array{near: list<array>, recommended: list<array>, popular: list<array>, recent: list<array>, interests: list<array>} */
    public static function hubs(int $viewerId): array
    {
        return [
            'near'        => self::near($viewerId, 8),
            'recommended' => self::recommended($viewerId, 8),
            'popular'     => self::popular($viewerId, 8),
            'recent'      => self::recent($viewerId, 8),
            'interests'   => self::byInterests($viewerId, 8),
        ];
    }

    /** @return list<array> */
    public static function near(int $viewerId, int $limit): array
    {
        $limit = max(1, min(12, $limit));
        $keys = UserProfile::keysFor($viewerId);
        $city = $keys['city_key'];
        if ($city !== null) {
            $rows = Community::fetchHub(
                "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
                 AND (c.location_city = ? OR c.location LIKE ?)
                 AND " . self::NOT_BLOCKED,
                [$city, '%' . $city . '%', $viewerId, $viewerId],
                'c.members_count DESC, c.posts_count DESC',
                $limit,
                $viewerId
            );
            if ($rows !== []) {
                return $rows;
            }
        }
        $profile = UserProfile::forUser($viewerId);
        $manual = trim((string) ($profile['city'] ?? ''));
        if ($manual === '') {
            return [];
        }
        $like = '%' . str_replace(['%', '_'], ['\\%', '\\_'], $manual) . '%';
        return Community::fetchHub(
            "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
             AND (c.location LIKE ? OR c.location_city LIKE ?)
             AND " . self::NOT_BLOCKED,
            [$like, $like, $viewerId, $viewerId],
            'c.members_count DESC',
            $limit,
            $viewerId
        );
    }

    /** @return list<array> */
    public static function recommended(int $viewerId, int $limit): array
    {
        $limit = max(1, min(12, $limit));
        $ids = Community::activeCommunityIdsForUser($viewerId);
        if ($ids !== []) {
            $marks = implode(',', array_fill(0, count($ids), '?'));
            $cats = Community::distinctCategories($ids);
            if ($cats !== []) {
                $catMarks = implode(',', array_fill(0, count($cats), '?'));
                return Community::fetchHub(
                    "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
                     AND c.category IN ($catMarks)
                     AND c.id NOT IN ($marks)
                     AND NOT EXISTS (SELECT 1 FROM community_members m WHERE m.community_id = c.id AND m.user_id = ? AND m.status = 'active')
                     AND " . self::NOT_BLOCKED,
                    array_merge($cats, $ids, [$viewerId], [$viewerId, $viewerId]),
                    'c.posts_count DESC, c.members_count DESC',
                    $limit,
                    $viewerId
                );
            }
        }
        return self::popular($viewerId, $limit);
    }

    /** @return list<array> */
    public static function popular(int $viewerId, int $limit): array
    {
        return Community::fetchHub(
            "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
             AND NOT EXISTS (SELECT 1 FROM community_members m WHERE m.community_id = c.id AND m.user_id = ? AND m.status = 'active')
             AND " . self::NOT_BLOCKED,
            [$viewerId, $viewerId, $viewerId],
            'c.members_count DESC, c.posts_count DESC',
            max(1, min(12, $limit)),
            $viewerId
        );
    }

    /** @return list<array> */
    public static function recent(int $viewerId, int $limit): array
    {
        return Community::fetchHub(
            "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
             AND NOT EXISTS (SELECT 1 FROM community_members m WHERE m.community_id = c.id AND m.user_id = ? AND m.status = 'active')
             AND " . self::NOT_BLOCKED,
            [$viewerId, $viewerId, $viewerId],
            'c.created_at DESC',
            max(1, min(12, $limit)),
            $viewerId
        );
    }

    /** @return list<array> */
    public static function byInterests(int $viewerId, int $limit): array
    {
        $rows = Community::fetchHub(
            "c.status = 'active' AND c.visibility = 'public' AND COALESCE(c.hidden, 0) = 0
             AND c.kind = 'club'
             AND NOT EXISTS (SELECT 1 FROM community_members m WHERE m.community_id = c.id AND m.user_id = ? AND m.status = 'active')
             AND " . self::NOT_BLOCKED,
            [$viewerId, $viewerId, $viewerId],
            'c.posts_count DESC, c.members_count DESC',
            max(1, min(12, $limit)),
            $viewerId
        );
        return $rows;
    }
}