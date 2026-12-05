<?php
declare(strict_types=1);

/**
 * JSON para Browser Source de OBS (sin pasar por la API ni token de usuario).
 */
$token = isset($_GET['t']) ? trim((string) $_GET['t']) : '';
$kind = isset($_GET['kind']) ? strtolower(trim((string) $_GET['kind'])) : 'all';
if (!preg_match('/^[a-f0-9]{32,64}$/', $token)) {
    http_response_code(404);
    exit;
}
if (!in_array($kind, ['all', 'comments', 'gifts'], true)) {
    $kind = 'all';
}

require __DIR__ . '/app/bootstrap.php';

use Trevix\Services\LiveKitService;

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('Access-Control-Allow-Origin: *');

$afterMsg = max(0, (int) ($_GET['after_msg'] ?? 0));
$afterGift = max(0, (int) ($_GET['after_gift'] ?? 0));

$data = LiveKitService::overlayFeed($token, $afterMsg, $afterGift, $kind);
echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);