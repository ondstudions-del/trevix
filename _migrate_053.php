<?php
declare(strict_types=1);

$token = 'cl053-' . hash('sha256', 'trevix-playlist-cover-053');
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
    'ALTER TABLE playlists ADD COLUMN cover_path VARCHAR(500) NULL AFTER description',
    'ALTER TABLE playlists ADD COLUMN cover_custom TINYINT(1) NOT NULL DEFAULT 0 AFTER cover_path',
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
    echo "DONE playlists cover\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'ERR ' . $e->getMessage() . "\n";
}