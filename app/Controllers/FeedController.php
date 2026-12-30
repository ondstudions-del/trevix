<?php
declare(strict_types=1);

namespace Trevix\Controllers;

use Trevix\Core\Auth;
use Trevix\Core\Config;
use Trevix\Core\Request;
use Trevix\Core\Response;
use Trevix\Data\DemoData;
use Trevix\Middleware\Authenticate;
use Trevix\Models\Post;
use Trevix\Models\Story;
use Trevix\Services\AdService;
use Trevix\Services\ForYouService;
use Trevix\Services\InterestService;
use Trevix\Services\TasteService;

final class FeedController extends Controller
{
    public const FEEDS = [
        'foryou'    => 'Para ti',
        'following' => 'Siguiendo',
        'friends'   => 'Amigos',
        'trending'  => 'Tendencias',
    ];

    private const END_TEXT = 'Ya viste todas las publicaciones de esta pestaña.';

    /** Días que abarca el orden por intereses de «Para ti»; lo anterior sigue después, del más reciente al más antiguo. */
    private const FOR_YOU_DAYS = 120;

    public function index(): void
    {
        Authenticate::handle();

        $feed = Request::queryIn('feed', array_keys(self::FEEDS), 'foryou');
        $preview = $this->isPreview();

        // ?newer=ID: cuántas publicaciones nuevas hay arriba (aviso «nuevas publicaciones» de feed-refresh.js).
        $newer = (int) Request::query('newer');
        if ($newer > 0) {
            $uid = (int) Auth::id();
            $q = self::tabQuery($feed, $uid);
            Response::json(['ok' => true, 'count' => $uid > 0 && $feed !== 'trending' ? Post::countNewer($uid, $q, $newer) : 0]);
        }

        if ($preview) {
            $list = [
                'posts'   => array_values(array_filter(DemoData::posts(), static fn (array $p) => in_array($feed, $p['feeds'], true))),
                'nextUrl' => null,
            ];
        } else {
            $uid = (int) $this->viewer()['id'];
            $result = self::page(
                $feed,
                $uid,
                $this->paging(),
                Request::query('more') === '1',
                max(0, (int) Request::query('seed')),
                Request::query('refresh') === '1',
            );
            $list = $this->listData($result, 'feed.php', ['feed' => $feed === 'foryou' ? null : $feed]) + [
                'suggested' => $result['suggested'],
                'ad'        => $result['posts'] !== [] ? AdService::deliver($uid, 'feed') : null,
            ];
        }

        if ($this->isPartial()) {
            $this->renderList($list, self::END_TEXT);
        }

        $this->render('pages/feed', [
            'title'     => t('Inicio') . ' · TREVIX',
            'activeNav' => 'home',
            'feed'      => $feed,
            'feeds'     => self::FEEDS,
            'list'      => $list,
            'endText'   => t(self::END_TEXT),
            'stories'   => $preview ? DemoData::stories() : Story::tray((int) $this->viewer()['id']),
            'livesByHost' => $preview
                ? []
                : \Trevix\Models\LiveSession::activeLivesByHost((int) ($this->viewer()['id'] ?? 0)),
            'aside'     => $this->asideData(),
        ]);
    }

    /** Filtro de la pestaña más «No me interesa» (mismo criterio que una página del feed). */
    public static function tabQuery(string $feed, int $uid): array
    {
        return self::withoutNotInterested(self::query($feed, $uid), $uid);
    }

    /** Filtro de Post::feed de cada pestaña del inicio (también lo usa la API). */
    public static function query(string $feed, int $uid): array
    {
        return match ($feed) {
            // Siguiendo: cuentas que sigues y comunidades de las que eres miembro.
            'following' => [
                'where'  => "p.user_id = ? OR EXISTS (SELECT 1 FROM follows fw WHERE fw.follower_id = ? AND fw.following_id = p.user_id)
                             OR EXISTS (SELECT 1 FROM community_members fcm
                                 WHERE fcm.community_id = p.community_id AND fcm.user_id = ? AND fcm.status = 'active')",
                'params' => [$uid, $uid, $uid],
            ],
            // Amigos: seguimiento mutuo.
            'friends'   => [
                'where'  => 'EXISTS (SELECT 1 FROM follows fa WHERE fa.follower_id = ? AND fa.following_id = p.user_id)
                             AND EXISTS (SELECT 1 FROM follows fb WHERE fb.follower_id = p.user_id AND fb.following_id = ?)',
                'params' => [$uid, $uid],
            ],
            'trending'  => [
                'where' => "p.visibility = 'public' AND (p.community_id IS NULL OR c.visibility = 'public')
                            AND p.created_at > (NOW() - INTERVAL 7 DAY)
                            AND (p.likes_count + p.comments_count + p.shares_count + p.saves_count) > 0",
                'order' => 'score',
            ],
            // Para ti: lo visible de los últimos FOR_YOU_DAYS días, ordenado por gustos y calidad (ForYouService).
            default     => [
                'where'  => 'p.created_at > (NOW() - INTERVAL ' . self::FOR_YOU_DAYS . ' DAY)',
            ],
        };
    }

