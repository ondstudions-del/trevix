<?php
declare(strict_types=1);

/** Migra uploads/ locales a R2. Ejecutar una vez: ?_migrate_r2_mirror.php&t=… */
$token = 'cl064-r2-' . hash('sha256', 'trevix-r2-mirror-064');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

set_time_limit(0);
require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Config;
use Trevix\Services\ObjectStorage;

Config::load(__DIR__ . '/config');
header('Content-Type: text/plain; charset=utf-8');

if (!ObjectStorage::usesR2()) {
    exit("R2 no configurado (config/r2.credentials.php).\n");
}

$root = BASE_PATH . '/uploads';
if (!is_dir($root)) {
    exit("No hay uploads/.\n");
}

$offset = max(0, (int) ($_GET['offset'] ?? 0));
$limit = min(500, max(1, (int) ($_GET['limit'] ?? 80)));
$minBytes = max(0, (int) ($_GET['min_bytes'] ?? 0));
$done = 0;
$errors = 0;
$seen = 0;
$it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
foreach ($it as $file) {
    if (!$file->isFile()) {
        continue;
    }
    $name = $file->getFilename();
    if ($name === '.htaccess' || $name === '.gitkeep') {
        continue;
    }
    if ($minBytes > 0 && $file->getSize() < $minBytes) {
        continue;
    }
    if ($seen++ < $offset) {
        continue;
    }
    $full = str_replace('\\', '/', $file->getPathname());
    $base = str_replace('\\', '/', BASE_PATH);
    $relative = ltrim(substr($full, strlen($base)), '/');
    try {
        ObjectStorage::mirrorStrict($relative);
        $done++;
    } catch (Throwable $e) {
        $errors++;
        echo "ERR $relative: {$e->getMessage()}\n";
    }
    if ($done + $errors >= $limit) {
        echo 'MORE offset=' . $seen . "\n";
        exit(0);
    }
}

echo "OK mirror: $done archivos, $errors errores.\n";
echo 'CDN: ' . ObjectStorage::cdnUrl() . "\n";