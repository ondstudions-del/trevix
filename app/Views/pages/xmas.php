<?php

use Trevix\Services\XmasService;

/**
 * Regalos de Navidad: árbol 3D, dejar regalos (secretos hasta abrir), abrirlos al terminar la temporada,
 * crear el árbol propio y los recuerdos de temporadas pasadas.
 *
 * @var array|null $viewer
 * @var array      $season   XmasService::seasonInfo()
 * @var array|null $view     XmasService::treeView()
 * @var array|null $received regalos del dueño (si mira su árbol)
 * @var array|null $sent
 * @var array      $memories
 * @var string     $batchKey
 */
$tree = $view['tree'] ?? null;
$stats = $view['stats'] ?? null;
$owner = $tree['owner'] ?? null;
$isOwner = (bool) ($tree['is_owner'] ?? false);
$action = url('xmas.php', $tree !== null ? ['tree' => $tree['id']] : []);
$options = $season['options'];
?>
<link rel="stylesheet" href="<?= e(asset('xmas/xmas.css')) ?>">
<header class="page-header">
    <div class="page-header__row">
        <a class="icon-btn" href="<?= e(url('index.php')) ?>" aria-label="<?= e(t('Volver')) ?>"><?= icon('arrow-left') ?></a>
        <h1 class="page-header__title page-header__title--visible"><?= icon('tree-pine') ?> <?= e(t('Regalos de Navidad')) ?></h1>
    </div>
</header>

