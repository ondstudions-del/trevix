<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Models\Model;
use Trevix\Models\Post;
use Trevix\Models\Topic;

/**
 * Orden de «Para ti». Puntúa cada publicación candidata con los gustos de la persona (temas, hashtags, autores y
 * formatos), su círculo social, la calidad y la novedad, baja lo que ya vio y reparte autores y temas para que no se
 * repitan seguidos. El orden de cada sesión (persona + semilla) se guarda para que las páginas no se crucen.
 */
final class ForYouService extends Model
{
    private const CANDIDATES = 1000;
    private const OVERFLOW = 2000;
    private const HISTORY_DAYS = 60;
    private const CACHE_DIR = '/storage/cache/foryou';
    private const CACHE_SECONDS = 21600;
    private const OWN_FIRST_HOURS = 6;

    /** @return array{posts: list<array>, next: ?array} */
    public static function page(int $uid, array $query, array $paging, int $seed, array $hidden = []): array
    {
        $limit = max(1, min(50, (int) ($paging['limit'] ?? 15)));
        $page = max(1, (int) ($paging['page'] ?? 1));
        $file = self::cacheFile($uid, $seed);
        $ids = $page > 1 ? self::cached($file) : null;
        if ($ids === null) {
            $ids = self::rank($uid, Post::rankCandidates($uid, $query, self::CANDIDATES), $seed, $query, $hidden);
            self::store($file, $ids);
        }
        $offset = ($page - 1) * $limit;
        $slice = array_slice($ids, $offset, $limit);
        return [
            'posts' => Post::rankedPage($uid, $query, $slice),
            'next'  => count($ids) > $offset + $limit ? ['page' => $page + 1] : null,
        ];
    }

