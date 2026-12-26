<?php
declare(strict_types=1);

use Trevix\Core\Auth;
use Trevix\Core\Config;
use Trevix\Core\Csrf;
use Trevix\Core\Lang;

/** Texto de la interfaz en el idioma de quien mira (el código lo escribe en español). t('Hola, {name}', ['name' => …]). */
function t(string $text, array $params = []): string
{
    return Lang::t($text, $params);
}

/** Singular o plural traducido; {n} es la cantidad: tn($n, '{n} seguidor', '{n} seguidores'). */
function tn(int $n, string $one, string $many, array $params = []): string
{
    return Lang::t($n === 1 ? $one : $many, $params + ['n' => $n]);
}

/** Idioma de la interfaz: «es» o «en». */
function locale(): string
{
    return Lang::locale();
}

/** Escapa cualquier valor para imprimirlo en HTML (texto o atributos). */
function e(mixed $value): string
{
    return htmlspecialchars((string) $value, ENT_QUOTES | ENT_SUBSTITUTE | ENT_HTML5, 'UTF-8');
}

/** Ruta base del proyecto (permite instalarlo en un subdirectorio de Apache). */
function base_path(): string
{
    static $base = null;
    if ($base !== null) {
        return $base;
    }

    $configured = (string) Config::get('app.url', '');
    if ($configured !== '') {
        return $base = rtrim($configured, '/');
    }

    $base = '';
    $docRoot = str_replace('\\', '/', (string) (realpath($_SERVER['DOCUMENT_ROOT'] ?? '') ?: ''));
    $root = str_replace('\\', '/', (string) (realpath(BASE_PATH) ?: BASE_PATH));

    if ($docRoot !== '' && stripos($root, $docRoot) === 0) {
        $relative = trim(substr($root, strlen($docRoot)), '/');
        if ($relative !== '') {
            $base = '/' . implode('/', array_map('rawurlencode', explode('/', $relative)));
        }
    }
    return $base;
}

function url(string $path = '', array $query = []): string
{
    // Catálogos externos (Audius, Free To Use, GIPHY) ya vienen como https://…
    if (str_starts_with($path, 'https://') || str_starts_with($path, 'http://')) {
        $query = array_filter($query, static fn ($v) => $v !== null && $v !== '');
        return $query ? $path . (str_contains($path, '?') ? '&' : '?') . http_build_query($query) : $path;
    }
    // Tras R2 + purge local: avatares y medios que ya no están en disco usan el CDN (igual que absolute_url / API).
    $pathOnly = ltrim(str_replace('\\', '/', $path), '/');
    if ($pathOnly !== '') {
        $cdnUrl = \Trevix\Services\ObjectStorage::publicCdnOrEmpty($pathOnly);
        if ($cdnUrl !== '') {
            $query = array_filter($query, static fn ($v) => $v !== null && $v !== '');
            return $query ? $cdnUrl . '?' . http_build_query($query) : $cdnUrl;
        }
    }
    $url = base_path() . '/' . $pathOnly;
    $query = array_filter($query, static fn ($v) => $v !== null && $v !== '');
    return $query ? $url . '?' . http_build_query($query) : $url;
}

/**
 * URL absoluta para enlaces enviados por correo. En producción se toma de app.url;
 * sin esa configuración (desarrollo) se usa el host de la petición.
 */
function absolute_url(string $path = '', array $query = []): string
{
    $pathOnly = ltrim($path, '/');
    if ($pathOnly !== '' && !preg_match('#^https?://#i', $path)) {
        $cdnUrl = \Trevix\Services\ObjectStorage::publicCdnOrEmpty($pathOnly);
        if ($cdnUrl !== '') {
            $query = array_filter($query, static fn ($v) => $v !== null && $v !== '');
            return $query ? $cdnUrl . '?' . http_build_query($query) : $cdnUrl;
        }
    }
    $url = url($path, $query);
    if (preg_match('#^https?://#i', $url)) {
        return $url;
    }
    $host = (string) ($_SERVER['HTTP_HOST'] ?? 'localhost');
    if (!preg_match('/^[a-z0-9.-]+(:\d+)?$/i', $host)) {
        $host = 'localhost';
    }
    return (Trevix\Core\Request::isHttps() ? 'https://' : 'http://') . $host . $url;
}

