<?php
declare(strict_types=1);

/**
 * Cron: sugerencias de amistad y comunidades (máx. ~1 aviso por usuario cada 36 h, alternando tipo).
 * Hostinger / hPanel: programar 1× al día, p. ej.
 *   wget -q -O - "https://treviix.app/_cron_suggestion_push.php?t=TOKEN"
 * El token es cl060- + SHA256('trevix-suggestion-push-060') (mismo secreto que _migrate_060.php).
 */
$token = 'cl060-' . hash('sha256', 'trevix-suggestion-push-060');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Services\SuggestionPushService;

try {
    $stats = SuggestionPushService::run();
    echo 'OK friend=' . $stats['friend'] . ' community=' . $stats['community']
        . ' sent=' . $stats['sent'] . ' skipped=' . $stats['skipped'] . "\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}