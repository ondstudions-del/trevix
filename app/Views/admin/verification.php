<?php

use Trevix\Core\View;
use Trevix\Models\VerificationRequest;

/**
 * Solicitudes de verificado: cuentas, comunidades y grupos.
 *
 * @var string      $type         'users' | 'entities'
 * @var string      $status
 * @var array       $counts       conteos del tipo activo
 * @var array       $userCounts   VerificationRequest::counts()
 * @var array       $entityCounts EntityVerificationRequest::counts()
 * @var array       $requests     solicitudes de la página actual
 * @var array       $rules        VerificationService::rules()
 * @var string|null $prevUrl
 * @var string|null $nextUrl
 */
$action = url('admin/verification.php');
$isEntities = ($type ?? 'users') === 'entities';
$emptyTexts = [
    'pending'   => t('No hay solicitudes de verificado por revisar.'),
    'approved'  => t('Todavía no se aprobó ninguna solicitud.'),
    'rejected'  => t('No hay solicitudes rechazadas.'),
    'cancelled' => t('Nadie canceló su solicitud.'),
];
?>
<nav class="admin-tabs" aria-label="<?= e(t('Tipo de verificación')) ?>">
    <a class="<?= cx('admin-tabs__item', ['is-active' => !$isEntities]) ?>" href="<?= e(url('admin/verification.php')) ?>"
        <?= !$isEntities ? 'aria-current="page"' : '' ?>>
        <?= e(t('Cuentas')) ?>
        <?php if (($userCounts['pending'] ?? 0) > 0): ?><span class="admin-tabs__count"><?= (int) $userCounts['pending'] ?></span><?php endif; ?>
    </a>
    <a class="<?= cx('admin-tabs__item', ['is-active' => $isEntities]) ?>" href="<?= e(url('admin/verification.php', ['type' => 'entities'])) ?>"
        <?= $isEntities ? 'aria-current="page"' : '' ?>>
        <?= e(t('Comunidades y grupos')) ?>
        <?php if (($entityCounts['pending'] ?? 0) > 0): ?><span class="admin-tabs__count"><?= (int) $entityCounts['pending'] ?></span><?php endif; ?>
    </a>
</nav>

<nav class="admin-tabs" aria-label="<?= e(t('Estado de las solicitudes')) ?>">
    <?php foreach (VerificationRequest::STATUSES as $key => $label): ?>
        <?php $tabParams = ['type' => $isEntities ? 'entities' : null, 'status' => $key === 'pending' ? null : $key]; ?>
        <a class="<?= cx('admin-tabs__item', ['is-active' => $status === $key]) ?>" href="<?= e(url('admin/verification.php', $tabParams)) ?>"
            <?= $status === $key ? 'aria-current="page"' : '' ?>>
            <?= e($key === 'pending' ? t('Por revisar') : t($label . 's')) ?>
            <?php if (($counts[$key] ?? 0) > 0): ?><span class="admin-tabs__count"><?= (int) $counts[$key] ?></span><?php endif; ?>
        </a>
    <?php endforeach; ?>
</nav>

<?php if ($isEntities): ?>
<p class="content-row__muted">
    <?= e(t('Solicitudes de verificado enviadas desde la app por el administrador principal de una comunidad o un grupo.')) ?>
</p>

