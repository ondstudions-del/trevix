<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl071-notifications-index-8f3a2b1c9d4e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f8') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $exists = (int) $pdo->query(
        "SELECT COUNT(*) FROM information_schema.statistics
         WHERE table_schema = DATABASE() AND table_name = 'notifications' AND index_name = 'idx_notifications_user_id'"
    )->fetchColumn();
    if ($exists > 0) {
        echo "OK already indexed\n";
        exit;
    }
    $pdo->exec('ALTER TABLE notifications ADD KEY idx_notifications_user_id (user_id, id)');
    echo "OK idx_notifications_user_id created\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'ERROR ' . $e->getMessage() . "\n";
}