/** URL de un recurso estático con versión para invalidar caché. */
function asset(string $path): string
{
    $file = BASE_PATH . '/assets/' . ltrim($path, '/');
    $version = is_file($file) ? (string) filemtime($file) : '1';
    return url('assets/' . ltrim($path, '/')) . '?v=' . $version;
}

/** Recursos estáticos del portal OOODAAA (CSP exige mismo origen en ond-s.com → /trevix/assets/). */
function onds_asset(string $path): string
{
    $rel = ltrim(str_replace('\\', '/', $path), '/');
    $file = BASE_PATH . '/assets/' . $rel;
    $version = is_file($file) ? (string) filemtime($file) : '1';

    $canonical = rtrim((string) \Trevix\Core\Config::get('app.onds_site.canonical_host', 'https://ond-s.com'), '/');
    $canonicalHost = strtolower((string) (parse_url($canonical, PHP_URL_HOST) ?: 'ond-s.com'));
    $reqHost = strtolower((string) ($_SERVER['HTTP_HOST'] ?? ''));
    $reqHost = (string) preg_replace('/:\d+$/', '', $reqHost);

    if ($reqHost === $canonicalHost || $reqHost === 'www.' . $canonicalHost) {
        return '/trevix/assets/' . $rel . '?v=' . $version;
    }

    $base = rtrim((string) \Trevix\Core\Config::get('app.onds_site.assets_base', 'https://treviix.app'), '/');

    return $base . '/assets/' . $rel . '?v=' . $version;
}

/** Base de estáticos del portal (preconnect / og cuando el HTML se sirve en ond-s.com). */
function onds_assets_origin(): string
{
    $canonical = rtrim((string) \Trevix\Core\Config::get('app.onds_site.canonical_host', 'https://ond-s.com'), '/');
    $canonicalHost = strtolower((string) (parse_url($canonical, PHP_URL_HOST) ?: 'ond-s.com'));
    $reqHost = strtolower((string) ($_SERVER['HTTP_HOST'] ?? ''));
    $reqHost = (string) preg_replace('/:\d+$/', '', $reqHost);

    if ($reqHost === $canonicalHost || $reqHost === 'www.' . $canonicalHost) {
        return $canonical;
    }

    return rtrim((string) \Trevix\Core\Config::get('app.onds_site.assets_base', 'https://treviix.app'), '/');
}

/** Medios de publicaciones enlazados desde ond-s.com hacia treviix.app (o CDN si el archivo ya no está en disco). */
function onds_upload_url(?string $relativePath): ?string
{
    if ($relativePath === null || trim($relativePath) === '') {
        return null;
    }
    $pathOnly = ltrim(str_replace('\\', '/', $relativePath), '/');
    $cdnUrl = \Trevix\Services\ObjectStorage::publicCdnOrEmpty($pathOnly);
    if ($cdnUrl !== '') {
        return $cdnUrl;
    }
    $base = rtrim((string) \Trevix\Core\Config::get('app.onds_site.trevix_app_url', 'https://treviix.app'), '/');
    return $base . '/' . $pathOnly;
}

function csrf_field(): string
{
    return Csrf::field();
}

/** Icono SVG de Lucide alojado en assets/icons, insertado en línea. */
function icon(string $name, string $class = '', ?string $label = null): string
{
    static $cache = [];

    if (!array_key_exists($name, $cache)) {
        $cache[$name] = '';
        $file = BASE_PATH . '/assets/icons/' . $name . '.svg';
        if (preg_match('/^[a-z0-9-]+$/', $name) && is_file($file)) {
            $svg = (string) file_get_contents($file);
            if (preg_match('#<svg[^>]*>(.*)</svg>#s', $svg, $m)) {
                $cache[$name] = trim((string) preg_replace('/\s+/', ' ', $m[1]));
            }
        }
    }

    $a11y = $label !== null
        ? 'role="img" aria-label="' . e($label) . '"'
        : 'aria-hidden="true" focusable="false"';

    return '<svg class="icon ' . e($class) . '" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
        . 'stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ' . $a11y . '>'
        . $cache[$name] . '</svg>';
}

/** Bandera (emoji) de un código de país ISO de dos letras; vacío si el código no es válido. */
function country_flag(string $code): string
{
    if (!preg_match('/^[A-Z]{2}$/', $code)) {
        return '';
    }
    return mb_chr(0x1F1E6 + ord($code[0]) - 65) . mb_chr(0x1F1E6 + ord($code[1]) - 65);
}

