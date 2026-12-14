<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');
$token = (string) ($_GET['t'] ?? '');
if ($token !== 'cl075-live-announce-a7c4e91f2b680d35e8f1a0c6d4b2973e5f1a8c0d2e4b6f8a0b2c4') {
    http_response_code(403);
    exit("Forbidden\n");
}

try {
    $pdo = Database::connection();
    $hasCol = (bool) $pdo->query(
        "SELECT 1 FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'live_sessions' AND COLUMN_NAME = 'announce_post_id'
         LIMIT 1"
    )->fetchColumn();
    if (!$hasCol) {
        $pdo->exec(
            "ALTER TABLE live_sessions
             ADD COLUMN announce_post_id BIGINT UNSIGNED NULL COMMENT 'Post del feed que anuncia el live (se borra al terminar)'
             AFTER gifts_total_cents"
        );
        echo "OK column live_sessions.announce_post_id\n";
    } else {
        echo "SKIP column announce_post_id\n";
    }

    $hasIdx = (bool) $pdo->query(
        "SELECT 1 FROM information_schema.STATISTICS
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'live_sessions' AND INDEX_NAME = 'idx_live_announce_post'
         LIMIT 1"
    )->fetchColumn();
    if (!$hasIdx) {
        $pdo->exec('ALTER TABLE live_sessions ADD KEY idx_live_announce_post (announce_post_id)');
        echo "OK index idx_live_announce_post\n";
    } else {
        echo "SKIP index\n";
    }

    $colType = (string) $pdo->query(
        "SELECT COLUMN_TYPE FROM information_schema.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'notifications' AND COLUMN_NAME = 'type'
         LIMIT 1"
    )->fetchColumn();
    if ($colType !== '' && !str_contains($colType, "'live_started'")) {
        if (!preg_match("/^enum\\((.*)\\)$/i", $colType, $m)) {
            throw new RuntimeException('No se pudo leer ENUM notifications.type');
        }
        $newType = 'enum(' . $m[1] . ",'live_started')";
        $pdo->exec('ALTER TABLE notifications MODIFY type ' . $newType . ' NOT NULL');
        echo "OK notifications.type + live_started\n";
    } else {
        echo "SKIP live_started enum\n";
    }

    echo "DONE 075\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
