<?php
declare(strict_types=1);

$token = 'cl-paypal-' . hash('sha256', 'trevix-paypal-buyer-diag-v1');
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
$configured = rtrim((string) \Trevix\Core\Config::get('app.url', ''), '/');
$returnBase = $configured !== '' ? $configured . '/paypal-return.php' : rtrim(absolute_url('paypal-return.php'), '/');

/**
 * @return array<string,mixed>
 */
function trevix_create_variant(string $label, array $payload): array
{
    $ref = new ReflectionClass(PayPalCheckout::class);
    $api = $ref->getMethod('api');
    $api->setAccessible(true);
    try {
        $data = $api->invoke(null, 'POST', '/v2/checkout/orders', json_encode($payload, JSON_THROW_ON_ERROR));
        $url = '';
        foreach ($data['links'] ?? [] as $link) {
            $rel = (string) ($link['rel'] ?? '');
            if ($rel === 'approve' || $rel === 'payer-action') {
                $url = (string) ($link['href'] ?? '');
                break;
            }
        }
        return [
            'label'  => $label,
            'ok'     => true,
            'id'     => $data['id'] ?? null,
            'status' => $data['status'] ?? null,
            'approve'=> $url,
            'payee'  => $data['purchase_units'][0]['payee'] ?? null,
            'amount' => $data['purchase_units'][0]['amount'] ?? null,
        ];
    } catch (Throwable $e) {
        return ['label' => $label, 'ok' => false, 'error' => $e->getMessage()];
    }
}

$unit = static fn (string $cur, string $val, string $ref) => [
    'reference_id' => $ref,
    'description'  => 'Recarga TREVIX',
    'amount'       => ['currency_code' => $cur, 'value' => $val],
];

$ctxApp = [
    'brand_name'          => 'TREVIX',
    'user_action'         => 'PAY_NOW',
    'shipping_preference' => 'NO_SHIPPING',
    'landing_page'        => 'GUEST_CHECKOUT',
    'locale'              => 'es-CO',
    'return_url'          => $returnBase,
    'cancel_url'          => $returnBase . '?cancel=1',
];

$out = [
    'source' => $c['source'],
    'mode'   => $c['mode'],
    'prefix' => substr($c['client_id'], 0, 12) . '…',
    'return' => $returnBase,
    'variants' => [],
];

$out['variants'][] = trevix_create_variant('usd_payment_source', [
    'intent' => 'CAPTURE',
    'purchase_units' => [$unit('USD', '1.00', 'var-usd-ps-' . date('His'))],
    'payment_source' => ['paypal' => ['experience_context' => $ctxApp + ['payment_method_preference' => 'UNRESTRICTED']]],
]);

$out['variants'][] = trevix_create_variant('usd_application_context', [
    'intent' => 'CAPTURE',
    'purchase_units' => [$unit('USD', '1.00', 'var-usd-ac-' . date('His'))],
    'application_context' => $ctxApp,
]);

$out['variants'][] = trevix_create_variant('cop_application_context', [
    'intent' => 'CAPTURE',
    'purchase_units' => [$unit('COP', '5000', 'var-cop-ac-' . date('His'))],
    'application_context' => $ctxApp,
]);

echo json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