<section class="panel" aria-labelledby="verification-queue">
    <header class="panel__head">
        <h2 id="verification-queue"><?= icon('badge-check') ?> <?= e($status === 'pending' ? t('Por revisar') : t((VerificationRequest::STATUSES[$status] ?? $status) . 's')) ?></h2>
    </header>
    <?php if ($requests === []): ?>
        <div class="panel__empty">
            <?= icon('badge-check') ?>
            <p><?= e($emptyTexts[$status]) ?></p>
        </div>
    <?php else: ?>
        <ul class="content-list">
            <?php foreach ($requests as $r): ?>
                <?php
                $rid = (int) $r['id'];
                $isCommunity = ($r['subject_type'] ?? '') === 'community';
                $entityName = $isCommunity
                    ? ((string) ($r['community_name'] ?? ('Comunidad #' . (int) $r['subject_id'])))
                    : ((string) ($r['group_title'] ?? ('Grupo #' . (int) $r['subject_id'])));
                $members = (int) ($isCommunity ? ($r['community_members'] ?? 0) : ($r['group_members'] ?? 0));
                $alreadyVerified = (int) ($isCommunity ? ($r['community_verified'] ?? 0) : ($r['group_verified'] ?? 0)) === 1;
                $requester = [
                    'display_name' => (string) ($r['requester_name'] ?? ''),
                    'username'     => (string) ($r['requester_username'] ?? ''),
                    'avatar_path'  => $r['requester_avatar'] ?? null,
                ];
                ?>
                <li class="content-row" id="solicitud-entidad-<?= $rid ?>">
                    <div class="content-row__body">
                        <p class="content-row__author">
                            <span class="chip chip--brand"><?= e($isCommunity ? t('Comunidad') : t('Grupo')) ?></span>
                            <?php if ($isCommunity && !empty($r['community_slug'])): ?>
                                <a href="<?= e(url('community.php', ['c' => $r['community_slug']])) ?>"><strong><?= e($entityName) ?></strong></a>
                            <?php else: ?>
                                <strong><?= e($entityName) ?></strong>
                            <?php endif; ?>
                            <?php if ($alreadyVerified): ?><span class="chip chip--success"><?= e(t('Ya verificada')) ?></span><?php endif; ?>
                        </p>
                        <p class="content-row__author">
                            <?= avatar($requester, 'xs') ?>
                            <?= e(t('Solicitada por')) ?>
                            <a href="<?= e(url('admin/users.php', ['id' => $r['requester_id']])) ?>"><strong><?= e($requester['display_name']) ?></strong> (@<?= e($requester['username']) ?>)</a>
                        </p>
                        <?php if (!empty($r['note'])): ?>
                            <p class="content-row__text">«<?= e($r['note']) ?>»</p>
                        <?php endif; ?>
                        <p class="content-row__muted">
                            <?= e(t('{n} miembros', ['n' => compact_number($members)])) ?>
                            · <?= e(t('enviada')) ?> <?= time_tag((string) $r['created_at']) ?>
                        </p>
                        <?php if ($r['reviewed_at'] !== null): ?>
                            <p class="content-row__muted">
                                <?= e(t('Revisada')) ?> <?= time_tag((string) $r['reviewed_at']) ?><?= $r['reviewer_username'] !== null ? ' ' . e(t('por @{username}', ['username' => $r['reviewer_username']])) : '' ?>
                                <?php if (!empty($r['decision_note'])): ?> · «<?= e($r['decision_note']) ?>»<?php endif; ?>
                            </p>
                        <?php endif; ?>
                    </div>
                    <?php if ($r['status'] === 'pending'): ?>
                        <div class="content-row__actions">
                            <details class="admin-menu">
                                <summary class="btn btn--primary btn--sm"><?= icon('badge-check') ?> <?= e(t('Aprobar')) ?></summary>
                                <div class="admin-menu__panel">
                                    <form method="post" action="<?= e($action) ?>">
                                        <?= csrf_field() ?>
                                        <input type="hidden" name="id" value="<?= $rid ?>">
                                        <input type="hidden" name="action" value="approve_entity">
                                        <label class="field__label" for="approve-ent-<?= $rid ?>"><?= e(t('Nota interna')) ?> <span class="field__hint"><?= e(t('(opcional)')) ?></span></label>
                                        <input class="input" id="approve-ent-<?= $rid ?>" name="note" maxlength="255">
                                        <button type="submit" class="btn btn--primary btn--sm btn--block"><?= icon('badge-check') ?> <?= e($isCommunity ? t('Verificar comunidad') : t('Verificar grupo')) ?></button>
                                    </form>
                                </div>
                            </details>
                            <details class="admin-menu">
                                <summary class="btn btn--ghost btn--sm"><?= icon('circle-x') ?> <?= e(t('Rechazar')) ?></summary>
                                <div class="admin-menu__panel">
                                    <form method="post" action="<?= e($action) ?>">
                                        <?= csrf_field() ?>
                                        <input type="hidden" name="id" value="<?= $rid ?>">
                                        <input type="hidden" name="action" value="reject_entity">
                                        <label class="field__label" for="reject-ent-<?= $rid ?>"><?= e(t('Motivo (lo verá la persona)')) ?></label>
                                        <input class="input" id="reject-ent-<?= $rid ?>" name="reason" required minlength="5" maxlength="255">
                                        <button type="submit" class="btn btn--danger btn--sm btn--block"><?= icon('circle-x') ?> <?= e(t('Rechazar solicitud')) ?></button>
                                    </form>
                                </div>
                            </details>
                        </div>
                    <?php endif; ?>
                </li>
            <?php endforeach; ?>
        </ul>
    <?php endif; ?>
