<?php
declare(strict_types=1);

$token = 'cl064-r2-smoke-' . hash('sha256', 'trevix-r2-smoke');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Config;
use Trevix\Services\ObjectStorage;

Config::load(__DIR__ . '/config');
header('Content-Type: text/plain; charset=utf-8');

if (!ObjectStorage::usesR2()) {
    exit("usesR2=false\n");
}

$rel = 'uploads/.smoke-' . gmdate('YmdHis') . '.txt';
$path = BASE_PATH . '/' . $rel;
@mkdir(dirname($path), 0755, true);
file_put_contents($path, 'smoke ' . gmdate(DATE_ATOM));

try {
    ObjectStorage::mirror($rel, 'text/plain');
    echo "OK mirrored $rel\n";
    echo 'CDN sample: ' . \absolute_url($rel) . "\n";
} catch (Throwable $e) {
    echo 'ERR: ' . $e->getMessage() . "\n";
}