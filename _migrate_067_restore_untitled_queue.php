<?php
declare(strict_types=1);

/**
 * Deshace el ocultamiento masivo de 066 en la cola del panel.
 * La biblioteca pública sigue excluyendo «Sonido original» / sin portada vía Song::libraryEligibleSql.
 * Solo restaura originales sin título propio (no toca retiradas de canciones TREVIX con título).
 */
$token = 'cl067-' . hash('sha256', 'trevix-restore-untitled-queue-067');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');

use Trevix\Core\Database;

try {
    $pdo = Database::connection();
    $n = $pdo->exec(
        "UPDATE songs SET library_hidden = 0
         WHERE source = 'original'
           AND library_hidden = 1
           AND status IN ('published', 'withdrawn')
           AND (TRIM(COALESCE(title, '')) = ''
                OR LOWER(TRIM(title)) IN ('sonido original', 'original sound'))"
    );
    echo "OK: restaurados en cola {$n} sonidos sin título (siguen fuera de biblioteca pública sin título+portada).\n";
    @unlink(__FILE__);
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}