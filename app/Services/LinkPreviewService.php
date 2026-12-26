<?php
declare(strict_types=1);

namespace Trevix\Services;

/**
 * Vista previa de cualquier enlace (título, descripción, imagen y sitio) desde sus etiquetas Open Graph / Twitter /
 * <title>, para publicaciones y chats. Solo http(s) a direcciones públicas (se revisa cada redirección y se fija la IP
 * resuelta), como mucho 768 KB y 6 s; caché en disco de 12 h (fallos 1 h).
 */
final class LinkPreviewService
{
    private const TTL = 43200;
    private const FAIL_TTL = 3600;
    private const MAX_BYTES = 786432;
    private const MAX_REDIRECTS = 4;

    /** @return ?array{url: string, title: string, description: string, image: ?string, site: string, domain: string} */
    public static function preview(string $url): ?array
    {
        $url = self::normalize($url);
        if ($url === null) {
            return null;
        }
        $cache = rtrim(sys_get_temp_dir(), '/\\') . '/trevix_link_' . sha1($url) . '.json';
        if (is_file($cache)) {
            $age = time() - (int) @filemtime($cache);
            $cached = json_decode((string) @file_get_contents($cache), true);
            if (is_array($cached) && $age < (empty($cached['title']) ? self::FAIL_TTL : self::TTL)) {
                return empty($cached['title']) ? null : $cached;
            }
        }
        $data = null;
        try {
            [$final, $html] = self::fetch($url);
            if ($html !== null) {
                $data = self::parse($final, $html);
            }
        } catch (\Throwable) {
            $data = null;
        }
        @file_put_contents($cache, json_encode($data ?? ['title' => ''], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES));
        return $data;
    }

    private static function normalize(string $url): ?string
    {
        $url = trim($url);
        if ($url === '' || strlen($url) > 2048) {
            return null;
        }
        if (!preg_match('#^https?://#i', $url)) {
            $url = 'https://' . $url;
        }
        $parts = parse_url($url);
        if (!is_array($parts) || empty($parts['host']) || !in_array(strtolower((string) $parts['scheme']), ['http', 'https'], true)) {
            return null;
        }
        if (isset($parts['user']) || isset($parts['pass'])) {
            return null;
        }
        return $url;
    }

