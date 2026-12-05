<?php
/**
 * Diagnóstico Agora OBS (subir a public_html/trevix y borrar tras uso).
 * Uso: /_agora_obs_ping.php?t=TOKEN
 */
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

use Trevix\Services\Agora\AgoraObsGateway;
use Trevix\Services\Agora\AgoraSettings;

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

$token = 'agora-ping-' . hash('sha256', 'trevix-agora-obs-ping-v1');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

$c = AgoraSettings::resolve();
$out = [
    'ok'        => false,
    'provider'  => AgoraSettings::obsProvider(),
    'configured'=> AgoraSettings::configuredForObs(),
    'app_id'    => $c['app_id'] !== '' ? substr($c['app_id'], 0, 8) . '…' : '',
    'region'    => $c['region'],
    'source'    => $c['source'],
    'use_agora' => AgoraSettings::useAgoraForObs(),
];

try {
    $ing = AgoraObsGateway::createStreamingKey('trevix-obs-ping', 999999);
    $out['ok'] = true;
    $out['rtmp'] = $c['region'] !== '' ? AgoraSettings::rtmpServer() : '';
    $out['stream_key_len'] = strlen((string) $ing['stream_key']);
    AgoraObsGateway::deleteStreamingKey((string) $ing['stream_key']);
} catch (Throwable $e) {
    $out['error'] = $e->getMessage();
}

echo json_encode($out, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);