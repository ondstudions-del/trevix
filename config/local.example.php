<?php
declare(strict_types=1);

/*
 * Copia este archivo como config/local.php y ajusta los valores de tu servidor.
 * config/local.php está excluido de git.
 */

return [
    'app' => [
        'env'          => 'development', // development | production
        'preview_mode' => true,
        'url'          => '',            // Ej.: https://trevix.com (vacío = autodetectar)
        'mail' => [
            'driver'       => 'log',      // log (desarrollo) | mail | smtp
            'from_address' => 'no-reply@tudominio.com',
            'smtp' => [
                'host'       => 'smtp.tudominio.com',
                'port'       => 465,
                'encryption' => 'ssl',    // ssl (465) | tls (587)
                'username'   => 'no-reply@tudominio.com',
                'password'   => 'contraseña-del-buzón',
            ],
        ],
        'services' => [
            // Clave de https://developers.giphy.com (vacía = sin GIF ni stickers).
            'giphy' => ['api_key' => ''],
        ],
        // IX (soporte con IA): clave en config/gemini.credentials.php (recomendado) o aquí.
        'ix' => ['api_key' => ''],
        // Google Play Billing: JSON de la cuenta de servicio (vacío = la app no ofrece recargas con Google Play).
        'google_play' => ['service_account' => 'storage/private/google-play.json'],
        // PayPal Checkout (recargas automáticas cuando el medio de pago tiene provider paypal).
        'paypal' => [
            'client_id' => '',
            'secret'    => '',
            'mode'      => 'sandbox',
        ],
        // LiveKit (https://livekit.io o servidor propio): URL wss://, API Key y Secret del proyecto.
        'livekit' => [
            'url'        => '',
            'api_key'    => '',
            'api_secret' => '',
        ],
        // Agora (OBS / Media Gateway). También configurable en admin › Trevix Stream.
        'agora' => [
            'app_id'           => '',
            'app_certificate'  => '',
            'customer_id'      => '',
            'customer_secret'  => '',
            'region'           => 'na', // na | eu | ap | cn
        ],
        // Avisos push (Firebase Cloud Messaging): JSON de la cuenta de servicio solo en el servidor; los IDs están en
        // google-services.json y GoogleService-Info.plist (vacíos = la app usa sus avisos propios).
        // Cloudflare R2: mejor en config/r2.credentials.php (ver r2.credentials.php.example).
        'storage' => [
            'driver' => 'local',
            'cdn_url' => '',
        ],
        'push' => ['fcm' => [
            'service_account' => 'storage/private/firebase.json',
            'project_id'      => '',
            'sender_id'       => '',
            'android'         => ['app_id' => '', 'api_key' => ''],
            'ios'             => ['app_id' => '', 'api_key' => ''],
        ]],
    ],
    'database' => [
        'host'     => '127.0.0.1',
        'port'     => 3306,
        'name'     => 'trevix_db',
        'user'     => 'trevix_user',
        'password' => 'cambia-esta-contraseña',
    ],
];
