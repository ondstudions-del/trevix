<?php

/**
 * @var array $livekit
 * @var array|null $staff
 * @var array|null $stream
 * @var array $agora
 */
$action = url('admin/livekit.php');
$disabled = $staff === null ? ' disabled' : '';
$lk = $livekit;
$ag = $agora ?? [];
$source = $lk['source'] ?? 'none';
$st = $stream;
$totals = is_array($st) ? ($st['totals'] ?? []) : [];
$modes = is_array($st) ? ($st['lives_by_mode'] ?? []) : [];
$recent = is_array($st) ? ($st['recent'] ?? []) : [];
$modeLabel = static function (string $mode): string {
    return match ($mode) {
        'camera' => t('Cámara'),
        'voice_chat' => t('Voz en vivo'),
        'obs' => 'OBS',
        default => $mode,
    };
};
$kindLabel = static function (string $kind): string {
    return match ($kind) {
        'live' => t('Live'),
        'audio' => t('Audio'),
        'video' => t('Vídeo'),
        default => $kind,
    };
};
$statusChip = static function (string $status): string {
  $class = match ($status) {
        'active' => 'chip--success',
        'ringing' => 'chip--brand',
        'ended' => 'chip--muted',
        default => 'chip--muted',
    };
    return '<span class="chip ' . e($class) . '">' . e($status) . '</span>';
};
?>
<?php if ($st !== null): ?>
<section class="stat-grid" aria-label="<?= e(t('Estadísticas Trevix Stream')) ?>">
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('radio') ?></span>
        <p class="stat-card__label"><?= e(t('Lives activos')) ?></p>
        <p class="stat-card__value"><?= e(number_format((int) ($st['active_lives'] ?? 0), 0, ',', '.')) ?></p>
        <p class="stat-card__hint"><?= e(t('Emisiones públicas en curso')) ?></p>
    </article>
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('phone') ?></span>
        <p class="stat-card__label"><?= e(t('Llamadas activas')) ?></p>
        <p class="stat-card__value"><?= e(number_format((int) ($st['active_calls'] ?? 0), 0, ',', '.')) ?></p>
        <p class="stat-card__hint"><?= e(t('Audio o vídeo 1:1')) ?></p>
    </article>
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('calendar') ?></span>
        <p class="stat-card__label"><?= e(t('Sesiones hoy')) ?></p>
        <p class="stat-card__value"><?= e(number_format((int) ($st['sessions_today'] ?? 0), 0, ',', '.')) ?></p>
        <p class="stat-card__hint">
            <?= e(number_format((int) ($st['sessions_7d'] ?? 0), 0, ',', '.')) ?> <?= e(t('en 7 días')) ?>
        </p>
    </article>
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('users') ?></span>
        <p class="stat-card__label"><?= e(t('Pico de espectadores')) ?></p>
        <p class="stat-card__value"><?= e(compact_number((int) ($totals['viewers_peak'] ?? 0))) ?></p>
        <p class="stat-card__hint">
            <?= e(compact_number((int) ($totals['unique_viewers'] ?? 0))) ?> <?= e(t('espectadores únicos')) ?>
        </p>
    </article>
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('heart') ?></span>
        <p class="stat-card__label"><?= e(t('Likes en lives')) ?></p>
        <p class="stat-card__value"><?= e(compact_number((int) ($totals['likes'] ?? 0))) ?></p>
        <p class="stat-card__hint"><?= e(t('Acumulado histórico')) ?></p>
    </article>
    <article class="stat-card">
        <span class="stat-card__icon"><?= icon('gift') ?></span>
        <p class="stat-card__label"><?= e(t('Regalos en lives')) ?></p>
        <p class="stat-card__value"><?= e(compact_number((int) ($totals['gifts_cents'] ?? 0))) ?></p>
        <p class="stat-card__hint"><?= e(t('Total en centavos acreditados')) ?></p>
    </article>
</section>

<?php if ($modes !== []): ?>
<section class="panel">
    <header class="panel__head">
        <h2><?= icon('layers') ?> <?= e(t('Lives por modo')) ?></h2>
    </header>
    <ul class="content-row__muted" style="display:flex;flex-wrap:wrap;gap:.5rem 1.25rem;list-style:none;margin:0;padding:0 1rem 1rem">
        <?php foreach ($modes as $mode => $count): ?>
            <li><strong><?= e($modeLabel((string) $mode)) ?>:</strong> <?= e(number_format((int) $count, 0, ',', '.')) ?></li>
        <?php endforeach; ?>
    </ul>
</section>
<?php endif; ?>