/** Une clases CSS condicionales: cx('btn', ['is-active' => $active]). */
function cx(string|array ...$parts): string
{
    $classes = [];
    foreach ($parts as $part) {
        if (is_string($part)) {
            $classes[] = $part;
            continue;
        }
        foreach ($part as $class => $enabled) {
            if ($enabled) {
                $classes[] = $class;
            }
        }
    }
    return implode(' ', array_filter($classes));
}

/**
 * Atributos para controles cuya lógica de servidor llega en una fase posterior:
 * el control queda deshabilitado y explica cuándo estará disponible.
 */
function pending(int $phase): string
{
    return 'disabled aria-disabled="true" data-tooltip="' . e(t('Disponible en la Fase {n}', ['n' => $phase])) . '"';
}

/** Atributos de accesibilidad para un campo con error de validación del servidor. */
function invalid_attrs(array $errors, string $field, string $inputId): string
{
    return isset($errors[$field]) ? ' aria-invalid="true" aria-describedby="error-' . e($inputId) . '"' : '';
}

/** Mensaje de error del servidor para un campo; el mismo contenedor lo reutiliza la validación del cliente. */
function field_error(array $errors, string $field, string $inputId): string
{
    $message = t((string) ($errors[$field] ?? ''));
    return '<p class="field__error" id="error-' . e($inputId) . '" data-error-for="' . e($inputId) . '"'
        . ($message === '' ? ' hidden' : '') . '>' . e($message) . '</p>';
}

function initials(string $name): string
{
    $words = preg_split('/\s+/u', trim($name)) ?: [];
    $letters = '';
    foreach (array_slice($words, 0, 2) as $word) {
        $letters .= mb_substr($word, 0, 1);
    }
    return mb_strtoupper($letters !== '' ? $letters : '#');
}

/** Avatar del usuario: imagen subida o iniciales con un degradado estable. */
function avatar(array $user, string $size = 'md', string $extra = ''): string
{
    $classes = cx('avatar', 'avatar--' . $size, $extra);

    if (!empty($user['avatar_path'])) {
        return '<img class="' . e($classes) . '" src="' . e(url($user['avatar_path'])) . '" alt="" loading="lazy" decoding="async">';
    }

    $tone = (crc32((string) ($user['username'] ?? '')) % 6) + 1;
    return '<span class="' . e($classes . ' avatar--tone-' . $tone) . '" aria-hidden="true">'
        . e(initials((string) ($user['display_name'] ?? $user['username'] ?? ''))) . '</span>';
}

function profile_url(array $user): string
{
    return url('profile.php', ['u' => $user['username'] ?? '']);
}

/** Ilustración por defecto de una comunidad (portada e icono), estable según su slug. */
function community_art(array $community): string
{
    $arts = ['orbs', 'aurora', 'horizon', 'peaks', 'city', 'waves'];
    $art = (string) ($community['art'] ?? '');
    return in_array($art, $arts, true) ? $art : $arts[crc32((string) ($community['slug'] ?? '')) % count($arts)];
}

/** Icono de la comunidad: imagen subida o iniciales sobre su degradado. $size: '' | 'lg' | 'xl'. */
function community_icon(array $community, string $size = ''): string
{
    $classes = cx('community-icon', $size !== '' ? 'community-icon--' . $size : '');
    if (!empty($community['avatar_path'])) {
        return '<img class="' . e($classes . ' community-icon--img') . '" src="' . e(url($community['avatar_path'])) . '" alt="" loading="lazy" decoding="async">';
    }
    return '<span class="' . e($classes . ' community-icon--' . community_art($community)) . '" aria-hidden="true">'
        . e(initials((string) ($community['name'] ?? ''))) . '</span>';
}

function community_cover(array $community): string
{
    return !empty($community['cover_path'])
        ? url($community['cover_path'])
        : url('assets/img/demo/' . community_art($community) . '.svg');
}

function community_url(array $community, array $query = []): string
{
    return url('community.php', ['c' => $community['slug'] ?? ''] + $query);
}

/**
 * Relación de quien mira con $user: la real (clave "relation", de Follow::withRelations)
 * o la de los datos de demostración ("relationship": none | following | friend | requested).
 *
 * @return array{following: bool, requested: bool, follows_you: bool}
 */
