<?php
declare(strict_types=1);

/**
 * Plantilla: copiar a public_html/trevix/_ix_ops.php, ejecutar con ?t=TOKEN&fix=1&probe=1 y borrar.
 * TOKEN = 'clix-' . hash('sha256', 'trevix-ix-ops-2026')
 */
$token = 'clix-' . hash('sha256', 'trevix-ix-ops-2026');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Models\AppSetting;
use Trevix\Models\Support;
use Trevix\Services\Gemini;
use Trevix\Services\Ix;

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

$fix = isset($_GET['fix']) && $_GET['fix'] !== '0';
$report = ['ok' => true, 'fix' => $fix];

if ($fix) {
    $created = Support::ensureAccount();
    $report['support_account'] = $created !== null ? ['id' => (int) $created['id'], 'username' => $created['username']] : null;
    foreach (['ix_replies' => '1', 'ix_welcome' => '1'] as $key => $val) {
        if (AppSetting::get($key) === '0') {
            AppSetting::set($key, $val);
            $report['enabled'][$key] = true;
        }
    }
    if (in_array(AppSetting::get('ix_model'), ['', 'gemini-flash-lite-latest', 'gemini-3.6-flash'], true)) {
        AppSetting::set('ix_model', 'gemini-3.5-flash-lite');
        $report['ix_model'] = 'gemini-3.5-flash-lite';
    }
}

$account = Support::account();
$report['gemini'] = ['configured' => Gemini::configured(), 'hint' => Gemini::keyHint()];
$report['ix'] = ['replies' => Ix::repliesOn(), 'welcome' => Ix::welcomeOn(), 'model' => Ix::model()];
$report['support'] = $account !== null ? ['id' => (int) $account['id'], 'username' => $account['username']] : null;

if (Gemini::configured() && isset($_GET['probe']) && $_GET['probe'] !== '0') {
    try {
        $report['probe'] = Ix::testConnection();
    } catch (Throwable $e) {
        $report['ok'] = false;
        $report['probe_error'] = $e->getMessage();
    }
}

echo json_encode($report, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);