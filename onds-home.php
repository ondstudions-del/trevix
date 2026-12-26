<?php
declare(strict_types=1);

/** Portal OOODAAA con el mismo árbol PHP (p. ej. trevix.ond-s.com/onds-home.php). Redirige el apex ond-s.com aquí. */
require __DIR__ . '/app/bootstrap.php';

(new Trevix\Controllers\OndsSiteController())->index();