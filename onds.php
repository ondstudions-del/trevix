<?php
declare(strict_types=1);

require __DIR__ . '/app/bootstrap.php';

/** Portal OND-S (también servible en treviix.app/onds.php). */
(new Trevix\Controllers\OndsSiteController())->index();