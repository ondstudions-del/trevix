<?php
declare(strict_types=1);

$token = 'cl-paypal-' . hash('sha256', 'trevix-paypal-checkout-diag-v1');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

require __DIR__ . '/app/bootstrap.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

use Trevix\Services\PayPalCheckout;
use Trevix\Services\PayPalSettings;

$c = PayPalSettings::resolve();
$returnBase = rtrim(absolute_url('paypal-return.php'), '/');
$out = [
    'diag'            => 'checkout-v1',
    'source'          => $c['source'],
    'mode'            => $c['mode'],
    'client_prefix'   => $c['client_id'] !== '' ? substr($c['client_id'], 0, 12) . '…' : '',
    'app_url_config'  => (string) \Trevix\Core\Config::get('app.url', ''),
    'absolute_return' => $returnBase,
    'absolute_cancel' => $returnBase . '?cancel=1',
    'https_detected'  => \Trevix\Core\Request::isHttps(),
    'http_host'       => (string) ($_SERVER['HTTP_HOST'] ?? ''),
    'order'           => null,
    'order_get'       => null,
    'approve_probe'   => null,
    'hint'            => null,
];

try {
    $order = PayPalCheckout::createOrder(100, 'checkout-diag:' . date('YmdHis')); // $1.00
    $out['order'] = $order;
    $got = PayPalCheckout::getOrder($order['order_id']);
    $out['order_get'] = [
        'id'     => $got['id'] ?? null,
        'status' => $got['status'] ?? null,
        'intent' => $got['intent'] ?? null,
        'links'  => $got['links'] ?? null,
        'purchase_units' => $got['purchase_units'] ?? null,
        'application_context' => $got['payment_source'] ?? ($got['application_context'] ?? null),
    ];

    $approve = (string) ($order['approval_url'] ?? '');
    if ($approve !== '') {
        $ch = curl_init($approve);
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_FOLLOWLOCATION => false,
            CURLOPT_HEADER         => true,
            CURLOPT_NOBODY         => false,
            CURLOPT_TIMEOUT        => 30,
            CURLOPT_USERAGENT      => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        ]);
        $raw = curl_exec($ch);
        $http = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $redir = (string) curl_getinfo($ch, CURLINFO_REDIRECT_URL);
        curl_close($ch);
        $hdr = '';
        $body = '';
        if (is_string($raw)) {
            $parts = explode("\r\n\r\n", $raw, 2);
            $hdr = $parts[0] ?? '';
            $body = $parts[1] ?? '';
        }
        $snip = preg_replace('/\s+/', ' ', strip_tags(mb_substr($body, 0, 2500))) ?? '';
        $out['approve_probe'] = [
            'http'          => $http,
            'redirect'      => $redir !== '' ? $redir : null,
            'location_hdr'  => (preg_match('/^Location:\s*(.+)$/mi', $hdr, $m) ? trim($m[1]) : null),
            'body_has_error'=> (bool) preg_match('/no est[aá] disponible|not available|Se ha producido un error|Things don.?t appear/i', $snip),
            'body_snip'     => mb_substr($snip, 0, 500),
        ];
    }
} catch (Throwable $e) {
    $out['error'] = $e->getMessage();
}

if (!empty($out['approve_probe']['body_has_error'])) {
    $out['hint'] = 'PayPal muestra error al abrir approve. Revisa return/cancel URL (deben ser https públicos), productos Checkout en la app Live, y moneda aceptada por la cuenta.';
} elseif (($out['absolute_return'] ?? '') !== '' && !str_starts_with((string) $out['absolute_return'], 'https://treviix.app')) {
    $out['hint'] = 'return_url no apunta a https://treviix.app — puede romper el checkout. Ajusta app.url en config/local.php.';
}

echo json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
