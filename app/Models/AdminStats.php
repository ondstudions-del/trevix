<?php
declare(strict_types=1);

namespace Trevix\Models;

final class AdminStats extends Model
{
    private const CACHE = '/storage/cache/admin-overview.json';
    private const TTL = 60;

    /**
     * @return array{users:int, posts:int, active_users:int, open_reports:int, suspended_users:int,
     *               hidden_posts:int, communities:int, reports_today:int, pending_songs:int, untitled_songs:int, published_songs:int}
     */
    public static function overview(): array
    {
        $cached = self::readCache();
        if ($cached !== null) {
            return $cached;
        }

        $rows = self::fetchAll(<<<'SQL'
SELECT
  (SELECT COUNT(*) FROM users WHERE status <> 'deleted') AS users,
  (SELECT COUNT(*) FROM posts WHERE status = 'published') AS posts,
  (SELECT COUNT(*) FROM users WHERE last_seen_at >= (NOW() - INTERVAL 1 DAY)) AS active_users,
  (SELECT COUNT(DISTINCT target_type, target_id) FROM reports WHERE status IN ('open', 'reviewing')) AS open_reports,
  (SELECT COUNT(*) FROM users WHERE status = 'suspended') AS suspended_users,
  (SELECT COUNT(*) FROM posts WHERE status = 'hidden') AS hidden_posts,
  (SELECT COUNT(*) FROM communities WHERE status <> 'deleted') AS communities,
  (SELECT COUNT(*) FROM reports WHERE created_at >= (NOW() - INTERVAL 1 DAY)) AS reports_today,
  (SELECT COUNT(*) FROM songs WHERE status = 'pending') AS pending_songs,
  (SELECT COUNT(*) FROM songs s WHERE s.source = 'original' AND s.status IN ('published', 'withdrawn')
    AND (TRIM(COALESCE(s.title, '')) = '' OR LOWER(TRIM(s.title)) IN ('sonido original', 'original sound'))) AS untitled_songs,
  (SELECT COUNT(*) FROM songs WHERE status = 'published') AS published_songs
SQL
        );
        $row = $rows[0] ?? [];

        $stats = [
            'users'           => (int) ($row['users'] ?? 0),
            'posts'           => (int) ($row['posts'] ?? 0),
            'active_users'    => (int) ($row['active_users'] ?? 0),
            'open_reports'    => (int) ($row['open_reports'] ?? 0),
            'suspended_users' => (int) ($row['suspended_users'] ?? 0),
            'hidden_posts'    => (int) ($row['hidden_posts'] ?? 0),
            'communities'     => (int) ($row['communities'] ?? 0),
            'reports_today'   => (int) ($row['reports_today'] ?? 0),
            'pending_songs'   => (int) ($row['pending_songs'] ?? 0),
            'untitled_songs'  => (int) ($row['untitled_songs'] ?? 0),
            'published_songs' => (int) ($row['published_songs'] ?? 0),
        ];

        self::writeCache($stats);

        return $stats;
    }

    public static function forgetCache(): void
    {
        @unlink(BASE_PATH . self::CACHE);
    }

    /** @return array<string,int>|null */
    private static function readCache(): ?array
    {
        $file = BASE_PATH . self::CACHE;
        if (!is_file($file)) {
            return null;
        }
        $raw = @file_get_contents($file);
        if (!is_string($raw) || $raw === '') {
            return null;
        }
        $data = json_decode($raw, true);
        if (!is_array($data) || !isset($data['at'], $data['stats']) || !is_array($data['stats'])) {
            return null;
        }
        if ((time() - (int) $data['at']) >= self::TTL) {
            return null;
        }
        $out = [];
        foreach ($data['stats'] as $key => $value) {
            $out[(string) $key] = (int) $value;
        }

        return $out;
    }

    /** @param array<string,int> $stats */
    private static function writeCache(array $stats): void
    {
        $file = BASE_PATH . self::CACHE;
        $dir = dirname($file);
        if (!is_dir($dir) && !@mkdir($dir, 0755, true)) {
            return;
        }
        $payload = json_encode(['at' => time(), 'stats' => $stats], JSON_UNESCAPED_UNICODE);
        if ($payload === false) {
            return;
        }
        $tmp = $file . '.' . bin2hex(random_bytes(4));
        if (@file_put_contents($tmp, $payload) !== false) {
            @rename($tmp, $file);
        }
    }
}