    /** @return list<int> */
    private static function rank(int $uid, array $rows, int $seed, array $query, array $hidden): array
    {
        if ($rows === []) {
            return [];
        }
        $overflow = [];
        if (count($rows) >= self::CANDIDATES) {
            $overflow = Post::rankOverflow($uid, $query, (int) end($rows)['id'], self::OVERFLOW);
        }
        if ($hidden !== []) {
            $rows = array_values(array_filter($rows, static fn (array $r) => !in_array((int) $r['id'], $hidden, true)));
            if ($rows === []) {
                return $overflow;
            }
        }

        $postIds = array_map('intval', array_column($rows, 'id'));
        $authorIds = array_values(array_unique(array_map('intval', array_column($rows, 'user_id'))));
        $in = implode(',', $postIds);
        $authorsIn = implode(',', $authorIds);

        $me = self::fetchOne('SELECT country, locale FROM users WHERE id = ?', [$uid]) ?? [];
        $topics = self::interests($uid);
        $tags = self::tagInterests($uid);
        [$authors, $formats, $seenNow] = self::history($uid);

        $following = self::set('SELECT following_id FROM follows WHERE follower_id = ?', [$uid]);
        $mutual = $following !== []
            ? self::set('SELECT follower_id FROM follows WHERE following_id = ? AND follower_id IN (' . implode(',', array_keys($following)) . ')', [$uid])
            : [];
        $fof = $following !== [] ? self::map(
            "SELECT following_id, COUNT(*) FROM follows WHERE follower_id IN (" . implode(',', array_slice(array_keys($following), 0, 1000)) . ")
             AND following_id IN ($authorsIn) GROUP BY following_id"
        ) : [];
        $communities = self::set("SELECT community_id FROM community_members WHERE user_id = ? AND status = 'active'", [$uid]);
        $city = (string) (self::fetchValue('SELECT city_key FROM user_profiles WHERE user_id = ?', [$uid]) ?: '');
        $near = $city !== '' ? self::set(
            "SELECT user_id FROM user_profiles WHERE city_key = ? AND details_audience = 'everyone' AND user_id IN ($authorsIn)",
            [$city]
        ) : [];

        $stats = [];
        foreach (self::fetchAll(
            "SELECT post_id, COUNT(*) AS views, SUM(watched_seconds >= 8) AS held
             FROM post_views WHERE post_id IN ($in) GROUP BY post_id"
        ) as $r) {
            $stats[(int) $r['post_id']] = $r;
        }
        $mine = [];
        foreach (self::fetchAll(
            "SELECT post_id, watched_seconds, TIMESTAMPDIFF(MINUTE, viewed_at, NOW()) AS ago FROM post_views WHERE user_id = ? AND post_id IN ($in)",
            [$uid]
        ) as $r) {
            $mine[(int) $r['post_id']] = $r;
        }
        $rejected = self::map("SELECT post_id, COUNT(*) FROM post_not_interested WHERE post_id IN ($in) GROUP BY post_id");
        $social = $following !== [] ? self::map(
            "SELECT post_id, COUNT(*) FROM likes WHERE user_id IN (" . implode(',', array_slice(array_keys($following), 0, 1000)) . ")
             AND post_id IN ($in) GROUP BY post_id"
        ) : [];
        $peers = self::similarPeople($uid, $in);
        $recent = self::map("SELECT post_id, COUNT(*) FROM likes WHERE post_id IN ($in) AND created_at > NOW() - INTERVAL 12 HOUR GROUP BY post_id");

        // Referencia de interacción del conjunto, para comparar cada publicación con las demás.
        $sumEng = 0.0;
        $sumViews = 0;
        foreach ($rows as $r) {
            $sumEng += self::engagement($r);
            $sumViews += (int) ($stats[(int) $r['id']]['views'] ?? 0);
        }
        $baseRate = $sumViews > 0 ? max(0.02, $sumEng / $sumViews) : 0.15;

        $hasTaste = $topics !== [] || $tags !== [] || $authors !== [];
        $own = [];
        $scored = [];
        foreach ($rows as $r) {
            $id = (int) $r['id'];
            $author = (int) $r['user_id'];
            $age = max(0, (int) $r['age_minutes']) / 60;
            if ($author === $uid && $age <= self::OWN_FIRST_HOURS && count($own) < 2) {
                $own[] = $id;
                continue;
            }
            $tIds = self::ids($r['topic_ids']);
            $hIds = self::ids($r['hashtag_ids']);
            $format = self::format($r);

            $topicScore = self::affinity($tIds, $topics);
            $tagScore = self::affinity($hIds, $tags);
            $taste = 1 + 1.3 * self::squash($topicScore + 0.7 * $tagScore, 10);
            $taste = max(0.12, $taste);

            $authorScore = $authors[$author] ?? 0.0;
            $authorFit = $authorScore >= 0 ? 1 + 0.7 * self::squash($authorScore, 12) : max(0.2, 1 - self::squash(-$authorScore, 12));
            $formatFit = $formats[$format] ?? 1.0;

            $follows = isset($following[$author]);
            $socialFit = 1.0;
            if ($follows) {
                $socialFit += isset($mutual[$author]) ? 0.6 : 0.45;
            } elseif (isset($fof[$author])) {
                $socialFit += min(0.4, 0.12 * log1p($fof[$author]));
            }
            if ($r['community_id'] !== null && isset($communities[(int) $r['community_id']])) {
                $socialFit += 0.3;
            }
            if (!empty($social[$id])) {
                $socialFit += min(0.45, 0.18 * log1p($social[$id]));
            }
            if (!empty($peers[$id])) {
                $socialFit += min(0.6, 0.2 * log1p($peers[$id]));
            }
            if (isset($near[$author])) {
                $socialFit += 0.25;
            } elseif (!empty($me['country']) && $me['country'] === $r['country']) {
                $socialFit += 0.1;
            }
            if ((string) ($me['locale'] ?: 'es') === (string) ($r['locale'] ?: 'es')) {
                $socialFit += 0.08;
            }
            $socialFit = min(2.4, $socialFit);

            $views = (int) ($stats[$id]['views'] ?? 0);
            $held = (int) ($stats[$id]['held'] ?? 0);
            $eng = self::engagement($r) - 4 * ($rejected[$id] ?? 0);
            $rate = ($eng + $baseRate * 12) / ($views + 12);
            $quality = 0.75 + 0.5 * min(1.6, max(0.0, $rate / ($baseRate * 1.6)));
            $quality += min(0.2, 1.2 * $held / ($views + 8));
            $quality += min(0.1, 0.03 * log1p(max(0, $eng)));
            $quality += min(0.3, 0.1 * log1p($recent[$id] ?? 0));

            $fresh = (1 + $age / 14) ** -1.0;
            if ($topicScore > 3 && $age < 48) {
                $fresh *= 1.25;
            }

            $content = match ($format) {
                'video' => 1.1,
                'image' => (int) $r['media_count'] > 1 ? 1.1 : 1.05,
                'thread' => 1.03,
                default => (int) $r['body_length'] < 12 ? 0.8 : 1.0,
            };
            if ($r['shared_post_id'] !== null && (int) $r['body_length'] === 0) {
                $content *= 0.85;
            }
            if ((int) $r['is_adult'] === 1) {
                $content *= 0.6;
            }
            if ($r['visibility'] === 'subscribers') {
                $content *= $follows ? 0.9 : 0.6;
            }
            if ((int) $r['is_verified'] === 1) {
                $content *= 1.05;
            }

            // Una oportunidad para lo recién publicado que todavía casi nadie vio.
            $explore = 1.0;
            if ($age < 36 && $views < 15) {
                $explore += 0.35 * (1 - $views / 15);
            }
            if ($topicScore > 0 && !$follows && $authorScore == 0.0) {
                $explore += 0.05;
            }

            $seen = 1.0;
            if ($author === $uid) {
                $seen = 0.2;
            } elseif (isset($seenNow[$id])) {
                $seen = 0.2;
            } elseif (isset($mine[$id])) {
                $watched = (int) $mine[$id]['watched_seconds'];
                $agoHours = max(0, (int) $mine[$id]['ago']) / 60;
                $seen = $watched >= 3 ? 0.3 : ($agoHours < 24 ? 0.5 : 0.65);
            }

            $jitter = self::noise($id, $seed);
            $spread = $hasTaste ? 0.15 : 0.25;
            $score = $taste * $authorFit * $formatFit * $socialFit * $quality * $fresh * $content * $explore * $seen
                * (1 - $spread + 2 * $spread * $jitter);

            $scored[] = [
                'id' => $id,
                'author' => $author,
                'source' => (int) ($r['shared_post_id'] ?? $id),
                'topic' => $tIds[0] ?? 0,
                'community' => (int) ($r['community_id'] ?? 0),
                'format' => $format,
                'new' => !$follows && $authorScore == 0.0 && $author !== $uid && $seen === 1.0,
                'score' => $score,
            ];
        }
        usort($scored, static fn (array $a, array $b) => ($b['score'] <=> $a['score']) ?: ($b['id'] <=> $a['id']));
        return array_merge($own, self::diversify($scored), $overflow);
    }

