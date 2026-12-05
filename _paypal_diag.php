<?php
declare(strict_types=1);

$token = 'cl-paypal-' . hash('sha256', 'trevix-paypal-diag-v7');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Models\AppSetting;
use Trevix\Services\PayPalSettings;

/**
 * @return array{client_id:string,secret:string,mode:string,source:string,prefix:string}
 */
function trevix_pp_cred(string $which): array
{
    if ($which === 'file') {
        $c = PayPalSettings::resolve();
        // Si el activo no es file, leer solo archivo vía reflexión del config.
        $file = (array) \Trevix\Core\Config::get('app.paypal', []);
        $cid = trim((string) ($file['client_id'] ?? ''));
        $sec = trim((string) ($file['secret'] ?? ''));
        $mode = (($file['mode'] ?? '') === 'live') ? 'live' : 'sandbox';
        return [
            'client_id' => $cid,
            'secret'    => $sec,
            'mode'      => $mode,
            'source'    => 'file',
            'prefix'    => $cid !== '' ? substr($cid, 0, 12) . '…' : '',
        ];
    }

    $cid = trim(AppSetting::get('paypal_client_id'));
    // Reutilizar decrypt del panel: guardar temporalmente no; usamos reflection-safe path.
    $ref = new ReflectionClass(PayPalSettings::class);
    $m = $ref->getMethod('decrypt');
    $m->setAccessible(true);
    $sec = (string) $m->invoke(null, AppSetting::get('paypal_secret'));
    $mode = AppSetting::get('paypal_mode') === 'live' ? 'live' : 'sandbox';
    return [
        'client_id' => $cid,
        'secret'    => $sec,
        'mode'      => $mode,
        'source'    => 'panel',
        'prefix'    => $cid !== '' ? substr($cid, 0, 12) . '…' : '',
    ];
}

/**
 * @param array{client_id:string,secret:string,mode:string} $cred
 * @return array<string,mixed>
 */
function trevix_pp_test(array $cred): array
{
    $out = [
        'prefix'          => $cred['client_id'] !== '' ? substr($cred['client_id'], 0, 12) . '…' : '',
        'client_id_len'   => strlen($cred['client_id']),
        'secret_len'      => strlen($cred['secret']),
        'client_eq_secret'=> $cred['client_id'] !== '' && $cred['client_id'] === $cred['secret'],
        'mode'            => $cred['mode'],
        'oauth'           => null,
        'create_usd'      => null,
    ];
    if ($cred['client_id'] === '' || $cred['secret'] === '') {
        $out['error'] = 'faltan credenciales';
        return $out;
    }
    if ($out['client_eq_secret']) {
        $out['error'] = 'secret igual a client_id';
        return $out;
    }

    $base = $cred['mode'] === 'live' ? 'https://api-m.paypal.com' : 'https://api-m.sandbox.paypal.com';
    $ch = curl_init($base . '/v1/oauth2/token');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_USERPWD        => $cred['client_id'] . ':' . $cred['secret'],
        CURLOPT_POSTFIELDS     => 'grant_type=client_credentials',
        CURLOPT_HTTPHEADER     => ['Accept: application/json'],
        CURLOPT_TIMEOUT        => 30,
    ]);
    $raw = curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    $oauth = json_decode((string) $raw, true);
    $tok = is_array($oauth) ? (string) ($oauth['access_token'] ?? '') : '';
    $out['oauth'] = [
        'http'   => $code,
        'ok'     => $tok !== '',
        'app_id' => is_array($oauth) ? ($oauth['app_id'] ?? null) : null,
    ];
    if ($tok === '') {
        $out['oauth']['body'] = is_array($oauth) ? $oauth : ['raw' => mb_substr((string) $raw, 0, 300)];
        return $out;
    }

    $payload = json_encode([
        'intent' => 'CAPTURE',
        'purchase_units' => [[
            'reference_id' => 'diag-' . $cred['source'] . '-' . date('His'),
            'amount'       => ['currency_code' => 'USD', 'value' => '1.00'],
        ]],
        'application_context' => [
            'brand_name'          => 'TREVIX',
            'user_action'         => 'PAY_NOW',
            'shipping_preference' => 'NO_SHIPPING',
            'return_url'          => absolute_url('paypal-return.php'),
            'cancel_url'          => absolute_url('paypal-return.php') . '?cancel=1',
        ],
    ], JSON_THROW_ON_ERROR);

    $ch = curl_init($base . '/v2/checkout/orders');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_HEADER         => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => $payload,
        CURLOPT_HTTPHEADER     => [
            'Content-Type: application/json',
            'Authorization: Bearer ' . $tok,
            'Prefer: return=representation',
            'PayPal-Request-Id: ' . bin2hex(random_bytes(12)),
        ],
        CURLOPT_TIMEOUT => 45,
    ]);
    $raw = curl_exec($ch);
    $http = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $hs = (int) curl_getinfo($ch, CURLINFO_HEADER_SIZE);
    curl_close($ch);
    $hdr = substr((string) $raw, 0, $hs);
    $body = substr((string) $raw, $hs);
    $data = json_decode($body, true);
    if (!is_array($data)) {
        $data = ['raw' => mb_substr($body, 0, 400)];
    }
    preg_match('/paypal-debug-id:\s*(\S+)/i', $hdr, $m1);
    preg_match('/caller_acct_num:\s*(\S+)/i', $hdr, $m2);
    $detail0 = is_array($data['details'][0] ?? null) ? $data['details'][0] : [];
    $out['create_usd'] = [
        'http'            => $http,
        'ok'              => $http >= 200 && $http < 300,
        'id'              => $data['id'] ?? null,
        'status'          => $data['status'] ?? null,
        'issue'           => $detail0['issue'] ?? null,
        'description'     => $detail0['description'] ?? null,
        'debug_id'        => $m1[1] ?? ($data['debug_id'] ?? null),
        'caller_acct_num' => $m2[1] ?? null,
    ];
    return $out;
}

$active = PayPalSettings::resolve();
$file = trevix_pp_cred('file');
$panel = trevix_pp_cred('panel');

$out = [
    'diag'            => 'v7',
    'active_source'   => $active['source'],
    'active_mode'     => $active['mode'],
    'active_prefix'   => $active['client_id'] !== '' ? substr($active['client_id'], 0, 12) . '…' : '',
    'same_client_ids' => $file['client_id'] !== '' && $file['client_id'] === $panel['client_id'],
    'file'            => trevix_pp_test(array_merge($file, ['source' => 'file'])),
    'panel'           => trevix_pp_test(array_merge($panel, ['source' => 'panel'])),
    'hint'            => null,
];

$fileOk = !empty($out['file']['create_usd']['ok']);
$panelOk = !empty($out['panel']['create_usd']['ok']);
if ($panelOk && !$fileOk) {
    $out['hint'] = 'El panel SÍ crea órdenes Live; el archivo paypal.credentials.php (prioridad) está con otra app restringida. Hay que desactivar el archivo para usar el panel.';
} elseif ($fileOk) {
    $out['hint'] = 'Las credenciales de archivo ya crean órdenes correctamente.';
} elseif ($panelOk === false && $fileOk === false) {
    $out['hint'] = 'Ni archivo ni panel pueden crear órdenes Live (PAYEE_ACCOUNT_RESTRICTED u otro error). Revisa con PayPal usando los debug_id.';
}

echo json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
