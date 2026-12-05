<?php
declare(strict_types=1);

$token = 'cl046-' . hash('sha256', 'trevix-suscripcion-reembolsos-046');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Core\Database;

$statements = [
    "ALTER TABLE wallet_transactions
        MODIFY COLUMN type ENUM(
            'topup', 'subscription', 'earning', 'withdrawal', 'withdrawal_refund', 'adjustment',
            'gift_purchase', 'gift_received', 'ad_payment', 'ad_refund', 'subscription_refund'
        ) NOT NULL",
    "ALTER TABLE collaborator_subscriptions
        ADD COLUMN refunded_cents INT UNSIGNED NOT NULL DEFAULT 0 AFTER earning_cents",
    "ALTER TABLE collaborator_subscriptions
        ADD COLUMN revoked_at DATETIME NULL DEFAULT NULL AFTER expires_at",
];

$already = [1060, 1061, 1050, 1826];
try {
    $pdo = Database::connection();
    foreach ($statements as $i => $sql) {
        try {
            $pdo->exec($sql);
            echo 'OK #' . ($i + 1) . "\n";
        } catch (PDOException $e) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            if (in_array($code, $already, true)) {
                echo 'SKIP #' . ($i + 1) . ': ' . $e->getMessage() . "\n";
                continue;
            }
            throw $e;
        }
    }
    @unlink(__FILE__);
    echo "DONE\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
