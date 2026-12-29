<?php
declare(strict_types=1);

/**
 * Cron: sugerencias de publicaciones, personas, grupos y comunidades (límites en SuggestionPushService).
 * Hostinger / hPanel: 0 12,15,18,21,0 * * * (UTC: de 7:00 a 19:00 en UTC-5), p. ej.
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
    echo 'OK birthdays=' . \Trevix\Services\BirthdayService::run(500) . "\n";
} catch (Throwable $e) {
    error_log('[trevix] birthdays: ' . $e->getMessage());
}

try {
    $stats = SuggestionPushService::run();
    echo 'OK post=' . $stats['post'] . ' friend=' . $stats['friend']
        . ' group=' . $stats['group'] . ' community=' . $stats['community']
        . ' followup=' . ($stats['followup'] ?? 0)
        . ' sent=' . $stats['sent'] . ' skipped=' . $stats['skipped'] . "\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo 'FAIL: ' . $e->getMessage();
}