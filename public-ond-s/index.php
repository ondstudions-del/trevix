<?php
declare(strict_types=1);

/**
 * Raíz de ond-s.com (public_html): requiere el árbol TREVIX en /trevix o /public_html/trevix.
 * Ajusta $trevixRoot si tu hosting usa otra ruta.
 */
// public_html/index.php → public_html/trevix/app (estructura Hostinger ond-s.com)
$trevixRoot = is_dir(__DIR__ . '/trevix') ? __DIR__ . '/trevix' : __DIR__;
if (!is_file($trevixRoot . '/app/bootstrap.php')) {
    http_response_code(503);
    header('Content-Type: text/plain; charset=utf-8');
    echo 'Configura la ruta al proyecto TREVIX en public-ond-s/index.php';
    exit;
}
require $trevixRoot . '/app/bootstrap.php';
(new Trevix\Controllers\OndsSiteController())->index();