    /** @return list<int> Reordena para alternar autores, temas y formatos y deja huecos para descubrir cuentas nuevas. */
    private static function diversify(array $pool): array
    {
        $out = [];
        $window = [];
        $sources = [];
        $authorCount = [];
        while ($pool !== []) {
            $slot = count($out);
            $wantNew = $slot >= 4 && $slot % 6 === 4;
            $best = 0;
            $bestScore = -1.0;
            $limit = min(count($pool), $slot < 60 ? 60 : 20);
            for ($i = 0; $i < $limit; $i++) {
                $c = $pool[$i];
                $s = $c['score'] / (1 + 0.35 * ($authorCount[$c['author']] ?? 0));
                $n = count($window);
                $sameFormat = 0;
                for ($k = 0; $k < $n; $k++) {
                    $w = $window[$n - 1 - $k];
                    $near = 1 - $k / 8;
                    if ($w['author'] === $c['author']) {
                        $s *= 1 - 0.75 * $near;
                    }
                    if ($c['topic'] > 0 && $w['topic'] === $c['topic'] && $k < 4) {
                        $s *= 1 - 0.3 * $near;
                    }
                    if ($c['community'] > 0 && $w['community'] === $c['community'] && $k < 4) {
                        $s *= 1 - 0.35 * $near;
                    }
                    if ($k < 3 && $k === $sameFormat && $w['format'] === $c['format']) {
                        $sameFormat++;
                    }
                }
                if ($sameFormat === 3) {
                    $s *= 0.8;
                }
                if (isset($sources[$c['source']])) {
                    $s *= 0.05;
                }
                if ($wantNew && $c['new']) {
                    $s *= 1.5;
                }
                if ($s > $bestScore) {
                    $bestScore = $s;
                    $best = $i;
                }
            }
            $pick = $pool[$best];
            array_splice($pool, $best, 1);
            $out[] = $pick['id'];
            $sources[$pick['source']] = true;
            $authorCount[$pick['author']] = ($authorCount[$pick['author']] ?? 0) + 1;
            // Cada 15 publicaciones se olvida parte de lo acumulado, para no castigar a nadie para siempre.
            if (count($out) % 15 === 0) {
                foreach ($authorCount as $a => $k) {
                    $authorCount[$a] = $k * 0.4;
                }
            }
            $window[] = $pick;
            if (count($window) > 8) {
                array_shift($window);
            }
        }
        return $out;
    }

