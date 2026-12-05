<?php
declare(strict_types=1);

$token = 'cl061-' . hash('sha256', 'trevix-michael-ai-061');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/061_michael_ai.sql');
if ($sql === false || trim($sql) === '') {
    http_response_code(500);
    echo "061 missing SQL\n";
    exit;
}

try {
    foreach (array_filter(array_map('trim', preg_split('/;\s*\n/', $sql))) as $stmt) {
        if ($stmt === '') {
            continue;
        }
        // Quitar líneas de comentario iniciales sin descartar el SQL útil del bloque.
        $lines = preg_split('/\R/', $stmt) ?: [];
        $kept = [];
        foreach ($lines as $line) {
            if (trim($line) === '' && $kept === []) {
                continue;
            }
            if (str_starts_with(ltrim($line), '--') && $kept === []) {
                continue;
            }
            $kept[] = $line;
        }
        $stmt = trim(implode("\n", $kept));
        if ($stmt === '' || str_starts_with($stmt, '--')) {
            continue;
        }
        try {
            Database::connection()->exec($stmt);
        } catch (Throwable $e) {
            $msg = $e->getMessage();
            if (str_contains($msg, 'Duplicate column') || str_contains($msg, 'already exists')) {
                echo "061 skip: " . $msg . "\n";
                continue;
            }
            throw $e;
        }
    }
    echo "061 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo '061 FAIL: ' . $e->getMessage();
}
