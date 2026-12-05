<?php
declare(strict_types=1);

$token = 'cl063p-' . hash('sha256', 'onds-prune-public-2026');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

// Archivo en public_html/trevix → raíz del sitio = public_html
$root = realpath(dirname(__DIR__)) ?: dirname(__DIR__);
if (!is_dir($root . DIRECTORY_SEPARATOR . 'trevix' . DIRECTORY_SEPARATOR . 'app')) {
    http_response_code(500);
    echo "No se detectó public_html/trevix\n";
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$keepDirs = ['trevix', 'ipa', 'store', 'splivmax', 'logs', '.', '..'];
$removeDirs = ['ooodaaa', 'companion', 'lunafest', 'apis', 'includes', 'config', 'data', 'scripts', 'backups'];
$removeFiles = ['router.php', 'ond.zip', 'README.md', '.env.example', '.gitignore', '.env'];

function onds_rrmdir(string $dir): void
{
    if (!is_dir($dir)) {
        return;
    }
    $items = scandir($dir);
    if ($items === false) {
        return;
    }
    foreach ($items as $item) {
        if ($item === '.' || $item === '..') {
            continue;
        }
        $path = $dir . DIRECTORY_SEPARATOR . $item;
        if (is_dir($path)) {
            onds_rrmdir($path);
        } else {
            @unlink($path);
        }
    }
    @rmdir($dir);
}

foreach ($removeFiles as $file) {
    $path = $root . DIRECTORY_SEPARATOR . $file;
    if (is_file($path)) {
        if (@unlink($path)) {
            echo "DEL file: $file\n";
        } else {
            echo "FAIL file: $file\n";
        }
    }
}

foreach ($removeDirs as $dir) {
    if (in_array($dir, $keepDirs, true)) {
        continue;
    }
    $path = $root . DIRECTORY_SEPARATOR . $dir;
    if (is_dir($path)) {
        onds_rrmdir($path);
        echo is_dir($path) ? "FAIL dir: $dir\n" : "DEL dir: $dir\n";
    }
}

echo "PRUNE OK root=$root\n";
echo "Conservados: trevix, ipa, store, splivmax, logs\n";