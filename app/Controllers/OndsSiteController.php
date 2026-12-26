<?php
declare(strict_types=1);

namespace Trevix\Controllers;

use Trevix\Core\Config;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Services\OndsSiteService;

/** Portal oficial OOODAAA en ond-s.com: empresa creadora de TREVIX. */
final class OndsSiteController extends Controller
{
    public function index(): void
    {
        $page = max(1, (int) Request::query('page', '1'));
        $stats = OndsSiteService::recordVisit();
        $brand = OndsSiteService::brandUser();
        $news = OndsSiteService::newsPosts($page);
        $byperon = OndsSiteService::byperonPosts(1, 8);
        $cfg = OndsSiteService::config();
        $canonical = $cfg['canonical'] . ($page > 1 ? '/?page=' . $page : '/');
        $desc = 'OOODAAA crea TREVIX: red social para conectar, compartir y descubrir. Novedades, ByPeron 4.0+, acceso anticipado Android e iOS.';

        $this->render('pages/onds-site', [
            'title'            => 'OOODAAA · Creadores de TREVIX',
            'description'      => $desc,
            'canonical'        => $canonical,
            'stats'            => $stats,
            'brand'            => $brand,
            'news'             => $news,
            'byperon'          => $byperon,
            'page'             => $page,
            'cfg'              => $cfg,
            'early_access_url' => OndsSiteService::earlyAccessUrl(),
            'legal'            => Config::get('app.legal', []),
        ], 'layouts/onds');
    }

    public function sitemap(): never
    {
        $cfg = OndsSiteService::config();
        $news = OndsSiteService::newsPosts(1);
        header('Content-Type: application/xml; charset=utf-8');
        header('X-Robots-Tag: noindex');
        header('Cache-Control: public, max-age=3600');

        $home = htmlspecialchars($cfg['canonical'] . '/', ENT_XML1);
        $xsl = '/trevix/assets/xsl/onds-sitemap.xsl';

        echo '<?xml version="1.0" encoding="UTF-8"?>', "\n";
        echo '<?xml-stylesheet type="text/xsl" href="', $xsl, '"?>', "\n";
        echo '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">', "\n";
        echo "  <url>\n    <loc>{$home}</loc>\n    <changefreq>daily</changefreq>\n    <priority>1.0</priority>\n  </url>\n";

        foreach ($news['posts'] as $p) {
            $loc = htmlspecialchars(OndsSiteService::trevixPostUrl((int) $p['id']), ENT_XML1);
            $ts = strtotime((string) $p['created_at']);
            $lastmod = $ts ? gmdate('Y-m-d', $ts) : '';
            echo "  <url>\n    <loc>{$loc}</loc>\n";
            if ($lastmod !== '') {
                echo "    <lastmod>{$lastmod}</lastmod>\n";
            }
            echo "    <changefreq>weekly</changefreq>\n  </url>\n";
        }
        echo "</urlset>\n";
        exit;
    }

    public function robots(): never
    {
        $cfg = OndsSiteService::config();
        header('Content-Type: text/plain; charset=utf-8');
        echo "User-agent: *\n";
        echo "Allow: /\n";
        echo 'Sitemap: ' . $cfg['canonical'] . "/onds-sitemap.xml\n";
        exit;
    }
}