    /** Horas en las que lo que publica la persona va primero en su «Para ti». */
    private const OWN_FIRST_HOURS = 6;

    /**
     * Una página del inicio (web y API). Cuando se terminan las publicaciones de la pestaña, el feed sigue con
     * «Sugerencias para ti» (more=1): todo lo demás que la persona puede ver, del más reciente al más antiguo.
     * En «Para ti» lo que sigue son las publicaciones más antiguas, sin el título de sugerencias.
     * «Para ti» pagina por página con una semilla ($seed; 0 = nueva) que viaja en next.
     *
     * @return array{posts: list<array>, next: ?array, suggested: bool} suggested = primera página de sugerencias
     */
    public static function page(string $feed, int $uid, array $paging, bool $more, int $seed = 0, bool $refresh = false): array
    {
        \Trevix\Services\ScheduledPostService::later();
        if ($more) {
            $base = self::query($feed, $uid);
            $rest = self::withoutNotInterested(['where' => 'NOT (' . $base['where'] . ')', 'params' => $base['params'] ?? []], $uid);
            $result = Post::feed($uid, $rest + $paging);
            return [
                'posts'     => $result['posts'],
                'next'      => $result['next'] !== null ? $result['next'] + ['more' => 1] : null,
                'suggested' => $feed !== 'foryou' && (int) ($paging['before'] ?? 0) === 0,
            ];
        }
        $query = self::withoutNotInterested(self::query($feed, $uid), $uid);
        if ($feed === 'foryou') {
            $first = (int) ($paging['page'] ?? 1) <= 1;
            if ($refresh) {
                $seed = random_int(1, 999999);
            } else {
                $seed = $seed > 0 ? max(1, $seed % 1000000) : random_int(1, 999999);
            }
            $featured = $first && (int) ($paging['before'] ?? 0) === 0
                ? Post::featured($uid, 1, (int) Config::get('app.limits.featured_on_feed', 3))['posts']
                : [];
            // La app envía refresh=1 también al abrir el feed; la predicción solo se rehace una vez al día.
            if ($first) {
                TasteService::refreshLater($uid);
            }
            $hidden = array_map('intval', array_column($featured, 'id'));
            try {
                $ranked = ForYouService::page($uid, $query, $paging, $seed, $hidden);
            } catch (\Throwable $e) {
                error_log('[trevix] for you: ' . $e->getMessage());
                $ranked = Post::feed($uid, $query + $paging + ['order' => 'custom', 'orderBy' => InterestService::factorSql($uid) . ' DESC, p.id DESC']);
            }
            $result = self::withFeatured($ranked, $feed, $uid, $paging, $refresh, $featured);
            return [
                'posts'     => $result['posts'],
                'next'      => $result['next'] !== null ? $result['next'] + ['seed' => $seed] : ['more' => 1],
                'suggested' => false,
            ];
        }
        $result = Post::feed($uid, $query + $paging);
        $next = $result['next'];
        return [
            'posts'     => $result['posts'],
            'next'      => $next ?? ['more' => 1],
            'suggested' => false,
        ];
    }

    /** Quita las publicaciones que la persona marcó con «No me importa». */
    private static function withoutNotInterested(array $query, int $uid): array
    {
        $query['where'] = '(' . ($query['where'] ?? '1 = 1') . ')
            AND NOT EXISTS (SELECT 1 FROM post_not_interested ni WHERE ni.user_id = ? AND ni.post_id = p.id)';
        $query['params'] = array_merge($query['params'] ?? [], [$uid]);
        return $query;
    }

    /**
     * Primera página de «Para ti»: lo que la persona acaba de publicar va primero; después, las destacadas por la
     * administración (sin repetirse en esa página) y el resto.
     */
    public static function withFeatured(array $result, string $feed, int $uid, array $paging, bool $refresh = false, ?array $featured = null): array
    {
        if ($feed !== 'foryou' || (int) ($paging['before'] ?? 0) > 0 || (int) ($paging['page'] ?? 1) > 1) {
            return $result;
        }
        $featured ??= Post::featured($uid, 1, (int) Config::get('app.limits.featured_on_feed', 3))['posts'];
        $featuredIds = $featured !== [] ? array_column($featured, 'id') : [];
        if ($featured === []) {
            return $result;
        }
        $since = time() - self::OWN_FIRST_HOURS * 3600;
        $own = [];
        $rest = [];
        foreach ($result['posts'] as $p) {
            if (in_array($p['id'], $featuredIds, true)) {
                continue;
            }
            if ($p['user_id'] === $uid && strtotime((string) $p['created_at']) > $since) {
                $own[] = $p;
            } else {
                $rest[] = $p;
            }
        }
        $result['posts'] = array_merge($own, $featured, $rest);
        return $result;
    }
}
