<?php
declare(strict_types=1);

/**
 * Puerta de treviix.app: ejecuta y sirve los mismos archivos que trevix.ond-s.com
 * (Hostinger no permite symlink()/link() en PHP).
 */
$root = '/home/u762375443/domains/ond-s.com/public_html/trevix';
$uri = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
$uri = str_replace('\\', '/', $uri);

if (!is_dir($root)) {
    http_response_code(500);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'TREVIX root missing';
    exit;
}

// Igual que el .htaccess del sitio: carpetas internas no se sirven.
if (preg_match('#^/(app|config|database|storage|docs)(/|$)#', $uri)) {
    http_response_code(403);
    exit;
}

if ($uri === '/' || $uri === '') {
    chdir($root);
    require $root . '/index.php';
    exit;
}

if (preg_match('#^/api/v1(/|$)#', $uri)) {
    chdir($root);
    require $root . '/api/v1/index.php';
    exit;
}

if ($uri === '/.well-known/assetlinks.json' || $uri === '/assetlinks.json') {
    chdir($root);
    require $root . '/asset-links.php';
    exit;
}

if ($uri === '/.well-known/apple-app-site-association' || $uri === '/apple-app-site-association') {
    chdir($root);
    require $root . '/app-site-association.php';
    exit;
}

// SEO: robots.txt / sitemap.xml → PHP en el árbol TREVIX
if ($uri === '/robots.txt') {
    chdir($root);
    require $root . '/robots.php';
    exit;
}
if ($uri === '/sitemap.xml') {
    chdir($root);
    require $root . '/sitemap.php';
    exit;
}

$target = realpath($root . $uri);
$rootReal = realpath($root);
if ($target === false || $rootReal === false || !str_starts_with($target, $rootReal)) {
    http_response_code(404);
    exit;
}

if (is_dir($target)) {
    $index = $target . DIRECTORY_SEPARATOR . 'index.php';
    if (!is_file($index)) {
        http_response_code(403);
        exit;
    }
    $target = $index;
}

if (str_ends_with(strtolower($target), '.php')) {
    chdir(dirname($target));
    require $target;
    exit;
}

$ext = strtolower(pathinfo($target, PATHINFO_EXTENSION));
$types = [
    'css' => 'text/css; charset=utf-8',
    'js' => 'application/javascript; charset=utf-8',
    'json' => 'application/json',
    'svg' => 'image/svg+xml',
    'png' => 'image/png',
    'jpg' => 'image/jpeg',
    'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'woff2' => 'font/woff2',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'mp4' => 'video/mp4',
    'webm' => 'video/webm',
    'txt' => 'text/plain; charset=utf-8',
    'xml' => 'application/xml',
    'ico' => 'image/x-icon',
];
header('Content-Type: ' . ($types[$ext] ?? 'application/octet-stream'));
header('Content-Length: ' . (string) filesize($target));
if (in_array($ext, ['css', 'js', 'svg', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'woff2'], true)) {
    header('Cache-Control: public, max-age=2592000');
}
readfile($target);