function relation_of(array $user): array
{
    if (isset($user['relation']) && is_array($user['relation'])) {
        $r = $user['relation'];
        // Follow::relation() lo llama «followed_by»; las vistas usan «follows_you».
        $r['follows_you'] = (bool) ($r['follows_you'] ?? $r['followed_by'] ?? false);
        return $r + ['following' => false, 'requested' => false];
    }
    $demo = $user['relationship'] ?? 'none';
    return [
        'following'   => in_array($demo, ['following', 'friend'], true),
        'requested'   => $demo === 'requested',
        'follows_you' => $demo === 'friend',
    ];
}

function compact_number(int $n): string
{
    if ($n < 1000) {
        return (string) $n;
    }
    $en = locale() === 'en';
    [$value, $suffix] = $n < 1_000_000 ? [$n / 1000, $en ? 'K' : ' mil'] : [$n / 1_000_000, $en ? 'M' : ' M'];
    $formatted = number_format(floor($value * 10) / 10, 1, $en ? '.' : ',', $en ? ',' : '.');
    return rtrim(rtrim($formatted, '0'), $en ? '.' : ',') . $suffix;
}

/** Singular o plural traducido (las palabras pasan por t()). */
function plural(int $n, string $one, string $many): string
{
    return t($n === 1 ? $one : $many);
}

/** Meses en el idioma de la interfaz (el nombre se conserva por compatibilidad). */
function spanish_months(bool $short = false): array
{
    if (locale() === 'en') {
        return $short
            ? ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
            : ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    }
    return $short
        ? ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic']
        : ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
}

function time_ago(string $datetime): string
{
    $timestamp = strtotime($datetime) ?: time();
    $diff = time() - $timestamp;
    $month = spanish_months(true)[(int) date('n', $timestamp) - 1];
    $day = (int) date('j', $timestamp);
    $year = date('Y', $timestamp) !== date('Y') ? date('Y', $timestamp) : null;

    return match (true) {
        $diff < 60     => t('ahora'),
        $diff < 3600   => intdiv($diff, 60) . ' min',
        $diff < 86400  => intdiv($diff, 3600) . ' h',
        $diff < 604800 => intdiv($diff, 86400) . ' d',
        locale() === 'en' => $month . ' ' . $day . ($year !== null ? ', ' . $year : ''),
        default        => $day . ' ' . $month . ($year !== null ? ' ' . $year : ''),
    };
}

function full_date(string $datetime, bool $withTime = true): string
{
    $timestamp = strtotime($datetime) ?: time();
    $month = spanish_months()[(int) date('n', $timestamp) - 1];
    if (locale() === 'en') {
        $date = $month . ' ' . (int) date('j', $timestamp) . ', ' . date('Y', $timestamp);
        return $withTime ? $date . ', ' . date('g:i A', $timestamp) : $date;
    }
    $date = (int) date('j', $timestamp) . ' de ' . $month . ' de ' . date('Y', $timestamp);
    return $withTime ? $date . ', ' . date('H:i', $timestamp) : $date;
}

/** Etiqueta <time> accesible con fecha relativa y fecha completa en el título. */
function time_tag(string $datetime): string
{
    $timestamp = strtotime($datetime) ?: time();
    return '<time datetime="' . e(date(DATE_ATOM, $timestamp)) . '" title="' . e(full_date($datetime)) . '">'
        . e(time_ago($datetime)) . '</time>';
}

/**
 * Convierte el texto de una publicación en HTML seguro: primero escapa todo
 * y después enlaza URLs, #hashtags y @menciones. Sin [$rich] (chat) no aplica negrita, cursiva ni viñetas.
 */
