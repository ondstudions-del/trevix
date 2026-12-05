<?php
declare(strict_types=1);

/** Lista uploads/ como JSON (para migración). CLI o web con token ?t=cl064-r2-list-… */
$isCli = PHP_SAPI === 'cli';
if (!$isCli) {
    $token = 'cl064-r2-list-' . hash('sha256', 'trevix-r2-list-064');
    if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
        http_response_code(404);
        exit('missing');
    }
    header('Content-Type: application/json; charset=utf-8');
}

$root = dirname(__DIR__) . '/uploads';
$items = [];
if (is_dir($root)) {
    $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
    foreach ($it as $file) {
        if (!$file->isFile()) {
            continue;
        }
        $full = str_replace('\\', '/', $file->getPathname());
        $base = str_replace('\\', '/', dirname(__DIR__));
        $rel = ltrim(substr($full, strlen($base . '/uploads/')), '/');
        if ($rel === '' || str_contains($rel, '.gitkeep')) {
            continue;
        }
        $items[] = [
            'path' => str_replace('\\', '/', $rel),
            'size_bytes' => $file->getSize(),
        ];
    }
}

echo json_encode(['total' => count($items), 'items' => $items], JSON_UNESCAPED_SLASHES);