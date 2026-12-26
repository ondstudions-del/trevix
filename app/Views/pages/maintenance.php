<?php
/**
 * @var string $message
 * @var string $notice  aviso general configurado en el panel
 */
?>
<section class="auth-card auth-card--center">
    <p class="error-code text-gradient">503</p>
    <h1><?= e(t('Estamos en mantenimiento')) ?></h1>
    <p class="auth-card__lead"><?= e(t((string) $message)) ?></p>
    <p class="auth-card__lead" style="margin-top:.75rem"><?= e(t('Perdona las molestias y gracias por tu paciencia. Te enviaremos una notificación cuando TREVIX vuelva a estar disponible.')) ?></p>
    <?php if ($notice !== ''): ?>
        <div class="alert alert--info" role="status"><?= icon('megaphone') ?><p><?= e($notice) ?></p></div>
    <?php endif; ?>
    <ul class="auth-card__links" style="list-style:none;padding:0;margin:1.25rem 0 0;display:flex;flex-wrap:wrap;gap:.75rem 1.25rem;justify-content:center">
        <li><a href="<?= e(url('legal.php', ['doc' => 'terminos'])) ?>"><?= e(t('Términos y condiciones')) ?></a></li>
        <li><a href="<?= e(url('legal.php', ['doc' => 'privacidad'])) ?>"><?= e(t('Política de privacidad')) ?></a></li>
        <li><a href="<?= e(url('legal.php', ['doc' => 'cookies'])) ?>"><?= e(t('Política de cookies')) ?></a></li>
        <li><a href="<?= e(url('legal.php', ['doc' => 'reembolsos'])) ?>"><?= e(t('Política de reembolsos')) ?></a></li>
    </ul>
    <div class="auth-card__actions" style="margin-top:1.5rem">
        <form method="post" action="<?= e(url('logout.php')) ?>">
            <?= csrf_field() ?>
            <button type="submit" class="btn btn--ghost"><?= icon('log-out') ?> <?= e(t('Cerrar sesión')) ?></button>
        </form>
    </div>
</section>
