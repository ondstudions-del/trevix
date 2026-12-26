<?php
declare(strict_types=1);

namespace Trevix\Services;

use Trevix\Core\Config;

/**
 * Metadatos de videos de YouTube (título, canal, descripción y miniatura) a partir de un ID o URL.
 * Usa YouTube Data API v3 si hay `app.services.youtube.api_key` configurada; si no, usa oEmbed +
 * extracción de descripción desde la página pública del video, con caché en disco de 24 h.
 */
final class YouTubeService
{
    private const CACHE_TTL = 86400;

    /** Extrae el ID de 11 caracteres de una URL o ID directo de YouTube; null si no coincide. */
    public static function extractId(string $input): ?string
    {
        $s = trim($input);
        if (preg_match('/^[A-Za-z0-9_-]{11}$/', $s)) {
            return $s;
        }
        $patterns = [
            '#(?:youtube\.com/watch\?(?:[^&]*&)*v=|youtu\.be/|youtube\.com/(?:embed|shorts|live)/)([A-Za-z0-9_-]{11})#i',
        ];
        foreach ($patterns as $re) {
            if (preg_match($re, $s, $m)) {
                return $m[1];
            }
        }
        return null;
    }

    /**
     * Devuelve {id, title, author, description, thumbnail_url, embed_url, watch_url} o null si el ID es inválido.
     *
     * @return ?array<string, string>
     */
    public static function info(string $idOrUrl): ?array
    {
        $id = self::extractId($idOrUrl);
        if ($id === null) {
            return null;
        }

        $cacheFile = rtrim(sys_get_temp_dir(), '/\\') . '/trevix_yt_' . $id . '.json';
        if (is_file($cacheFile) && (time() - (int) @filemtime($cacheFile)) < self::CACHE_TTL) {
            $cached = json_decode((string) @file_get_contents($cacheFile), true);
            if (is_array($cached) && !empty($cached['title'])) {
                return $cached;
            }
        }

        $data = self::fromDataApi($id) ?? self::fromPublic($id);
        if ($data !== null) {
            @file_put_contents($cacheFile, json_encode($data, JSON_UNESCAPED_UNICODE));
        }
        return $data;
    }

    /** @return ?array<string, mixed> */
    private static function fromDataApi(string $id): ?array
    {
        $credFile = dirname(__DIR__, 2) . '/config/youtube.credentials.php';
        $cred = is_file($credFile) ? (require $credFile) : [];
        $key = trim((string) (is_array($cred) ? ($cred['api_key'] ?? '') : ''));
        if ($key === '') {
            $key = trim((string) Config::get('app.services.youtube.api_key', ''));
        }
        if ($key === '') {
            return null;
        }
        try {
            $url = 'https://www.googleapis.com/youtube/v3/videos?part=snippet,status&id=' . rawurlencode($id) . '&key=' . rawurlencode($key);
            $json = HttpClient::getJson($url, self::CACHE_TTL);
            $item = $json['items'][0] ?? null;
            $snippet = is_array($item) ? ($item['snippet'] ?? null) : null;
            if (!is_array($snippet)) {
                return null;
            }
            $status = is_array($item['status'] ?? null) ? $item['status'] : [];
            $embeddable = array_key_exists('embeddable', $status) ? (bool) $status['embeddable'] : true;
            $thumb = $snippet['thumbnails']['maxres']['url']
                ?? $snippet['thumbnails']['high']['url']
                ?? $snippet['thumbnails']['medium']['url']
                ?? "https://i.ytimg.com/vi/{$id}/hqdefault.jpg";
            return self::format(
                $id,
                (string) ($snippet['title'] ?? ''),
                (string) ($snippet['channelTitle'] ?? ''),
                (string) ($snippet['description'] ?? ''),
                (string) $thumb,
                $embeddable
            );
        } catch (\Throwable) {
            return null;
        }
    }

    /** @return ?array<string, string> */
    private static function fromPublic(string $id): ?array
    {
        $watch = "https://www.youtube.com/watch?v={$id}";
        $title = '';
        $author = '';
        $thumb = "https://i.ytimg.com/vi/{$id}/hqdefault.jpg";
        $description = '';

        try {
            $oembed = HttpClient::getJson('https://www.youtube.com/oembed?format=json&url=' . rawurlencode($watch), self::CACHE_TTL);
            $title = trim((string) ($oembed['title'] ?? ''));
            $author = trim((string) ($oembed['author_name'] ?? ''));
            if (!empty($oembed['thumbnail_url']) && is_string($oembed['thumbnail_url'])) {
                $thumb = $oembed['thumbnail_url'];
            }
        } catch (\Throwable) {
            // Seguimos intentando leer la página pública.
        }

        $ctx = stream_context_create([
            'http' => [
                'method' => 'GET',
                'timeout' => 4,
                'header' => "User-Agent: Mozilla/5.0 (compatible; TREVIX/1.0)\r\nAccept-Language: es-ES,es;q=0.9,en;q=0.8\r\n",
            ],
        ]);
        $html = @file_get_contents($watch, false, $ctx);
        if (is_string($html) && $html !== '') {
            if (preg_match('/"shortDescription":"((?:[^"\\\\]|\\\\.)*)"/', $html, $m)) {
                $decoded = json_decode('"' . $m[1] . '"');
                if (is_string($decoded)) {
                    $description = trim($decoded);
                }
            }
            if ($description === '' && preg_match('/<meta\s+name="description"\s+content="([^"]*)"/i', $html, $m)) {
                $description = trim(html_entity_decode($m[1], ENT_QUOTES | ENT_HTML5, 'UTF-8'));
            }
            if ($title === '' && preg_match('/<meta\s+property="og:title"\s+content="([^"]*)"/i', $html, $m)) {
                $title = trim(html_entity_decode($m[1], ENT_QUOTES | ENT_HTML5, 'UTF-8'));
            }
        }

        if ($title === '') {
            $title = 'Video de YouTube';
        }
        return self::format($id, $title, $author, $description, $thumb);
    }

    /** @return array<string, mixed> */
    private static function format(string $id, string $title, string $author, string $description, string $thumb, bool $embeddable = true): array
    {
        $desc = preg_replace('/\s+/u', ' ', trim($description)) ?? '';
        if (mb_strlen($desc) > 280) {
            $desc = mb_substr($desc, 0, 277) . '…';
        }
        return [
            'id'            => $id,
            'title'         => mb_substr(trim($title), 0, 160),
            'author'        => mb_substr(trim($author), 0, 100),
            'description'   => $desc,
            'thumbnail_url' => $thumb,
            'embed_url'     => "https://www.youtube.com/embed/{$id}?autoplay=1&playsinline=1",
            'watch_url'     => "https://www.youtube.com/watch?v={$id}",
            'embeddable'    => $embeddable,
        ];
    }
}
