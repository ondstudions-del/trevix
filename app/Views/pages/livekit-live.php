<?php

use Trevix\Core\Config;
use Trevix\Core\View;

/**
 * Live compartible (OBS / cámara / voz): invitados ven CTA; con cuenta se reproduce en 16:9 fullscreen.
 *
 * @var array      $session
 * @var array      $host
 * @var bool       $guest
 * @var bool       $ended
 * @var string|null $error
 * @var array|null $join
 */
$id = (int) $session['id'];
$hostName = (string) ($host['display_name'] ?: $host['username']);
$titleRaw = trim((string) ($session['title'] ?? ''));
$liveTitle = $titleRaw !== '' ? $titleRaw : t('En vivo');
$cover = trim((string) ($session['cover_url'] ?? ''));
$coverUrl = $cover !== ''
    ? (str_starts_with($cover, 'http') ? $cover : url(ltrim($cover, '/')))
    : null;
$shareUrl = absolute_url('livekit-live.php', ['id' => $id]);
$loginUrl = url('login.php');
$registerUrl = url('register.php');
$store = (array) Config::get('app.store', []);
$androidUrl = (string) ($store['android'] ?? 'https://play.google.com/store/apps/details?id=com.ondsc.trevix');
$liveMode = (string) ($session['live_mode'] ?? 'camera');
$modeLabel = match ($liveMode) {
    'obs' => t('OBS'),
    'voice_chat' => t('Chat de voz'),
    default => t('Cámara'),
};
$lkUrl = is_array($join) ? (string) ($join['url'] ?? '') : '';
$lkToken = is_array($join) ? (string) ($join['token'] ?? '') : '';
$canPlay = !$guest && !$ended && $lkUrl !== '' && $lkToken !== '';
?>
<article class="live-watch" data-live-id="<?= (int) $id ?>">
    <header class="live-watch__header">
        <div class="live-watch__host">
            <a class="live-watch__avatar" href="<?= e(profile_url($host)) ?>"><?= avatar($host, 'md') ?></a>
            <div class="live-watch__meta">
                <p class="live-watch__kicker">
                    <?php if (!$ended): ?>
                        <span class="live-watch__badge" aria-hidden="true">LIVE</span>
                    <?php else: ?>
                        <span class="live-watch__badge live-watch__badge--ended"><?= e(t('Finalizado')) ?></span>
                    <?php endif; ?>
                    <span class="live-watch__mode"><?= e($modeLabel) ?></span>
                </p>
                <h1 class="live-watch__title"><?= e($liveTitle) ?></h1>
                <p class="live-watch__by">
                    <a href="<?= e(profile_url($host)) ?>"><?= e($hostName) ?></a>
                    <?= !empty($host['is_verified']) ? icon('badge-check', 'verified', t('Cuenta verificada')) : '' ?>
                </p>
            </div>
        </div>
        <div class="live-watch__actions">
            <button type="button" class="btn btn--ghost btn--sm js-only" data-share-out="<?= e($shareUrl) ?>"
                data-share-title="<?= e(t('Mira este live en TREVIX: {title}', ['title' => $liveTitle])) ?>">
                <?= icon('share-2') ?> <?= e(t('Compartir')) ?>
            </button>
        </div>
    </header>

    <div class="live-watch__stage<?= $canPlay ? ' live-watch__stage--player' : '' ?>" id="live-watch-stage">
        <?php if ($canPlay): ?>
            <div class="live-watch__player" id="live-watch-player">
                <div class="live-watch__video" id="live-watch-video"></div>
                <div class="live-watch__chrome">
                    <button type="button" class="live-watch__fs btn btn--ghost btn--sm" id="live-watch-fs" aria-label="<?= e(t('Pantalla completa')) ?>">
                        <?= icon('maximize-2') ?> <span><?= e(t('Pantalla completa')) ?></span>
                    </button>
                </div>
                <p class="live-watch__status" id="live-watch-status"><?= e(t('Conectando…')) ?></p>
            </div>
            <script type="application/json" id="live-watch-join"><?= json_encode([
                'url'       => $lkUrl,
                'token'     => $lkToken,
                'app_url'   => $androidUrl,
                'deep_link' => 'trevix://open/livekit-live.php?id=' . $id,
            ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP) ?></script>
        <?php elseif ($guest): ?>
            <div class="live-watch__gate"<?= $coverUrl ? ' style="--live-cover:url(' . e($coverUrl) . ')"' : '' ?>>
                <div class="live-watch__gate-card">
                    <p class="live-watch__gate-kicker"><?= icon('radio') ?> <?= e(t('Transmisión en vivo')) ?></p>
                    <h2 class="live-watch__gate-title"><?= e(t('Inicia sesión o regístrate para mirar en vivo')) ?></h2>
                    <p class="live-watch__gate-text">
                        <?= e(t('Cualquier persona con cuenta TREVIX puede ver este live. Crea la tuya o entra para continuar.')) ?>
                    </p>
                    <div class="live-watch__gate-actions">
                        <a class="btn btn--primary" href="<?= e($loginUrl) ?>"><?= icon('log-in') ?> <?= e(t('Iniciar sesión')) ?></a>
                        <a class="btn btn--secondary" href="<?= e($registerUrl) ?>"><?= icon('user-plus') ?> <?= e(t('Crear cuenta')) ?></a>
                    </div>
                    <a class="live-watch__store" href="<?= e($androidUrl) ?>" target="_blank" rel="noopener noreferrer">
                        <?= icon('download') ?> <?= e(t('También en la app Android')) ?>
                    </a>
                </div>
            </div>
        <?php elseif ($ended): ?>
            <div class="live-watch__ended">
                <p class="live-watch__ended-title"><?= e(t('Este live ya terminó')) ?></p>
                <p class="live-watch__ended-text"><?= e(t('Vuelve más tarde o sigue a {name} para enterarte del próximo.', ['name' => $hostName])) ?></p>
                <a class="btn btn--secondary" href="<?= e(profile_url($host)) ?>"><?= e(t('Ver perfil')) ?></a>
            </div>
        <?php else: ?>
            <div class="live-watch__ended">
                <p class="live-watch__ended-title"><?= e($error ?: t('No se pudo abrir la transmisión.')) ?></p>
                <a class="btn btn--secondary" href="<?= e(url('feed.php')) ?>"><?= e(t('Ir al inicio')) ?></a>
            </div>
        <?php endif; ?>
    </div>

    <?php if (!empty($session['description'])): ?>
        <p class="live-watch__desc"><?= e((string) $session['description']) ?></p>
    <?php endif; ?>
</article>

<?php if ($canPlay): ?>
<script src="https://cdn.jsdelivr.net/npm/livekit-client@2.15.8/dist/livekit-client.umd.min.js" defer></script>
<script src="<?= e(asset('js/livekit-live.js')) ?>" defer></script>
<?php endif; ?>
