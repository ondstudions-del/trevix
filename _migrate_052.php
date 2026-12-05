<?php
declare(strict_types=1);

$token = 'cl052-' . hash('sha256', 'trevix-live-adult-audience-052');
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
    "ALTER TABLE live_sessions ADD COLUMN is_adult TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'Contenido para adultos (+18)' AFTER live_mode",
    'CREATE TABLE IF NOT EXISTS live_session_audience (
        session_id BIGINT UNSIGNED NOT NULL,
        user_id    INT UNSIGNED    NOT NULL,
        joined_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
        last_seen  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (session_id, user_id),
        KEY idx_live_audience_seen (session_id, last_seen)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci',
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