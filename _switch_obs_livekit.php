<?php
declare(strict_types=1);

/**
 * Cambia el proveedor RTMP de OBS a LiveKit Ingress (deja de usar Agora Media Gateway).
 * Uso: /_switch_obs_livekit.php?t=TOKEN
 */
$token = 'sw-obs-lk-' . hash('sha256', 'trevix-switch-obs-to-livekit-2026');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

require __DIR__ . '/app/bootstrap.php';

use Trevix\Models\AppSetting;
use Trevix\Services\Agora\AgoraSettings;

$before = AgoraSettings::obsProvider();
AppSetting::set('obs_ingest_provider', 'livekit');

$filePath = __DIR__ . '/config/agora.credentials.php';
$fileNote = 'sin archivo';
if (is_file($filePath) && is_readable($filePath)) {
    $raw = (string) file_get_contents($filePath);
    $patched = preg_replace(
        "/(['\"]obs_ingest_provider['\"]\s*=>\s*['\"])agora(['\"])/",
        '${1}livekit${2}',
        $raw,
        1,
        $count,
    );
    if ($count > 0 && is_string($patched)) {
        if (@file_put_contents($filePath, $patched) === false) {
            $fileNote = 'archivo fuerza agora; no se pudo parchear';
        } else {
            $fileNote = 'archivo parcheado a livekit';
            // Recargar opcache si existe
            if (function_exists('opcache_invalidate')) {
                @opcache_invalidate($filePath, true);
            }
        }
    } else {
        $fileNote = 'archivo sin clave agora (o ya livekit)';
    }
}

$after = AgoraSettings::obsProvider();

echo "before={$before}\n";
echo "after={$after}\n";
echo "file={$fileNote}\n";
echo "use_agora=" . (AgoraSettings::useAgoraForObs() ? '1' : '0') . "\n";
echo ($after === 'livekit' ? "OK\n" : "FAIL: sigue en {$after}\n");
