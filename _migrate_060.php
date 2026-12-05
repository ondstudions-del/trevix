<?php
declare(strict_types=1);

$token = 'cl060-' . hash('sha256', 'trevix-suggestion-push-060');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/060_suggestion_push.sql');
if ($sql === false || trim($sql) === '') {
    http_response_code(500);
    echo "060 missing SQL\n";
    exit;
}

try {
    foreach (array_filter(array_map('trim', preg_split('/;\s*\n/', $sql))) as $stmt) {
        if ($stmt !== '') {
            Database::connection()->exec($stmt);
        }
    }
    echo "060 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo '060 FAIL: ' . $e->getMessage();
}