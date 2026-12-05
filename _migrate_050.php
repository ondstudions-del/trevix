<?php
declare(strict_types=1);

$token = 'cl050-' . hash('sha256', 'trevix-livekit-live-ux-050');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$already = [1050, 1060, 1061, 1826];
$sqls = [
    'ALTER TABLE live_sessions ADD COLUMN likes_count INT UNSIGNED NOT NULL DEFAULT 0 AFTER title',
    'ALTER TABLE live_sessions ADD COLUMN viewers_peak INT UNSIGNED NOT NULL DEFAULT 0 AFTER likes_count',
    "CREATE TABLE IF NOT EXISTS live_session_messages (
        id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        session_id BIGINT UNSIGNED NOT NULL,
        user_id INT UNSIGNED NOT NULL,
        body VARCHAR(280) NOT NULL,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id),
        KEY idx_live_msg_session (session_id, id),
        KEY idx_live_msg_user (user_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
    "ALTER TABLE gift_sends MODIFY COLUMN context ENUM('profile','message','post','story','live') NOT NULL DEFAULT 'profile'",
    'ALTER TABLE gift_sends ADD COLUMN live_session_id BIGINT UNSIGNED NULL AFTER story_id',
];

try {
    $pdo = Database::connection();
    foreach ($sqls as $i => $sql) {
        try {
            $pdo->exec($sql);
            echo 'OK #' . ($i + 1) . "\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo 'SKIP #' . ($i + 1) . "\n";
            } else {
                throw $e;
            }
        }
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