    /** IP pública de [host] (null si resuelve a una red privada, local o reservada). */
    private static function publicIp(string $host): ?string
    {
        $host = trim($host, '[]');
        $ips = filter_var($host, FILTER_VALIDATE_IP) ? [$host] : (gethostbynamel($host) ?: []);
        foreach ($ips as $ip) {
            if (!filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE)) {
                return null;
            }
        }
        return $ips[0] ?? null;
    }

    /** @return array{0: string, 1: ?string} URL final y HTML (null si no es una página). */
    private static function fetch(string $url): array
    {
        for ($hop = 0; $hop <= self::MAX_REDIRECTS; $hop++) {
            $parts = parse_url($url);
            $host = (string) ($parts['host'] ?? '');
            $scheme = strtolower((string) ($parts['scheme'] ?? ''));
            if ($host === '' || !in_array($scheme, ['http', 'https'], true)) {
                return [$url, null];
            }
            $ip = self::publicIp($host);
            if ($ip === null) {
                return [$url, null];
            }
            $port = (int) ($parts['port'] ?? ($scheme === 'https' ? 443 : 80));
            if (!in_array($port, [80, 443, 8080, 8443], true)) {
                return [$url, null];
            }
            $body = '';
            $ch = curl_init($url);
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => false,
                CURLOPT_FOLLOWLOCATION => false,
                CURLOPT_CONNECTTIMEOUT => 4,
                CURLOPT_TIMEOUT        => 6,
                CURLOPT_PROTOCOLS      => CURLPROTO_HTTP | CURLPROTO_HTTPS,
                CURLOPT_RESOLVE        => [$host . ':' . $port . ':' . (str_contains($ip, ':') ? '[' . $ip . ']' : $ip)],
                CURLOPT_ENCODING       => '',
                CURLOPT_SSL_VERIFYPEER => true,
                CURLOPT_HTTPHEADER     => [
                    'User-Agent: Mozilla/5.0 (compatible; TREVIXBot/1.0; +https://treviix.app) facebookexternalhit/1.1',
                    'Accept: text/html,application/xhtml+xml;q=0.9,*/*;q=0.5',
                    'Accept-Language: es-ES,es;q=0.9,en;q=0.8,pt;q=0.7',
                ],
                CURLOPT_WRITEFUNCTION  => static function ($ch, string $chunk) use (&$body): int {
                    $body .= $chunk;
                    return strlen($body) > self::MAX_BYTES ? 0 : strlen($chunk);
                },
            ]);
            curl_exec($ch);
            $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            $type = strtolower((string) curl_getinfo($ch, CURLINFO_CONTENT_TYPE));
            $location = (string) curl_getinfo($ch, CURLINFO_REDIRECT_URL);
            curl_close($ch);
            if ($status >= 300 && $status < 400 && $location !== '') {
                $url = $location;
                continue;
            }
            if ($status >= 400 || $body === '') {
                return [$url, null];
            }
            if (str_starts_with($type, 'image/')) {
                return [$url, '<meta property="og:image" content="' . htmlspecialchars($url) . '">'];
            }
            if ($type !== '' && !str_contains($type, 'html')) {
                return [$url, null];
            }
            return [$url, $body];
        }
        return [$url, null];
    }

    private static function parse(string $url, string $html): ?array
    {
        $head = stripos($html, '</head>') !== false ? substr($html, 0, (int) stripos($html, '</head>')) : $html;
        if (!mb_check_encoding($head, 'UTF-8')) {
            $head = mb_convert_encoding($head, 'UTF-8', 'ISO-8859-1');
        }
        $meta = [];
        if (preg_match_all('/<meta\s[^>]*>/i', $head, $tags)) {
            foreach ($tags[0] as $tag) {
                $key = preg_match('/(?:property|name|itemprop)\s*=\s*["\']([^"\']+)["\']/i', $tag, $k) ? strtolower($k[1]) : '';
                $val = preg_match('/content\s*=\s*"([^"]*)"|content\s*=\s*\'([^\']*)\'/i', $tag, $v) ? ($v[1] !== '' ? $v[1] : ($v[2] ?? '')) : '';
                if ($key !== '' && $val !== '' && !isset($meta[$key])) {
                    $meta[$key] = trim(html_entity_decode($val, ENT_QUOTES | ENT_HTML5, 'UTF-8'));
                }
            }
        }
        $pick = static function (array $keys) use ($meta): string {
            foreach ($keys as $k) {
                if (!empty($meta[$k])) {
                    return $meta[$k];
                }
            }
            return '';
        };
        $title = $pick(['og:title', 'twitter:title']);
        if ($title === '' && preg_match('/<title[^>]*>(.*?)<\/title>/is', $head, $m)) {
            $title = trim(html_entity_decode(strip_tags($m[1]), ENT_QUOTES | ENT_HTML5, 'UTF-8'));
        }
        $host = strtolower((string) parse_url($url, PHP_URL_HOST));
        $domain = preg_replace('/^www\./', '', $host) ?? $host;
        $image = $pick(['og:image:secure_url', 'og:image', 'og:image:url', 'twitter:image', 'twitter:image:src', 'image']);
        $image = $image !== '' ? self::absolute($url, $image) : null;
        if ($title === '' && $image === null) {
            return null;
        }
        $clean = static fn (string $s, int $max): string => mb_substr(trim(preg_replace('/\s+/u', ' ', $s) ?? ''), 0, $max);
        return [
            'url'         => $url,
            'title'       => $clean($title !== '' ? $title : $domain, 180),
            'description' => $clean($pick(['og:description', 'twitter:description', 'description']), 260),
            'image'       => $image,
            'site'        => $clean($pick(['og:site_name', 'application-name']) ?: $domain, 60),
            'domain'      => $domain,
        ];
    }

    private static function absolute(string $base, string $src): ?string
    {
        if (str_starts_with($src, '//')) {
            $src = 'https:' . $src;
        } elseif (!preg_match('#^https?://#i', $src)) {
            $p = parse_url($base);
            $root = ($p['scheme'] ?? 'https') . '://' . ($p['host'] ?? '') . (isset($p['port']) ? ':' . $p['port'] : '');
            $src = str_starts_with($src, '/') ? $root . $src : $root . rtrim(dirname((string) ($p['path'] ?? '/')), '/') . '/' . $src;
        }
        return preg_match('#^https?://#i', $src) && strlen($src) <= 2048 ? $src : null;
    }
}