</section>
<?php else: ?>

<p class="content-row__muted">
    <?= e(t('Requisitos orgánicos: {followers} seguidores, promedio de {likes} «Me gusta» (mínimo {posts} publicaciones), {invites} registros con enlace de invitación y sin advertencia en {days} días. Vía de pago: {fee} cada {months} meses (sin advertencias igualmente obligatorio).', [
        'followers' => number_format($rules['min_followers'], 0, ',', '.'),
        'likes'     => (int) $rules['min_avg_likes'],
        'posts'     => (int) $rules['min_posts'],
        'invites'   => (int) ($rules['min_invites'] ?? 30),
        'days'      => (int) $rules['warning_days'],
        'fee'       => \Trevix\Services\WalletService::money((int) ($rules['apply_fee'] ?? 2400)),
        'months'    => (int) ($rules['paid_months'] ?? 12),
    ])) ?>
    <?= e(t('Se piden desde la app.')) ?>
</p>

<section class="panel" aria-labelledby="verification-queue">
    <header class="panel__head">
        <h2 id="verification-queue"><?= icon('badge-check') ?> <?= e($status === 'pending' ? t('Por revisar') : t((VerificationRequest::STATUSES[$status] ?? $status) . 's')) ?></h2>
    </header>
    <?php if ($requests === []): ?>
        <div class="panel__empty">
            <?= icon('badge-check') ?>
            <p><?= e($emptyTexts[$status]) ?></p>
        </div>
    <?php else: ?>
        <ul class="content-list">
            <?php foreach ($requests as $r): ?>
                <?php $rid = (int) $r['id']; ?>
                <li class="content-row" id="solicitud-<?= $rid ?>">
                    <div class="content-row__body">
                        <p class="content-row__author">
                            <?= avatar($r, 'xs') ?>
                            <a href="<?= e(url('admin/users.php', ['id' => $r['user_id']])) ?>"><strong><?= e($r['display_name']) ?></strong> (@<?= e($r['username']) ?>)</a>
                            <span class="chip chip--brand"><?= e(t(VerificationRequest::CATEGORIES[$r['category']] ?? $r['category'])) ?></span>
                            <?php if ((int) $r['is_verified'] === 1): ?><span class="chip chip--success"><?= e(t('Ya verificada')) ?></span><?php endif; ?>
                            <?php if ($r['user_status'] !== 'active'): ?><span class="chip chip--danger"><?= e(t('Cuenta no activa')) ?></span><?php endif; ?>
                            <?php if ($r['email_verified_at'] === null): ?><span class="chip chip--muted"><?= e(t('Correo sin verificar')) ?></span><?php endif; ?>
                        </p>
                        <p class="content-row__text"><?= e(t('Nombre:')) ?> <strong><?= e($r['full_name']) ?></strong></p>
                        <?php if (!empty($r['note'])): ?>
                            <p class="content-row__text">«<?= e($r['note']) ?>»</p>
                        <?php endif; ?>
                        <p class="content-row__muted">
                            <?= e(t('Al pedirlo: {followers} seguidores · promedio de {likes} «Me gusta» en {posts} publicaciones', [
                                'followers' => compact_number((int) $r['followers_count']),
                                'likes'     => compact_number((int) $r['avg_likes']),
                                'posts'     => (int) $r['posts_counted'],
                            ])) ?>
                            <?php if (($r['apply_path'] ?? 'organic') === 'paid'): ?>
                                · <span class="chip chip--muted"><?= e(t('Vía de pago')) ?></span>
                            <?php endif; ?>
                            · <?= e(t('enviada')) ?> <?= time_tag((string) $r['created_at']) ?>
                        </p>
                        <?php if ($r['now'] !== null): ?>
                            <ul class="content-row__muted">
                                <?php foreach ($r['now']['checks'] as $check): ?>
                                    <li><?= icon($check['ok'] ? 'circle-check' : 'circle-x') ?> <?= e($check['label']) ?> — <?= e($check['detail']) ?></li>
                                <?php endforeach; ?>
                            </ul>
                        <?php endif; ?>
                        <?php if ($r['reviewed_at'] !== null): ?>
                            <p class="content-row__muted">
                                <?= e(t('Revisada')) ?> <?= time_tag((string) $r['reviewed_at']) ?><?= $r['reviewer_username'] !== null ? ' ' . e(t('por @{username}', ['username' => $r['reviewer_username']])) : '' ?>
                                <?php if (!empty($r['decision_note'])): ?> · «<?= e($r['decision_note']) ?>»<?php endif; ?>
                            </p>
                        <?php endif; ?>
                    </div>
                    <?php if ($r['status'] === 'pending'): ?>
                        <div class="content-row__actions">
                            <details class="admin-menu">
                                <summary class="btn btn--primary btn--sm"><?= icon('badge-check') ?> <?= e(t('Aprobar')) ?></summary>
                                <div class="admin-menu__panel">
                                    <form method="post" action="<?= e($action) ?>">
                                        <?= csrf_field() ?>
                                        <input type="hidden" name="id" value="<?= $rid ?>">
                                        <input type="hidden" name="action" value="approve">
                                        <label class="field__label" for="approve-<?= $rid ?>"><?= e(t('Nota interna')) ?> <span class="field__hint"><?= e(t('(opcional)')) ?></span></label>
                                        <input class="input" id="approve-<?= $rid ?>" name="note" maxlength="255">
                                        <button type="submit" class="btn btn--primary btn--sm btn--block"><?= icon('badge-check') ?> <?= e(t('Verificar cuenta')) ?></button>
                                    </form>
                                </div>
                            </details>
                            <details class="admin-menu">
                                <summary class="btn btn--ghost btn--sm"><?= icon('circle-x') ?> <?= e(t('Rechazar')) ?></summary>
                                <div class="admin-menu__panel">
                                    <form method="post" action="<?= e($action) ?>">
                                        <?= csrf_field() ?>
                                        <input type="hidden" name="id" value="<?= $rid ?>">
                                        <input type="hidden" name="action" value="reject">
                                        <label class="field__label" for="reject-<?= $rid ?>"><?= e(t('Motivo (lo verá la persona)')) ?></label>
                                        <input class="input" id="reject-<?= $rid ?>" name="reason" required minlength="5" maxlength="255">
                                        <button type="submit" class="btn btn--danger btn--sm btn--block"><?= icon('circle-x') ?> <?= e(t('Rechazar solicitud')) ?></button>
                                    </form>
                                </div>
                            </details>
                        </div>
                    <?php endif; ?>
                </li>
            <?php endforeach; ?>
        </ul>
    <?php endif; ?>
</section>
<?php endif; ?>

<?php View::partial('admin-pager', ['prevUrl' => $prevUrl, 'nextUrl' => $nextUrl]); ?>