<section class="panel" aria-labelledby="panel-stream-recent">
    <header class="panel__head">
        <h2 id="panel-stream-recent"><?= icon('activity') ?> <?= e(t('Últimas sesiones')) ?></h2>
    </header>
    <?php if ($recent === []): ?>
        <div class="panel__empty">
            <?= icon('inbox') ?>
            <p><?= e(t('Aún no hay sesiones registradas.')) ?></p>
        </div>
    <?php else: ?>
        <div class="panel__body" style="overflow-x:auto">
            <table class="admin-table">
                <thead>
                    <tr>
                        <th scope="col">#</th>
                        <th scope="col"><?= e(t('Anfitrión')) ?></th>
                        <th scope="col"><?= e(t('Tipo')) ?></th>
                        <th scope="col"><?= e(t('Modo')) ?></th>
                        <th scope="col"><?= e(t('Estado')) ?></th>
                        <th scope="col" class="admin-table__num"><?= e(t('Pico')) ?></th>
                        <th scope="col" class="admin-table__num"><?= e(t('Likes')) ?></th>
                        <th scope="col"><?= e(t('Inicio')) ?></th>
                    </tr>
                </thead>
                <tbody>
                    <?php foreach ($recent as $row): ?>
                        <tr>
                            <td><?= (int) $row['id'] ?></td>
                            <td>@<?= e($row['host_username'] ?? '') ?></td>
                            <td><?= e($kindLabel((string) ($row['kind'] ?? ''))) ?></td>
                            <td><?= ($row['kind'] ?? '') === 'live' ? e($modeLabel((string) ($row['live_mode'] ?? 'camera'))) : '—' ?></td>
                            <td><?= $statusChip((string) ($row['status'] ?? '')) ?></td>
                            <td class="admin-table__num"><?= compact_number((int) ($row['viewers_peak'] ?? 0)) ?></td>
                            <td class="admin-table__num"><?= compact_number((int) ($row['likes_count'] ?? 0)) ?></td>
                            <td><?= e($row['started_at'] ?? '—') ?></td>
                        </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
    <?php endif; ?>
</section>
<?php endif; ?>

<section class="panel">
    <header class="panel__head">
        <h2><?= icon('video') ?> <?= e(t('OBS · Agora Media Gateway')) ?></h2>
        <span class="chip <?= ($ag['configured'] ?? false) ? 'chip--success' : 'chip--muted' ?>">
            <?= e(($ag['configured'] ?? false) ? t('Listo para OBS') : t('Sin configurar')) ?>
        </span>
    </header>
    <p class="content-row__muted">
        <?= e(t('Para OBS puedes usar Agora (sin cuota Ingress de LiveKit). Cámara, voz y llamadas siguen en LiveKit hasta migrarlas.')) ?>
    </p>
    <form class="admin-settings" method="post" action="<?= e($action) ?>">
        <?= csrf_field() ?>
        <input type="hidden" name="action" value="save_agora">
        <fieldset class="admin-settings__body"<?= $disabled ?>>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="obs-provider"><?= e(t('Proveedor RTMP para OBS')) ?></label>
                <select class="input" id="obs-provider" name="obs_ingest_provider">
                    <option value="livekit"<?= ($ag['obs_provider'] ?? 'livekit') === 'livekit' ? ' selected' : '' ?>>LiveKit Ingress</option>
                    <option value="agora"<?= ($ag['obs_provider'] ?? '') === 'agora' ? ' selected' : '' ?>>Agora Media Gateway</option>
                </select>
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="agora-app-id"><?= e(t('Agora App ID')) ?></label>
                <input class="input" id="agora-app-id" name="agora_app_id" maxlength="64" autocomplete="off"
                    value="<?= e($ag['app_id'] ?? '') ?>">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="agora-cert"><?= e(t('App Certificate')) ?></label>
                <input class="input" id="agora-cert" name="agora_app_certificate" type="password" maxlength="255" autocomplete="new-password"
                    placeholder="<?= e(($ag['has_cert'] ?? false) ? t('Vacío = conservar') : t('Obligatorio')) ?>">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="agora-customer-id"><?= e(t('REST Customer ID')) ?></label>
                <input class="input" id="agora-customer-id" name="agora_customer_id" maxlength="64" autocomplete="off"
                    value="<?= e($ag['customer_id'] ?? '') ?>">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="agora-customer-secret"><?= e(t('REST Customer Secret')) ?></label>
                <input class="input" id="agora-customer-secret" name="agora_customer_secret" type="password" maxlength="255" autocomplete="new-password"
                    placeholder="<?= e(($ag['has_cust_sec'] ?? false) ? t('Vacío = conservar') : t('Obligatorio')) ?>">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="agora-region"><?= e(t('Región Media Gateway')) ?></label>
                <select class="input" id="agora-region" name="agora_region">
                    <?php foreach (['na' => 'Norteamérica', 'eu' => 'Europa', 'ap' => 'Asia', 'cn' => 'China'] as $code => $label): ?>
                        <option value="<?= e($code) ?>"<?= ($ag['region'] ?? 'na') === $code ? ' selected' : '' ?>><?= e(t($label)) ?></option>
                    <?php endforeach; ?>
                </select>
            </div>
        </fieldset>
        <footer class="admin-settings__footer">
            <button type="submit" class="btn btn--primary"<?= $disabled ?>><?= icon('check') ?> <?= e(t('Guardar Agora OBS')) ?></button>
        </footer>
    </form>
