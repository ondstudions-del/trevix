<?php
declare(strict_types=1);

/**
 * Borra mensajes falsos de «gracias» que reenviaban el regalo como si lo mandara el destinatario.
 * (context «gift_thanks» no existe en el ENUM de messages.context; quedó NULL/vacío + gift_send_id.)
 */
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
    // Mensajes con el mismo gift_send_id enviados por quien RECIBIÓ el regalo (no el remitente real).
    $n = $pdo->exec(
        "DELETE m FROM messages m
         INNER JOIN gift_sends gs ON gs.id = m.gift_send_id
         WHERE m.sender_id = gs.recipient_id
           AND (gs.message_id IS NULL OR m.id <> gs.message_id)"
    );
    $n2 = $pdo->exec(
        "DELETE FROM messages
         WHERE context = 'gift_thanks'"
    );
    echo "OK: eliminados {$n} mensajes invertidos de regalo; {$n2} con context gift_thanks.\n";
    @unlink(__FILE__);
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage() . "\n";
}
