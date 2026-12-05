<?php
declare(strict_types=1);

$token = 'cl066-' . hash('sha256', 'trevix-library-originals-cover-066');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');

use Trevix\Core\Database;
use Trevix\Models\Song;

try {
    $pdo = Database::connection();
    $titles = implode("','", ['sonido original', 'original sound']);
    $n = $pdo->exec(
        "UPDATE songs SET library_hidden = 1
         WHERE source = 'original' AND status IN ('published', 'withdrawn') AND library_hidden = 0
         AND (
            TRIM(COALESCE(title, '')) = ''
            OR LOWER(TRIM(title)) IN ('{$titles}')
            OR cover_custom = 0
            OR TRIM(COALESCE(cover_path, '')) = ''
         )"
    );
    echo "OK: ocultos en biblioteca {$n} sonidos originales sin título/portada de equipo.\n";
    @unlink(__FILE__);
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}