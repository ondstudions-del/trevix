<?php
declare(strict_types=1);

/**
 * Copia como config/livekit.credentials.php en el servidor (no commitear).
 * LiveKit autogestionado de TREVIX: ver docs/LIVEKIT_SELFHOST.md.
 * El archivo tiene prioridad sobre el panel admin (LiveKitSettings::resolve).
 */
return [
    'app' => [
        'livekit' => [
            'url'        => 'wss://live.treviix.app',
            'api_key'    => '',
            'api_secret' => '',
        ],
    ],
];