    /** Temas: lo que la persona mostró con sus acciones, la predicción de la IA y los intereses de su perfil. */
    private static function interests(int $uid): array
    {
        $d = InterestService::DECAY;
        $out = self::map(
            "SELECT topic_id, score * POW($d, DATEDIFF(NOW(), updated_at)) FROM topic_interests WHERE user_id = ? ORDER BY ABS(score) DESC LIMIT 300",
            [$uid]
        );
        $hasOwn = count($out) >= 5;
        foreach (self::fetchAll('SELECT topic_id, weight FROM topic_predictions WHERE user_id = ?', [$uid]) as $r) {
            $t = (int) $r['topic_id'];
            $out[$t] = ($out[$t] ?? 0.0) + (float) $r['weight'] * TasteService::PREDICTION_POINTS;
        }
        $declared = [];
        foreach (self::fetchAll('SELECT label FROM user_interests WHERE user_id = ? LIMIT 15', [$uid]) as $r) {
            $name = Topic::normalize((string) $r['label']);
            if ($name !== '') {
                $declared[$name] = true;
            }
        }
        if ($declared !== []) {
            $names = array_keys($declared);
            $marks = implode(',', array_fill(0, count($names), '?'));
            $points = $hasOwn ? 3.0 : 7.0;
            foreach (self::fetchAll("SELECT id FROM topics WHERE name IN ($marks)", $names) as $r) {
                $t = (int) $r['id'];
                if (($out[$t] ?? 0.0) >= 0) {
                    $out[$t] = ($out[$t] ?? 0.0) + $points;
                }
            }
        }
        return $out;
    }

    private static function tagInterests(int $uid): array
    {
        $d = InterestService::DECAY;
        return self::map(
            "SELECT hashtag_id, score * POW($d, DATEDIFF(NOW(), updated_at)) FROM hashtag_interests WHERE user_id = ? ORDER BY ABS(score) DESC LIMIT 300",
            [$uid]
        );
    }

