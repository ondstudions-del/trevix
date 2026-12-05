<?php

use Trevix\Core\Config;
use Trevix\Core\Session;

/** Aviso para invitados en contenido público compartido. */
if (empty($guestCta)) {
    return;
}

$uri = (string) ($_SERVER['REQUEST_URI'] ?? '');
if ($uri !== '' && str_starts_with($uri, '/')) {
    Session::set('_intended', $uri);
}

$store = (array) Config::get('app.store', []);
$androidUrl = (string) ($store['android'] ?? 'https://play.google.com/store/apps/details?id=com.ondsc.trevix');
$loginUrl = url('login.php');
$registerUrl = url('register.php');
?>
<aside class="guest-cta" role="status">
    <div class="guest-cta__body">
        <p class="guest-cta__title"><?= e(t('Estás viendo este contenido sin cuenta')) ?></p>
        <p class="guest-cta__text"><?= e(t('Para reproducir videos y canciones, comentar, dar me gusta, seguir o guardar, inicia sesión o crea una cuenta.')) ?></p>
        <div class="guest-cta__actions">
            <a class="btn btn--primary btn--sm" href="<?= e($loginUrl) ?>"><?= icon('log-in') ?> <?= e(t('Iniciar sesión')) ?></a>
            <a class="btn btn--secondary btn--sm" href="<?= e($registerUrl) ?>"><?= icon('user-plus') ?> <?= e(t('Crear cuenta')) ?></a>
        </div>
    </div>
    <div class="guest-cta__app">
        <span class="guest-cta__app-icon"><?php \Trevix\Core\View::partial('logo', ['size' => 36]); ?></span>
        <div class="guest-cta__app-copy">
            <strong><?= e(t('TREVIX para Android')) ?></strong>
            <span><?= e(t('Reels, música y mensajes más fluidos en la app.')) ?></span>
        </div>
        <a class="btn btn--primary btn--sm" href="<?= e($androidUrl) ?>" target="_blank" rel="noopener noreferrer">
            <?= icon('download') ?> <?= e(t('Descargar en Google Play')) ?>
        </a>
    </div>
</aside>
