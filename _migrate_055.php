<?php
declare(strict_types=1);

$token = 'cl055-' . hash('sha256', 'trevix-live-obs-overlay-055');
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
    <<<'SQL'
CREATE TABLE IF NOT EXISTS live_obs_staging (
    host_user_id    BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    room_name       VARCHAR(128)    NOT NULL,
    obs_ingress_id  VARCHAR(64)     NULL,
    obs_rtmp_url    VARCHAR(512)    NULL,
    obs_stream_key  VARCHAR(256)    NULL,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_live_obs_staging_host FOREIGN KEY (host_user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
SQL,
    'ALTER TABLE live_sessions ADD COLUMN obs_overlay_token VARCHAR(64) NULL AFTER obs_stream_key',
];

try {
    $pdo = Database::connection();
    foreach ($sqls as $sql) {
        try {
            $pdo->exec($sql);
            echo "OK: $sql\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo "SKIP ($code): $sql\n";
                continue;
            }
            throw $e;
        }
    }
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}