<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\Config;
use Trevix\Models\OndsSiteStats;
use Trevix\Models\Post;
use Trevix\Models\User;

/** Portal oficial OOODAAA: novedades de @onds, SEO y estadísticas de visitas. */
final class OndsSiteService
{
    public static function config(): array
    {
        $c = (array) Config::get('app.onds_site', []);
        return [
            'username'          => mb_strtolower((string) ($c['brand_username'] ?? 'onds')),
            'canonical'         => rtrim((string) ($c['canonical_host'] ?? 'https://ond-s.com'), '/'),
            'trevix_app'        => rtrim((string) ($c['trevix_app_url'] ?? 'https://treviix.app'), '/'),
            'assets_base'       => rtrim((string) ($c['assets_base'] ?? 'https://treviix.app'), '/'),
            'posts_per_page'    => max(6, min(24, (int) ($c['posts_per_page'] ?? 12))),
            'byperon_label'     => (string) ($c['byperon_label'] ?? 'ByPeron'),
            'byperon_search'    => (string) ($c['byperon_search'] ?? 'ByPeron'),
            'byperon_intro'     => array_values(array_filter((array) ($c['byperon_intro'] ?? []), static fn ($p) => is_string($p) && trim($p) !== '')),
        ];
    }

    public static function brandUser(): ?array
    {
        return User::findByUsername(self::config()['username']);
    }

    public static function recordVisit(): array
    {
        $cookie = $_COOKIE['onds_vid'] ?? '';
        if (!is_string($cookie) || !preg_match('/^[a-f0-9]{32,64}$/i', $cookie)) {
            $cookie = bin2hex(random_bytes(16));
            $secure = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
            setcookie('onds_vid', $cookie, [
                'expires'  => time() + 86400 * 400,
                'path'     => '/',
                'secure'   => $secure,
                'httponly' => true,
                'samesite' => 'Lax',
            ]);
        }
        $ip = (string) ($_SERVER['REMOTE_ADDR'] ?? '0');
        $ua = substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 200);
        return OndsSiteStats::recordVisit($cookie . '|' . hash('sha256', $ip . '|' . $ua));
    }

    /** @return array{posts: list<array>, hasMore: bool} */
    public static function newsPosts(int $page): array
    {
        $user = self::brandUser();
        if ($user === null) {
            return ['posts' => [], 'hasMore' => false];
        }
        return Post::publicMarketingByUser((int) $user['id'], $page, self::config()['posts_per_page'], null);
    }

    /** @return array{posts: list<array>, hasMore: bool} */
    public static function byperonPosts(int $page, int $limit = 6): array
    {
        $user = self::brandUser();
        if ($user === null) {
            return ['posts' => [], 'hasMore' => false];
        }
        $cfg = self::config();
        return Post::publicMarketingByUser((int) $user['id'], $page, $limit, $cfg['byperon_search']);
    }

    /** Formulario público de acceso anticipado (no la URL de testers de Play Console). */
    public static function earlyAccessUrl(): string
    {
        $base = rtrim(self::config()['trevix_app'], '/');
        $path = ltrim((string) Config::get('app.onds_site.early_access_path', 'early-access.php'), '/');

        return $base . '/' . $path;
    }

    public static function trevixPostUrl(int $postId): string
    {
        return self::config()['trevix_app'] . '/post.php?id=' . $postId;
    }

    public static function trevixProfileUrl(): string
    {
        $u = self::config()['username'];
        return self::config()['trevix_app'] . '/profile.php?u=' . rawurlencode($u);
    }
}