function format_post_body(string $text, bool $rich = true): string
{
    $html = e($text);

    if ($rich) {
        // **negrita**, *cursiva* y viñetas («- » o «* » al inicio de línea); se guarda como texto plano.
        $html = (string) preg_replace('~^[\-*] (?=\S)~mu', '• ', $html);
        $html = (string) preg_replace('~\*\*(?=\S)([^\n]+?)(?<=\S)\*\*~u', '<strong>$1</strong>', $html);
        $html = (string) preg_replace('~(?<![*\w])\*(?=[^\s*])([^*\n]+?)(?<=[^\s*])\*(?![*\w])~u', '<em>$1</em>', $html);
    }

    $html = (string) preg_replace_callback(
        '~(https?://[^\s<]+)|(?<![\w&])#([\p{L}\p{N}_]{1,50})|(?<![\w.])@([a-z0-9_.]{3,30})~iu',
        static function (array $m): string {
            if (!empty($m[1])) {
                $link = rtrim($m[1], '.,!?;:)');
                $tail = substr($m[1], strlen($link));
                $label = preg_replace('~^https?://(www\.)?~i', '', $link);
                return '<a href="' . $link . '" target="_blank" rel="noopener noreferrer nofollow ugc">' . $label . '</a>' . $tail;
            }
            if (!empty($m[2])) {
                return '<a class="hashtag" href="' . e(url('explore.php', ['tag' => $m[2]])) . '">#' . $m[2] . '</a>';
            }
            $username = rtrim($m[3], '.');
            $tail = substr($m[3], strlen($username));
            return '<a class="mention" href="' . e(url('profile.php', ['u' => mb_strtolower($username)])) . '">@' . $username . '</a>' . $tail;
        },
        $html
    );

    return nl2br($html, false);
}

/** Texto de una publicación sin las marcas de negrita, cursiva y viñetas (extractos de una línea). */
function plain_body(string $text): string
{
    $text = (string) preg_replace('~^[\-*] (?=\S)~mu', '• ', $text);
    $text = (string) preg_replace('~\*\*(?=\S)([^\n]+?)(?<=\S)\*\*~u', '$1', $text);
    return (string) preg_replace('~(?<![*\w])\*(?=[^\s*])([^*\n]+?)(?<=[^\s*])\*(?![*\w])~u', '$1', $text);
}

/** Canción disponible (Song::cardsFor) con las rutas que usa assets/js/music.js. */
function song_client(array $song): array
{
    return [
        'id'          => (int) $song['id'],
        'title'       => $song['title'],
        'featuring'   => $song['featuring'],
        'is_explicit' => (bool) $song['is_explicit'],
        'duration'    => (int) $song['duration'],
        'src'         => url($song['src']),
        'cover'       => !empty($song['cover']) ? url($song['cover']) : null,
        'source'      => $song['source'] ?? 'trevix',
        'source_label' => $song['source_label'] ?? 'TREVIX',
        'artist'      => ['username' => $song['artist']['username'], 'display_name' => $song['artist']['display_name']],
    ];
}

/** Configuración expuesta al JavaScript del cliente (sin datos sensibles). */
function client_config(): string
{
    $uploads = (array) Config::get('app.uploads', []);
    $image = (array) ($uploads['image'] ?? []);
    $video = (array) ($uploads['video'] ?? []);
    $audio = (array) ($uploads['audio'] ?? []);
    $voice = (array) ($uploads['voice'] ?? []);
    $store = (array) Config::get('app.store', []);
    return (string) json_encode([
        'baseUrl'   => base_path(),
        'csrfToken' => Csrf::token(),
        'loggedIn'  => Auth::check(),
        'loginUrl'  => url('login.php'),
        'store'     => [
            'android' => (string) ($store['android'] ?? 'https://play.google.com/store/apps/details?id=com.ondsc.trevix'),
        ],
        'lang'      => locale(),
        'i18n'      => (object) Lang::clientDictionary(),
        'preview'   => Config::previewEnabled(),
        'limits'    => Config::get('app.limits'),
        'uploads'   => [
            'maxFiles' => (int) ($uploads['max_files_per_post'] ?? 10),
            'image'    => ['maxBytes' => (int) ($image['max_bytes'] ?? 0), 'mimes' => array_values((array) ($image['mimes'] ?? []))],
            'video'    => ['maxBytes' => (int) ($video['max_bytes'] ?? 0), 'mimes' => array_values((array) ($video['mimes'] ?? []))],
            'audio'    => [
                'maxBytes'   => (int) ($audio['max_bytes'] ?? 0),
                'minSeconds' => (int) ($audio['min_seconds'] ?? 0),
                'maxSeconds' => (int) ($audio['max_seconds'] ?? 0),
                'extensions' => array_values((array) ($audio['extensions'] ?? [])),
            ],
            'voice'    => [
                'maxBytes'   => (int) ($voice['max_bytes'] ?? 0),
                'minSeconds' => (int) ($voice['min_seconds'] ?? 0),
                'maxSeconds' => (int) ($voice['max_seconds'] ?? 0),
            ],
        ],
    ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT);
}