</section>

<section class="panel">
    <header class="panel__head">
        <h2><?= icon('video') ?> <?= e(t('Trevix Stream · motor realtime')) ?></h2>
        <span class="chip <?= ($lk['configured'] ?? false) ? 'chip--success' : 'chip--muted' ?>">
            <?= e(($lk['configured'] ?? false) ? t('Conectado') : t('Sin configurar')) ?>
        </span>
    </header>
    <p class="content-row__muted">
        <?= e(t('Credenciales del proyecto en livekit.io o de tu servidor propio. La app pide tokens firmados aquí; el API Secret nunca sale del backend.')) ?>
        <?php if ($source === 'file'): ?>
            <span class="chip chip--brand"><?= e(t('Usando archivo en el servidor')) ?></span>
        <?php endif; ?>
    </p>
    <form class="admin-settings" method="post" action="<?= e($action) ?>">
        <?= csrf_field() ?>
        <input type="hidden" name="action" value="save">
        <fieldset class="admin-settings__body"<?= $disabled ?>>
            <legend class="sr-only"><?= e(t('Credenciales LiveKit')) ?></legend>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="livekit-url"><?= e(t('URL WebSocket')) ?></label>
                <input class="input" id="livekit-url" name="livekit_url" required maxlength="200" autocomplete="off"
                    value="<?= e($lk['url'] ?? '') ?>" placeholder="wss://tu-proyecto.livekit.cloud">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="livekit-api-key"><?= e(t('API Key')) ?></label>
                <input class="input" id="livekit-api-key" name="livekit_api_key" required maxlength="80" autocomplete="off"
                    value="<?= e($lk['api_key'] ?? '') ?>">
            </div>
            <div class="field admin-setting">
                <label class="admin-setting__title" for="livekit-api-secret"><?= e(t('API Secret')) ?></label>
                <input class="input" id="livekit-api-secret" name="livekit_api_secret" type="password" maxlength="120" autocomplete="new-password"
                    placeholder="<?= e(($lk['has_secret'] ?? false) ? t('Vacío = conservar el actual') : t('Obligatorio la primera vez')) ?>">
            </div>
            <div class="field admin-setting admin-setting--stack">
                <span class="admin-setting__title"><?= e(t('Funciones visibles en la app')) ?></span>
                <label class="check">
                    <input type="checkbox" name="livekit_calls_audio" value="1"<?= ($lk['audio'] ?? true) ? ' checked' : '' ?>>
                    <?= e(t('Llamadas de audio (1:1)')) ?>
                </label>
                <label class="check">
                    <input type="checkbox" name="livekit_calls_video" value="1"<?= ($lk['video'] ?? true) ? ' checked' : '' ?>>
                    <?= e(t('Videollamadas (1:1)')) ?>
                </label>
                <label class="check">
                    <input type="checkbox" name="livekit_live_broadcast" value="1"<?= ($lk['live'] ?? true) ? ' checked' : '' ?>>
                    <?= e(t('Live (emisión pública)')) ?>
                </label>
            </div>
        </fieldset>
        <footer class="admin-settings__footer">
            <button type="submit" class="btn btn--primary"<?= $disabled ?>><?= icon('check') ?> <?= e(t('Guardar Trevix Stream')) ?></button>
        </footer>
    </form>
</section>

<section class="panel">
    <header class="panel__head">
        <h2><?= icon('info') ?> <?= e(t('Siguiente paso en el servidor')) ?></h2>
    </header>
    <p class="content-row__muted"><?= e(t('Migraciones 042 (live_sessions) y 051 (métricas de live). Documentación: docs/LIVEKIT.md y docs/TREVIX_STREAM.md.')) ?></p>
</section>