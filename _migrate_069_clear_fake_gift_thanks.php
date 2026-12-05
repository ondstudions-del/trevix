<?php
declare(strict_types=1);

/** Borra mensajes falsos de «gracias» que reenviaban el regalo como si lo mandara el destinatario. */
$token = 'cl069-' . hash('sha256', 'trevix-clear-fake-gift-thanks-069');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');

use Trevix\Core\Database;

try {
    $pdo = Database::connection();
    $n = $pdo->exec(
        "DELETE FROM messages
         WHERE context = 'gift_thanks'
           AND gift_send_id IS NOT NULL"
    );
    echo "OK: eliminados {$n} mensajes falsos de agradecimiento con regalo.\n";
    @unlink(__FILE__);
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
