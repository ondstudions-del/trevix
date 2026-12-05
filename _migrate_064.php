<?php
declare(strict_types=1);

$token = 'cl064-' . hash('sha256', 'trevix-library-hidden-064');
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
    "ALTER TABLE songs ADD COLUMN library_hidden TINYINT(1) NOT NULL DEFAULT 0 COMMENT 'No aparece en biblioteca; sigue sonando donde ya se usó' AFTER uses_count",
    "UPDATE songs SET library_hidden = 1 WHERE status = 'removed'",
    "UPDATE songs SET status = 'published' WHERE status = 'removed'",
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
    echo 'ERROR: ' . $e->getMessage() . "\n";
}