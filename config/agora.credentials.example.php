<?php
declare(strict_types=1);

/**
 * Copia como config/agora.credentials.php en el servidor (no commitear).
 * Admin › Trevix Stream puede guardar lo mismo en BD; el archivo tiene prioridad.
 */
return [
    'app_id'           => '',
    'app_certificate'  => '',
    'customer_id'      => '',
    'customer_secret'  => '',
    'region'           => 'na',
    'obs_ingest_provider' => 'agora',
];