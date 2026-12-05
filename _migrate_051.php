<?php
declare(strict_types=1);

$token = 'cl051-' . hash('sha256', 'trevix-live-stream-setup-051');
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
    'ALTER TABLE live_sessions ADD COLUMN description TEXT NULL AFTER title',
    'ALTER TABLE live_sessions ADD COLUMN hashtags VARCHAR(255) NULL AFTER description',
    'ALTER TABLE live_sessions ADD COLUMN category VARCHAR(64) NULL AFTER hashtags',
    'ALTER TABLE live_sessions ADD COLUMN cover_url VARCHAR(512) NULL AFTER category',
    "ALTER TABLE live_sessions ADD COLUMN live_mode ENUM('camera','voice_chat') NOT NULL DEFAULT 'camera' AFTER cover_url",
    'ALTER TABLE live_sessions ADD COLUMN gifts_total_cents INT UNSIGNED NOT NULL DEFAULT 0 AFTER viewers_peak',
    'ALTER TABLE live_sessions ADD COLUMN unique_viewers INT UNSIGNED NOT NULL DEFAULT 0 AFTER gifts_total_cents',
    'ALTER TABLE live_sessions ADD COLUMN join_count INT UNSIGNED NOT NULL DEFAULT 0 AFTER unique_viewers',
    "ALTER TABLE users MODIFY COLUMN creator_category ENUM('music_artist','influencer','blogger','developer','stream','other') NULL",
    "CREATE TABLE IF NOT EXISTS live_session_speakers (
        session_id BIGINT UNSIGNED NOT NULL,
        user_id INT UNSIGNED NOT NULL,
        status ENUM('invited','active','removed') NOT NULL DEFAULT 'invited',
        PRIMARY KEY (session_id, user_id),
        KEY idx_live_speaker_user (user_id, status)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci",
    'ALTER TABLE live_session_messages ADD COLUMN reply_to_id BIGINT UNSIGNED NULL AFTER body',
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