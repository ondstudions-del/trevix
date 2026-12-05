<?php
declare(strict_types=1);

namespace Trevix\Controllers;

use Trevix\Core\Database;

/** robots.txt y sitemap.xml de treviix.app (contenido público indexable). */
final class SeoController extends Controller
{
    public function robots(): never
    {
        $host = rtrim(absolute_url(''), '/');
        header('Content-Type: text/plain; charset=utf-8');
        header('Cache-Control: public, max-age=3600');
        echo "User-agent: *\n";
        echo "Allow: /\n";
        echo "Allow: /post.php\n";
        echo "Allow: /profile.php\n";
        echo "Allow: /community.php\n";
        echo "Allow: /music.php\n";
        echo "Allow: /g.php\n";
        echo "Disallow: /api/\n";
        echo "Disallow: /admin/\n";
        echo "Disallow: /admin\n";
        echo "Disallow: /messages.php\n";
        echo "Disallow: /settings.php\n";
        echo "Disallow: /login.php\n";
        echo "Disallow: /register.php\n";
        echo "Disallow: /_migrate_\n";
        echo 'Sitemap: ' . $host . "/sitemap.xml\n";
        exit;
    }

    public function sitemap(): never
    {
        header('Content-Type: application/xml; charset=utf-8');
        header('Cache-Control: public, max-age=3600');

        $urls = [];
        $urls[] = ['loc' => absolute_url(''), 'changefreq' => 'daily', 'priority' => '1.0'];

        $pdo = Database::connection();

        // Perfiles públicos activos
        $profiles = $pdo->query(
            "SELECT username, updated_at FROM users
             WHERE status = 'active' AND is_private = 0
             ORDER BY id DESC LIMIT 2000"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($profiles as $u) {
            $urls[] = [
                'loc' => absolute_url('profile.php', ['u' => $u['username']]),
                'lastmod' => self::day($u['updated_at'] ?? null),
                'changefreq' => 'weekly',
                'priority' => '0.7',
            ];
        }

        // Publicaciones y reels públicos (cuentas públicas, no adultos)
        $posts = $pdo->query(
            "SELECT p.id, p.created_at FROM posts p
             JOIN users u ON u.id = p.user_id
             WHERE p.status = 'published' AND p.visibility = 'public'
               AND COALESCE(p.is_adult, 0) = 0
               AND u.status = 'active' AND u.is_private = 0
               AND p.community_id IS NULL
             ORDER BY p.id DESC LIMIT 3000"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($posts as $p) {
            $urls[] = [
                'loc' => absolute_url('post.php', ['id' => (int) $p['id']]),
                'lastmod' => self::day($p['created_at'] ?? null),
                'changefreq' => 'weekly',
                'priority' => '0.8',
            ];
        }

        // Comunidades públicas
        $communities = $pdo->query(
            "SELECT slug, updated_at FROM communities
             WHERE status = 'active' AND visibility = 'public'
             ORDER BY id DESC LIMIT 1000"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($communities as $c) {
            $urls[] = [
                'loc' => absolute_url('community.php', ['c' => $c['slug']]),
                'lastmod' => self::day($c['updated_at'] ?? null),
                'changefreq' => 'weekly',
                'priority' => '0.6',
            ];
        }

        // Canciones publicadas elegibles para biblioteca
        $songs = $pdo->query(
            "SELECT id, published_at, updated_at FROM songs
             WHERE status = 'published' AND library_hidden = 0
               AND (source <> 'original'
                    OR (cover_custom = 1 AND TRIM(COALESCE(cover_path, '')) <> ''
                        AND TRIM(COALESCE(title, '')) <> ''
                        AND LOWER(TRIM(title)) NOT IN ('sonido original', 'original sound')))
             ORDER BY id DESC LIMIT 2000"
        )->fetchAll(\PDO::FETCH_ASSOC);
        foreach ($songs as $s) {
            $urls[] = [
                'loc' => absolute_url('music.php', ['id' => (int) $s['id']]),
                'lastmod' => self::day($s['updated_at'] ?? $s['published_at'] ?? null),
                'changefreq' => 'monthly',
                'priority' => '0.5',
            ];
        }

        echo '<?xml version="1.0" encoding="UTF-8"?>', "\n";
        echo '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">', "\n";
        foreach ($urls as $u) {
            echo "  <url>\n";
            echo '    <loc>', htmlspecialchars($u['loc'], ENT_XML1), "</loc>\n";
            if (!empty($u['lastmod'])) {
                echo '    <lastmod>', $u['lastmod'], "</lastmod>\n";
            }
            if (!empty($u['changefreq'])) {
                echo '    <changefreq>', $u['changefreq'], "</changefreq>\n";
            }
            if (!empty($u['priority'])) {
                echo '    <priority>', $u['priority'], "</priority>\n";
            }
            echo "  </url>\n";
        }
        echo "</urlset>\n";
        exit;
    }

    private static function day(?string $datetime): string
    {
        if ($datetime === null || $datetime === '') {
            return '';
        }
        $ts = strtotime($datetime);
        return $ts ? gmdate('Y-m-d', $ts) : '';
    }
}