<div class="xmas-page">
    <section class="xmas-hero card">
        <p class="xmas-hero__status xmas-hero__status--<?= e($season['status']) ?>"><?= e($season['status_label']) ?></p>
        <?php if ($season['status'] === 'active'): ?>
            <p class="xmas-hero__count" data-xmas-countdown="<?= (int) $season['seconds_to_open'] ?>">
                <?= e(t('Faltan {n} días para abrir los regalos', ['n' => $season['days_remaining']])) ?>
            </p>
        <?php endif; ?>
        <?php if ($tree !== null): ?>
            <div class="xmas-hero__owner">
                <?php if (!empty($owner['avatar_url'])): ?><img src="<?= e($owner['avatar_url']) ?>" alt="" class="xmas-hero__avatar"><?php endif; ?>
                <div>
                    <p class="xmas-hero__name"><?= e(t('Árbol de {name}', ['name' => $owner['display_name'] ?? ''])) ?> · <?= (int) $tree['season_year'] ?></p>
                    <?php if ($tree['message'] !== ''): ?><p class="xmas-hero__msg"><?= e($tree['message']) ?></p><?php endif; ?>
                </div>
            </div>
        <?php endif; ?>
    </section>

    <?php if ($tree !== null): ?>
        <section class="xmas-stage" id="arbol">
            <canvas class="xmas-stage__canvas" data-xmas-canvas data-models="<?= e(url('assets/xmas/models/')) ?>"></canvas>
            <div class="xmas-stage__loading" data-xmas-loading><?= e(t('Decorando el árbol…')) ?></div>
            <script type="application/json" id="xmas-gifts"><?= json_encode($view['gifts'], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP) ?></script>
        </section>

        <section class="xmas-stats">
            <div class="xmas-stat"><strong><?= (int) $stats['gifts'] ?></strong><span><?= e(t('Regalos')) ?></span></div>
            <div class="xmas-stat"><strong><?= (int) $stats['participants'] ?></strong><span><?= e(t('Participantes')) ?></span></div>
            <div class="xmas-stat"><strong><?= (int) $stats['days_remaining'] ?></strong><span><?= e(t('Días restantes')) ?></span></div>
            <?php if ($isOwner): ?>
                <div class="xmas-stat"><strong><?= e($stats['raised']['formatted'] ?? '—') ?></strong><span><?= e(t('Recaudado (abiertos)')) ?></span></div>
            <?php endif; ?>
        </section>

        <?php if ($viewer === null): ?>
            <section class="card xmas-card">
                <p><?= e(t('Inicia sesión para dejarle un regalo a {name}.', ['name' => $owner['display_name'] ?? ''])) ?></p>
                <a class="btn btn--primary" href="<?= e(url('login.php')) ?>"><?= e(t('Iniciar sesión')) ?></a>
            </section>
        <?php elseif ($view['can_send']): ?>
            <section class="card xmas-card">
                <h2 class="xmas-card__title"><?= icon('gift') ?> <?= e(t('Dejar un regalo')) ?></h2>
                <p class="xmas-card__hint"><?= e(t('Es secreto: {name} no verá el valor ni tu nota hasta abrirlo cuando termine la temporada.', ['name' => $owner['display_name'] ?? ''])) ?></p>
                <form method="post" action="<?= e($action) ?>" class="xmas-form" data-xmas-form>
                    <?= csrf_field() ?>
                    <input type="hidden" name="action" value="send">
                    <input type="hidden" name="tree_id" value="<?= (int) $tree['id'] ?>">
                    <input type="hidden" name="batch_key" value="<?= e($batchKey) ?>">
                    <fieldset class="xmas-choices">
                        <legend><?= e(t('Valor')) ?></legend>
                        <?php foreach ($season['prices'] as $i => $p): ?>
                            <label class="xmas-chip"><input type="radio" name="price_cents" value="<?= (int) $p['cents'] ?>"<?= $i === 2 ? ' checked' : '' ?> data-price="<?= (int) $p['cents'] ?>"><span><?= e($p['formatted']) ?></span></label>
                        <?php endforeach; ?>
                    </fieldset>
                    <fieldset class="xmas-choices">
                        <legend><?= e(t('Color')) ?></legend>
                        <?php foreach ($options['colors'] as $i => $c): ?>
                            <label class="xmas-chip xmas-chip--color xmas-color--<?= e($c['key']) ?>"><input type="radio" name="color" value="<?= e($c['key']) ?>"<?= $i === 0 ? ' checked' : '' ?>><span><?= e($c['label']) ?></span></label>
                        <?php endforeach; ?>
                    </fieldset>
                    <fieldset class="xmas-choices">
                        <legend><?= e(t('Tamaño')) ?></legend>
                        <?php foreach ($options['sizes'] as $i => $s): ?>
                            <label class="xmas-chip"><input type="radio" name="size" value="<?= e($s['key']) ?>"<?= $i === 1 ? ' checked' : '' ?>><span><?= e($s['label']) ?></span></label>
                        <?php endforeach; ?>
                    </fieldset>
                    <fieldset class="xmas-choices">
                        <legend><?= e(t('Papel')) ?></legend>
                        <?php foreach ($options['textures'] as $i => $x): ?>
                            <label class="xmas-chip"><input type="radio" name="texture" value="<?= e($x['key']) ?>"<?= $i === 0 ? ' checked' : '' ?>><span><?= e($x['label']) ?></span></label>
                        <?php endforeach; ?>
                    </fieldset>
                    <fieldset class="xmas-choices">
                        <legend><?= e(t('Moño')) ?></legend>
                        <?php foreach ($options['bows'] as $i => $b): ?>
                            <label class="xmas-chip"><input type="radio" name="bow" value="<?= e($b['key']) ?>"<?= $i === 0 ? ' checked' : '' ?>><span><?= e($b['label']) ?></span></label>
                        <?php endforeach; ?>
                    </fieldset>
                    <label class="field__label" for="xmas-note"><?= e(t('Nota (opcional, secreta hasta abrir)')) ?></label>
                    <textarea class="input" id="xmas-note" name="note" maxlength="<?= (int) $season['note_max'] ?>" rows="3" placeholder="<?= e(t('¡Feliz Navidad!')) ?>"></textarea>
                    <label class="field__label" for="xmas-qty"><?= e(t('Cantidad')) ?></label>
                    <select class="select" id="xmas-qty" name="quantity" data-xmas-qty>
                        <?php for ($n = 1; $n <= $season['batch_max']; $n++): ?>
                            <option value="<?= $n ?>"><?= $n ?></option>
                        <?php endfor; ?>
                    </select>
                    <p class="xmas-summary" data-xmas-summary data-commission="<?= (int) $season['commission'] ?>"></p>
                    <button type="submit" class="btn btn--primary btn--block" data-xmas-confirm="<?= e(t('¿Confirmas el envío? El dinero queda retenido hasta que lo abra.')) ?>"><?= icon('gift') ?> <?= e(t('Dejar regalo')) ?></button>
                </form>
            </section>
        <?php elseif (!$isOwner && $season['status'] !== 'active'): ?>
            <section class="card xmas-card"><p><?= e(t('La temporada de regalos terminó. ¡Nos vemos el próximo diciembre!')) ?></p></section>
        <?php endif; ?>

        <?php if ($isOwner && $received !== null): ?>
            <section class="card xmas-card">
                <h2 class="xmas-card__title"><?= e($season['can_open'] ? t('¡Es hora de abrir tus regalos!') : t('Tus regalos')) ?></h2>
                <?php if (!$season['can_open']): ?>
                    <p class="xmas-card__hint"><?= e(t('Son secretos: verás quién te regaló, la nota y el valor cuando termine la temporada.')) ?></p>
                <?php endif; ?>
                <ul class="xmas-list">
                    <?php foreach ($received as $g): ?>
                        <li class="xmas-list__item" id="regalo-<?= (int) $g['id'] ?>">
                            <span class="xmas-swatch xmas-color--<?= e($g['color']) ?>" aria-hidden="true"></span>
                            <?php if ($g['status'] === 'opened' && isset($g['price'])): ?>
                                <div class="xmas-list__body">
                                    <strong><?= e($g['sender']['display_name'] ?? t('Cuenta eliminada')) ?></strong>
                                    <?php if (!empty($g['note'])): ?><p>“<?= e($g['note']) ?>”</p><?php endif; ?>
                                    <p class="xmas-list__meta"><?= e(t('Valor {price} · comisión {fee} ({pct}%) · recibiste {net}', [
                                        'price' => $g['price']['formatted'], 'fee' => $g['commission']['formatted'],
                                        'pct' => $g['commission_pct'], 'net' => $g['net']['formatted'],
                                    ])) ?></p>
                                </div>
                            <?php else: ?>
                                <div class="xmas-list__body"><strong><?= e(t('Regalo secreto')) ?></strong><p class="xmas-list__meta"><?= e(t('Pendiente')) ?></p></div>
                                <?php if ($season['can_open']): ?>
                                    <form method="post" action="<?= e($action) ?>">
                                        <?= csrf_field() ?>
                                        <input type="hidden" name="action" value="open">
                                        <input type="hidden" name="tree_id" value="<?= (int) $tree['id'] ?>">
                                        <input type="hidden" name="gift_id" value="<?= (int) $g['id'] ?>">
                                        <button type="submit" class="btn btn--primary btn--sm"><?= e(t('Abrir')) ?></button>
                                    </form>
                                <?php endif; ?>
                            <?php endif; ?>
                        </li>
                    <?php endforeach; ?>
                    <?php if ($received === []): ?><li class="xmas-list__empty"><?= e(t('Aún no hay regalos. ¡Comparte tu árbol!')) ?></li><?php endif; ?>
                </ul>
            </section>
        <?php endif; ?>
    <?php elseif ($viewer !== null && $season['can_send']): ?>
        <section class="card xmas-card">
            <h2 class="xmas-card__title"><?= icon('tree-pine') ?> <?= e(t('Crear publicación de REGALOS DE NAVIDAD')) ?></h2>
            <p class="xmas-card__hint"><?= e(t('Tus amigos podrán dejarte regalos secretos bajo tu árbol. Se abren el 1 de enero.')) ?></p>
            <form method="post" action="<?= e($action) ?>" enctype="multipart/form-data" class="xmas-form">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="create_tree">
                <label class="field__label" for="xmas-message"><?= e(t('Mensaje')) ?></label>
                <textarea class="input" id="xmas-message" name="message" maxlength="500" rows="3" placeholder="<?= e(t('¡Déjame un regalo bajo mi árbol de Navidad!')) ?>"></textarea>
                <label class="field__label" for="xmas-cover"><?= e(t('Portada (opcional)')) ?></label>
                <input class="input" id="xmas-cover" type="file" name="media[]" accept="image/*">
                <button type="submit" class="btn btn--primary btn--block"><?= icon('tree-pine') ?> <?= e(t('Crear mi árbol')) ?></button>
            </form>
        </section>
    <?php elseif ($viewer === null): ?>
        <section class="card xmas-card">
            <p><?= e(t('Inicia sesión para crear tu árbol de Navidad y recibir regalos.')) ?></p>
            <a class="btn btn--primary" href="<?= e(url('login.php')) ?>"><?= e(t('Iniciar sesión')) ?></a>
        </section>
    <?php else: ?>
        <section class="card xmas-card"><p><?= e(t('Los árboles se crean del 1 de diciembre al 1 de enero. ¡Vuelve en diciembre!')) ?></p></section>
    <?php endif; ?>

    <?php if (!empty($sent)): ?>
        <section class="card xmas-card">
            <h2 class="xmas-card__title"><?= e(t('Regalos que dejaste')) ?></h2>
            <ul class="xmas-list">
                <?php foreach ($sent as $g): ?>
                    <li class="xmas-list__item">
                        <span class="xmas-swatch xmas-color--<?= e($g['color']) ?>" aria-hidden="true"></span>
                        <div class="xmas-list__body">
                            <a href="<?= e(url('xmas.php', ['tree' => $g['tree_id']])) ?>"><strong><?= e($g['recipient']['display_name'] ?? '') ?></strong></a>
                            <p class="xmas-list__meta"><?= e(($g['price']['formatted'] ?? '') . ' · ' . $g['status_label']) ?></p>
                        </div>
                    </li>
                <?php endforeach; ?>
            </ul>
        </section>
    <?php endif; ?>

    <?php $past = array_values(array_filter($memories, static fn (array $m): bool => !$m['is_current'])); ?>
    <?php if ($past !== []): ?>
        <section class="card xmas-card">
            <h2 class="xmas-card__title"><?= e(t('Recuerdos navideños')) ?></h2>
            <ul class="xmas-list">
                <?php foreach ($past as $m): ?>
                    <li class="xmas-list__item">
                        <span class="xmas-swatch xmas-swatch--tree" aria-hidden="true"><?= icon('tree-pine') ?></span>
                        <div class="xmas-list__body">
                            <a href="<?= e(url('xmas.php', ['tree' => $m['tree_id']])) ?>"><strong><?= e(t('Navidad {year}', ['year' => $m['year']])) ?></strong></a>
                            <p class="xmas-list__meta"><?= e(t('{n} regalos · {p} participantes', ['n' => $m['gifts'], 'p' => $m['participants']])) ?><?= $m['raised'] !== null ? ' · ' . e($m['raised']['formatted']) : '' ?></p>
                        </div>
                    </li>
                <?php endforeach; ?>
            </ul>
        </section>
    <?php endif; ?>
</div>
<?php if ($tree !== null): ?>
    <script src="<?= e(asset('xmas/three.min.js')) ?>" defer></script>
    <script src="<?= e(asset('xmas/GLTFLoader.js')) ?>" defer></script>
    <script src="<?= e(asset('xmas/xmas-scene.js')) ?>" defer></script>
<?php endif; ?>
<script src="<?= e(asset('xmas/xmas-page.js')) ?>" defer></script>
