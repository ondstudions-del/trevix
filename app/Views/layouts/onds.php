<?php

use Trevix\Core\View;

/** @var string $content */
?>
<!doctype html>
<html lang="es">
<head>
    <?php View::partial('onds-head', get_defined_vars()); ?>
</head>
<body class="onds-body">
    <a class="skip-link" href="#main">Saltar al contenido</a>
    <?= $content ?>
    <script src="<?= e(onds_asset('js/onds.js')) ?>" defer></script>
</body>
</html>