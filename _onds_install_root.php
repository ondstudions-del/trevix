<?php
declare(strict_types=1);

$token = 'cl063r-' . hash('sha256', 'onds-install-root-2026');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

$bootstrap = __DIR__ . '/onds-root-bootstrap';
$root = realpath(dirname(__DIR__)) ?: dirname(__DIR__);
if (!is_dir($bootstrap)) {
    http_response_code(500);
    echo "Falta onds-root-bootstrap en trevix\n";
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$pairs = [
    'index.php'  => $bootstrap . '/index.php',
    '.htaccess'  => $bootstrap . '/.htaccess',
];

foreach ($pairs as $name => $src) {
    if (!is_file($src)) {
        echo "MISSING src: $name\n";
        continue;
    }
    $dst = $root . DIRECTORY_SEPARATOR . $name;
    if (!@copy($src, $dst)) {
        echo "FAIL copy: $name -> $dst\n";
        continue;
    }
    echo "OK $name (" . (string) filesize($dst) . " bytes) -> public_html/$name\n";
}

echo "INSTALL ROOT OK\n";