<?php
declare(strict_types=1);

$token = 'cl054-' . hash('sha256', 'trevix-live-obs-ingress-054');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$already = [1060, 1061, 1826];
$sqls = [
    "ALTER TABLE live_sessions MODIFY COLUMN live_mode ENUM('camera','voice_chat','obs') NOT NULL DEFAULT 'camera'",
    'ALTER TABLE live_sessions ADD COLUMN obs_ingress_id VARCHAR(64) NULL COMMENT \'Ingress LiveKit\' AFTER live_mode',
    'ALTER TABLE live_sessions ADD COLUMN obs_rtmp_url VARCHAR(512) NULL AFTER obs_ingress_id',
    'ALTER TABLE live_sessions ADD COLUMN obs_stream_key VARCHAR(256) NULL AFTER obs_rtmp_url',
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