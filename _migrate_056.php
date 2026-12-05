<?php
declare(strict_types=1);

$token = 'cl056-' . hash('sha256', 'trevix-note-story-like-notifications-056');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = file_get_contents(__DIR__ . '/database/migrations/056_note_story_like_notifications.sql');
if ($sql === false) {
    http_response_code(500);
    echo 'FAIL: no se pudo leer 056';
    exit;
}

try {
    Database::connection()->exec($sql);
    echo "056 OK\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}