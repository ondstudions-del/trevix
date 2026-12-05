<?php
declare(strict_types=1);

$token = 'cl040-' . hash('sha256', 'trevix-comment-media-paypal-040');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit('missing');
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Core\Database;

header('Content-Type: text/plain; charset=utf-8');

$statements = [
    'ALTER TABLE comments
        ADD COLUMN media_path VARCHAR(255) NULL AFTER gif_title,
        ADD COLUMN media_width INT UNSIGNED NULL AFTER media_path,
        ADD COLUMN media_height INT UNSIGNED NULL AFTER media_width',
    "ALTER TABLE payment_methods
        ADD COLUMN provider VARCHAR(20) NOT NULL DEFAULT 'manual' COMMENT 'manual|paypal' AFTER name",
];

$already = [1060, 1061, 1826];

try {
    $pdo = Database::connection();
    $out = [];
    foreach ($statements as $i => $sql) {
        $label = '#' . ($i + 1);
        try {
            $pdo->exec($sql);
            $out[] = "OK $label";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            $out[] = (in_array($code, $already, true) ? 'SKIP (ya aplicado)' : 'FAIL ' . $code) . " $label: " . $e->getMessage();
        }
    }
    @unlink(__FILE__);
    echo implode("\n", $out) . "\nDONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}