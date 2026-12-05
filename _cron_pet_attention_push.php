<?php
declare(strict_types=1);

/**
 * Cron: avisos de atención de mascota (~cada 6 h por pareja elegible).
 * Hostinger: cada hora, p. ej.
 *   wget -q -O - "https://trevix.ond-s.com/_cron_pet_attention_push.php?t=TOKEN"
 */
$token = 'cl073-' . hash('sha256', 'trevix-pet-attention-push-073');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Services\PetAttentionPushService;

try {
    $stats = PetAttentionPushService::run();
    echo 'OK sent=' . $stats['sent'] . ' skipped=' . $stats['skipped'] . ' scanned=' . $stats['scanned'] . "\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}