    /**
     * Historial reciente: afinidad con cada autor, preferencia de formato y publicaciones con las que ya interactuó.
     * @return array{0: array<int, float>, 1: array<string, float>, 2: array<int, true>}
     */
    private static function history(int $uid): array
    {
        $days = self::HISTORY_DAYS;
        $authors = [];
        $acted = [];
        $formatHits = [];
        $add = static function (array $r, float $w, bool $act = true) use (&$authors, &$acted, &$formatHits, $uid): void {
            $author = (int) $r['user_id'];
            if ($author === $uid) {
                return;
            }
            $w *= 0.5 ** (max(0, (float) $r['days']) / 21);
            $authors[$author] = ($authors[$author] ?? 0.0) + $w;
            if ($act && $w > 0) {
                $acted[(int) $r['id']] = true;
            }
            $f = self::format($r);
            $formatHits[$f] = ($formatHits[$f] ?? 0.0) + $w;
        };
        $cols = 'p.id, p.user_id, p.format, (SELECT m.type FROM post_media m WHERE m.post_id = COALESCE(p.shared_post_id, p.id) ORDER BY m.position LIMIT 1) AS media_type';
        $events = [
            ["SELECT $cols, DATEDIFF(NOW(), l.created_at) AS days FROM likes l JOIN posts p ON p.id = l.post_id
              WHERE l.user_id = ? AND l.created_at > NOW() - INTERVAL $days DAY ORDER BY l.created_at DESC LIMIT 400", 3.0, true],
            ["SELECT $cols, DATEDIFF(NOW(), cm.created_at) AS days FROM comments cm JOIN posts p ON p.id = cm.post_id
              WHERE cm.user_id = ? AND cm.status = 'published' AND cm.created_at > NOW() - INTERVAL $days DAY ORDER BY cm.created_at DESC LIMIT 200", 4.0, true],
            ["SELECT $cols, DATEDIFF(NOW(), s.created_at) AS days FROM saved_posts s JOIN posts p ON p.id = s.post_id
              WHERE s.user_id = ? AND s.created_at > NOW() - INTERVAL $days DAY ORDER BY s.created_at DESC LIMIT 200", 3.5, true],
            ["SELECT $cols, DATEDIFF(NOW(), v.created_at) AS days FROM post_poll_votes v JOIN posts p ON p.id = v.post_id
              WHERE v.user_id = ? AND v.created_at > NOW() - INTERVAL $days DAY ORDER BY v.created_at DESC LIMIT 100", 1.5, true],
            ["SELECT $cols, DATEDIFF(NOW(), n.created_at) AS days FROM post_not_interested n JOIN posts p ON p.id = n.post_id
              WHERE n.user_id = ? ORDER BY n.created_at DESC LIMIT 100", -15.0, false],
        ];
        foreach ($events as [$sql, $w, $act]) {
            foreach (self::fetchAll($sql, [$uid]) as $r) {
                $add($r, $w, $act);
            }
        }

        // Tiempo en pantalla frente a lo que se le mostró de cada formato.
        $shown = [];
        foreach (self::fetchAll(
            "SELECT $cols, v.watched_seconds, DATEDIFF(NOW(), v.viewed_at) AS days FROM post_views v JOIN posts p ON p.id = v.post_id
             WHERE v.user_id = ? AND v.viewed_at > NOW() - INTERVAL $days DAY ORDER BY v.viewed_at DESC LIMIT 800",
            [$uid]
        ) as $r) {
            $f = self::format($r);
            $shown[$f] = ($shown[$f] ?? 0) + 1;
            $sec = (int) $r['watched_seconds'];
            if ($sec >= 5) {
                $add($r, min(2.0, $sec / 10), false);
            }
        }

        $formats = [];
        $totalShown = array_sum($shown);
        $totalHits = array_sum(array_map(static fn ($v) => max(0.0, $v), $formatHits));
        if ($totalShown >= 20 && $totalHits > 0) {
            $avg = $totalHits / $totalShown;
            foreach ($shown as $f => $n) {
                $ratio = (max(0.0, $formatHits[$f] ?? 0.0) + $avg * 15) / (($n + 15) * $avg);
                $formats[$f] = max(0.85, min(1.2, 1 + 0.25 * ($ratio - 1)));
            }
        }
        return [$authors, $formats, $acted];
    }

    /** Publicaciones que gustaron a personas con gustos parecidos. */
    private static function similarPeople(int $uid, string $in): array
    {
        $peers = self::fetchAll(
            'SELECT o.user_id, COUNT(*) AS n FROM (SELECT post_id FROM likes WHERE user_id = ? ORDER BY created_at DESC LIMIT 60) mine
             JOIN likes o ON o.post_id = mine.post_id AND o.user_id <> ?
             GROUP BY o.user_id HAVING n >= 2 ORDER BY n DESC LIMIT 25',
            [$uid, $uid]
        );
        if ($peers === []) {
            return [];
        }
        $ids = implode(',', array_map('intval', array_column($peers, 'user_id')));
        return self::map("SELECT post_id, COUNT(*) FROM likes WHERE user_id IN ($ids) AND post_id IN ($in) GROUP BY post_id");
    }

    private static function engagement(array $r): float
    {
        return (float) $r['likes_count'] + 2.0 * (float) $r['comments_count'] + 3.0 * (float) $r['shares_count'] + 2.5 * (float) $r['saves_count'];
    }

    private static function format(array $r): string
    {
        if (($r['media_type'] ?? null) !== null) {
            return (string) $r['media_type'];
        }
        return ($r['format'] ?? '') === 'thread' ? 'thread' : 'text';
    }

    /** Promedio ponderado: llenar una publicación de etiquetas no multiplica su afinidad. */
    private static function affinity(array $keys, array $scores): float
    {
        if ($keys === [] || $scores === []) {
            return 0.0;
        }
        $pos = 0.0;
        $neg = 0.0;
        $hits = 0;
        foreach ($keys as $k) {
            $v = $scores[$k] ?? 0.0;
            if ($v > 0) {
                $pos += $v;
                $hits++;
            } elseif ($v < 0) {
                $neg += $v;
            }
        }
        return ($hits > 0 ? $pos / sqrt($hits) : 0.0) + $neg;
    }

    private static function squash(float $x, float $scale): float
    {
        return tanh($x / $scale);
    }

    private static function noise(int $id, int $seed): float
    {
        $h = hash('xxh32', $seed . ':' . $id);
        return hexdec($h) / 4294967295;
    }

    private static function ids(?string $csv): array
    {
        return $csv === null || $csv === '' ? [] : array_map('intval', explode(',', $csv));
    }

    private static function set(string $sql, array $params): array
    {
        $stmt = self::db()->prepare($sql);
        $stmt->execute($params);
        return array_fill_keys(array_map('intval', $stmt->fetchAll(\PDO::FETCH_COLUMN)), true);
    }

    private static function map(string $sql, array $params = []): array
    {
        $stmt = self::db()->prepare($sql);
        $stmt->execute($params);
        $out = [];
        while (($r = $stmt->fetch(\PDO::FETCH_NUM)) !== false) {
            $out[(int) $r[0]] = (float) $r[1];
        }
        return $out;
    }

    private static function cacheFile(int $uid, int $seed): string
    {
        return BASE_PATH . self::CACHE_DIR . '/' . $uid . '-' . $seed . '.json';
    }

    private static function cached(string $file): ?array
    {
        if (!is_file($file) || time() - (int) @filemtime($file) > self::CACHE_SECONDS) {
            return null;
        }
        $ids = json_decode((string) @file_get_contents($file), true);
        return is_array($ids) ? array_map('intval', $ids) : null;
    }

    private static function store(string $file, array $ids): void
    {
        $dir = dirname($file);
        if (!is_dir($dir) && !@mkdir($dir, 0755, true) && !is_dir($dir)) {
            return;
        }
        $tmp = $file . '.' . bin2hex(random_bytes(4));
        if (@file_put_contents($tmp, json_encode($ids)) !== false && !@rename($tmp, $file)) {
            @unlink($tmp);
        }
        if (random_int(1, 20) === 1) {
            $limit = time() - self::CACHE_SECONDS;
            foreach (glob($dir . '/*') ?: [] as $old) {
                if ((int) @filemtime($old) < $limit) {
                    @unlink($old);
                }
            }
        }
    }
}
