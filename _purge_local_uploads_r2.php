<?php
declare(strict_types=1);

/** Borra copias locales en uploads/ si el objeto existe en el CDN R2. */
$token = 'cl064-r2-purge-' . hash('sha256', 'trevix-r2-purge-local-064');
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
    exit("R2 no configurado.\n");
}

$cdn = ObjectStorage::cdnUrl();
if ($cdn === '') {
    exit("Sin cdn_url.\n");
}

$root = BASE_PATH . '/uploads';
if (!is_dir($root)) {
    exit("No hay uploads/.\n");
}

$dry = isset($_GET['dry']);
$offset = max(0, (int) ($_GET['offset'] ?? 0));
$limit = min(200, max(1, (int) ($_GET['limit'] ?? 40)));
$seen = 0;
$removed = 0;
$missing = 0;
$errors = 0;

$it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
foreach ($it as $file) {
    if (!$file->isFile()) {
        continue;
    }
    $name = $file->getFilename();
    if ($name === '.htaccess' || $name === '.gitkeep') {
        continue;
    }
    if ($seen++ < $offset) {
        continue;
    }
    $full = str_replace('\\', '/', $file->getPathname());
    $base = str_replace('\\', '/', BASE_PATH);
    $relative = ltrim(substr($full, strlen($base)), '/');
    if (!ObjectStorage::isPublicUploadPath($relative)) {
        continue;
    }

    $url = $cdn . '/' . $relative;
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_NOBODY => true,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 30,
        CURLOPT_FOLLOWLOCATION => true,
    ]);
    curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($code < 200 || $code >= 300) {
        $missing++;
        echo "SKIP (CDN $code) $relative\n";
        continue;
    }
    if ($dry) {
        echo "DRY rm $relative\n";
        $removed++;
        continue;
    }
    if (@unlink($full)) {
        $removed++;
    } else {
        $errors++;
        echo "ERR unlink $relative\n";
    }
    if ($removed + $missing + $errors >= $limit) {
        echo 'MORE offset=' . $seen . "\n";
        exit(0);
    }
}

echo "OK purge: removed=$removed cdn_missing=$missing errors=$errors dry=" . ($dry ? '1' : '0') . "\n";