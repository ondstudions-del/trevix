<?php
declare(strict_types=1);

/**
 * Sube a R2 los archivos existentes en uploads/ (ejecutar en el servidor con r2.credentials.php).
 *   php bin/mirror-uploads-to-r2.php
 */

require dirname(__DIR__) . '/app/bootstrap.php';

use Trevix\Core\Config;
use Trevix\Services\ObjectStorage;

Config::load(dirname(__DIR__) . '/config');

if (!ObjectStorage::usesR2()) {
    fwrite(STDERR, "R2 no configurado (config/r2.credentials.php).\n");
    exit(1);
}

$root = BASE_PATH . '/uploads';
if (!is_dir($root)) {
    echo "No hay carpeta uploads/.\n";
    exit(0);
}

$done = 0;
$errors = 0;
$it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
foreach ($it as $file) {
    if (!$file->isFile()) {
        continue;
    }
    $full = str_replace('\\', '/', $file->getPathname());
    $base = str_replace('\\', '/', BASE_PATH);
    if (!str_starts_with($full, $base . '/')) {
        continue;
    }
    $relative = ltrim(substr($full, strlen($base)), '/');
    try {
        ObjectStorage::mirror($relative);
        $done++;
        if ($done % 50 === 0) {
            echo "… $done\n";
        }
    } catch (Throwable $e) {
        $errors++;
        fwrite(STDERR, $relative . ': ' . $e->getMessage() . "\n");
    }
}

echo "Listo: $done archivos, $errors errores.\n";