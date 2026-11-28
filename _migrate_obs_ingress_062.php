<?php
declare(strict_types=1);

/**
 * OBS / LiveKit Ingress: sustituye PHP en producción (fix ListIngress JSON + reutilizar RTMP).
 * Tras push a GitHub main, abre una sola vez la URL con ?t=
 */
$token = 'cl062-' . hash('sha256', 'trevix-obs-ingress-fix-062');
if (!hash_equals($token, (string) ($_GET['t'] ?? ''))) {
    http_response_code(404);
    exit;
}

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$base = 'https://raw.githubusercontent.com/ondstudions-del/trevix/main/';
$rels = [
    'app/Services/LiveKitIngress.php',
    'app/Services/LiveKitService.php',
    'app/Models/LiveObsStaging.php',
    'app/Models/LiveSession.php',
];

foreach ($rels as $rel) {
    $dst = __DIR__ . '/' . str_replace('/', DIRECTORY_SEPARATOR, $rel);
    $dir = dirname($dst);
    if (!is_dir($dir)) {
        echo "FAIL $rel: sin carpeta\n";
        continue;
    }
    $url = $base . $rel;
    $ctx = stream_context_create([
        'http' => [
            'timeout'       => 25,
            'user_agent'    => 'TREVIX-migrate-062',
            'ignore_errors' => true,
        ],
    ]);
    $body = @file_get_contents($url, false, $ctx);
    if (!is_string($body) || strlen($body) < 200) {
        echo "FAIL $rel: no se pudo descargar desde GitHub (¿push a main?)\n";
        continue;
    }
    if (!str_contains($body, 'LiveKitIngress') && str_contains($rel, 'LiveKitIngress')) {
        echo "FAIL $rel: contenido inválido\n";
        continue;
    }
    if (file_put_contents($dst, $body) === false) {
        echo "FAIL $rel: escritura\n";
        continue;
    }
    echo 'OK ' . $rel . ' (' . strlen($body) . " bytes)\n";
}

echo "\nListo. Prueba OBS en la app (Reintentar).\n";