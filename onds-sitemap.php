<?php
declare(strict_types=1);

define('TREVIX_ONDS_XML', true);

require __DIR__ . '/app/bootstrap.php';

(new Trevix\Controllers\OndsSiteController())->sitemap();