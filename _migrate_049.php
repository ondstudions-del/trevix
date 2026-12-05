<?php
declare(strict_types=1);

$token = 'cl049-' . hash('sha256', 'trevix-oauth-secret-enc-049');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$sql = 'ALTER TABLE oauth_apps ADD COLUMN client_secret_enc TEXT NULL AFTER client_secret_hash';
$already = [1050, 1060, 1061, 1826];
try {
    $pdo = Database::connection();
    try {
        $pdo->exec($sql);
        echo "OK #1\n";
    } catch (PDOException $e) {
        $code = (int) ($e->errorInfo[1] ?? 0);
        if (in_array($code, $already, true)) {
            echo "SKIP #1\n";
        } else {
            throw $e;
        }
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
