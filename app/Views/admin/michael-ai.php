<?php

use Trevix\Services\Michael;

/**
 * Panel MICHAEL AI.
 *
 * @var array|null  $account
 * @var bool        $configured
 * @var string|null $keyHint
 * @var bool        $canConfigure
 * @var array       $stats
 * @var array       $cfg
 * @var list<array> $chats
 * @var array|null  $openChat
 * @var list<array> $history
 * @var list<array> $logs
 * @var string      $q
 * @var bool        $isPreview
 * @var string|null $prevUrl
 * @var string|null $nextUrl
 */
$action = url('admin/michael-ai.php');
$accountId = $account !== null ? (int) $account['id'] : 0;
?>
<?php if ($account === null): ?>
    <div class="alert alert--error" role="alert">
        <?= icon('triangle-alert') ?>
        <p><?= e(t('No hay una cuenta activa vinculada a MICHAEL AI. Créala o actívala antes de usar el panel.')) ?></p>
    </div>
<?php elseif (!$configured): ?>
    <div class="alert alert--info" role="status">
        <?= icon('info') ?>
        <p><?= e(t('Falta la clave de Gemini (misma que IX, en config/local.php). Sin ella no habrá respuestas automáticas.')) ?></p>
    </div>
<?php endif; ?>

<section class="panel" style="margin-bottom:1rem">
    <div class="panel__head">
        <h2><?= icon('sparkles') ?> <?= e(t('Estadísticas')) ?></h2>
        <span class="<?= cx('chip', $cfg['enabled'] && $cfg['replies'] && $configured ? 'chip--success' : 'chip--warning') ?>">
            <?= !$cfg['enabled'] ? e(t('Desactivado')) : ($cfg['mode'] === 'manual' ? e(t('Modo manual')) : ($cfg['replies'] ? e(t('Automático')) : e(t('Respuestas en pausa')))) ?>
        </span>
    </div>
    <div class="admin-settings__body">
        <p class="content-row__muted">
            <?= e(t('Conversaciones')) ?>: <strong><?= (int) ($stats['conversations'] ?? 0) ?></strong> ·
            <?= e(t('Enviados')) ?>: <strong><?= (int) ($stats['sent'] ?? 0) ?></strong> ·
            <?= e(t('Recibidos')) ?>: <strong><?= (int) ($stats['received'] ?? 0) ?></strong> ·
            <?= e(t('Personas con memoria')) ?>: <strong><?= (int) ($stats['users'] ?? 0) ?></strong><br>
            <?= e(t('Activos hoy / semana')) ?>: <strong><?= (int) ($stats['active_day'] ?? 0) ?></strong> / <strong><?= (int) ($stats['active_week'] ?? 0) ?></strong> ·
            <?= e(t('Auto hoy / semana')) ?>: <strong><?= (int) ($stats['bot_today'] ?? 0) ?></strong> / <strong><?= (int) ($stats['bot_week'] ?? 0) ?></strong>
            <?php if ($account !== null): ?>
                <br><?= e(t('Cuenta vinculada')) ?>: <strong><?= e($account['display_name']) ?></strong>
            <?php endif; ?>
        </p>
    </div>
</section>

<details class="panel admin-settings"<?= $canConfigure && !$cfg['enabled'] ? ' open' : '' ?>>
    <summary class="panel__head">
        <h2><?= icon('sliders-horizontal') ?> <?= e(t('Configuración')) ?></h2>
    </summary>
    <div class="admin-settings__body">
        <p class="content-row__muted">
            <?= e(t('Clave Gemini:')) ?> <strong><?= $keyHint !== null ? e(t('configurada ({hint})', ['hint' => $keyHint])) : e(t('sin configurar')) ?></strong>
            · <?= e(t('Límites: {perUser}/h por persona, {daily}/día en total.', ['perUser' => (int) $cfg['perUser'], 'daily' => number_format((int) $cfg['daily'], 0, ',', '.')])) ?>
        </p>
        <?php if ($canConfigure): ?>
            <form method="post" action="<?= e($action) ?>" class="admin-setting" style="margin-bottom:1rem">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="toggle">
                <input type="hidden" name="michael_enabled" value="<?= $cfg['enabled'] ? '0' : '1' ?>">
                <div>
                    <p class="admin-setting__title"><?= e(t('Activar MICHAEL AI')) ?></p>
                    <p class="admin-setting__text"><?= e(t('Apagado: no procesa mensajes entrantes.')) ?></p>
                </div>
                <button type="submit" class="btn <?= $cfg['enabled'] ? 'btn--ghost' : 'btn--primary' ?>"<?= $isPreview ? ' disabled' : '' ?>>
                    <?= $cfg['enabled'] ? e(t('Desactivar')) : e(t('Activar ahora')) ?>
                </button>
            </form>
            <form method="post" action="<?= e($action) ?>">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="settings">
                <fieldset<?= $isPreview ? ' disabled' : '' ?>>
                    <div class="admin-setting">
                        <div>
                            <p class="admin-setting__title"><?= e(t('MICHAEL AI encendido')) ?></p>
                            <p class="admin-setting__text"><?= e(t('También se guarda con el botón Guardar de abajo.')) ?></p>
                        </div>
                        <label class="switch">
                            <input type="checkbox" role="switch" name="michael_enabled" value="1"<?= $cfg['enabled'] ? ' checked' : '' ?>>
                            <span class="switch__track" aria-hidden="true"></span>
                        </label>
                    </div>
                    <div class="admin-setting">
                        <div>
                            <p class="admin-setting__title"><?= e(t('Respuestas automáticas')) ?></p>
                            <p class="admin-setting__text"><?= e(t('Si está en pausa o en modo manual, solo responde el equipo desde este panel.')) ?></p>
                        </div>
                        <label class="switch">
                            <input type="checkbox" role="switch" name="michael_replies" value="1"<?= !empty($cfg['replies_flag']) ? ' checked' : '' ?>>
                            <span class="switch__track" aria-hidden="true"></span>
                        </label>
                    </div>
                    <div class="admin-actions" style="margin:.25rem 0 .75rem">
                        <button type="submit" class="btn btn--primary"><?= e(t('Guardar')) ?></button>
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-mode"><?= e(t('Modo')) ?></label>
                        <div class="select-wrap">
                            <select class="select" id="michael-mode" name="michael_mode">
                                <option value="auto"<?= $cfg['mode'] === 'auto' ? ' selected' : '' ?>><?= e(t('Automático')) ?></option>
                                <option value="manual"<?= $cfg['mode'] === 'manual' ? ' selected' : '' ?>><?= e(t('Manual')) ?></option>
                            </select>
                        </div>
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-model"><?= e(t('Modelo')) ?></label>
                        <div class="select-wrap">
                            <select class="select" id="michael-model" name="michael_model">
                                <?php foreach (Michael::MODELS as $key => $label): ?>
                                    <option value="<?= e($key) ?>"<?= $cfg['model'] === $key ? ' selected' : '' ?>><?= e(t($label)) ?></option>
                                <?php endforeach; ?>
                            </select>
                        </div>
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-pause"><?= e(t('Pausa tras respuesta manual (horas)')) ?></label>
                        <input class="input" type="number" min="0" max="72" id="michael-pause" name="michael_pause_hours" value="<?= (int) $cfg['pause'] ?>">
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-delay"><?= e(t('Retraso de respuesta (segundos)')) ?></label>
                        <input class="input" type="number" min="1" max="15" id="michael-delay" name="michael_delay_seconds" value="<?= (int) $cfg['delay'] ?>">
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-humor"><?= e(t('Nivel de humor (0–2)')) ?></label>
                        <input class="input" type="number" min="0" max="2" id="michael-humor" name="michael_humor" value="<?= (int) $cfg['humor'] ?>">
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-emoji"><?= e(t('Emojis (0=ninguno, 1=pocos, 2=moderados)')) ?></label>
                        <input class="input" type="number" min="0" max="2" id="michael-emoji" name="michael_emoji" value="<?= (int) $cfg['emoji'] ?>">
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-length"><?= e(t('Longitud de respuestas')) ?></label>
                        <div class="select-wrap">
                            <select class="select" id="michael-length" name="michael_reply_length">
                                <option value="short"<?= $cfg['reply_length'] === 'short' ? ' selected' : '' ?>><?= e(t('Cortas')) ?></option>
                                <option value="medium"<?= $cfg['reply_length'] === 'medium' ? ' selected' : '' ?>><?= e(t('Medianas')) ?></option>
                            </select>
                        </div>
                    </div>
                    <div class="admin-setting">
                        <div>
                            <p class="admin-setting__title"><?= e(t('Memoria conversacional')) ?></p>
                            <p class="admin-setting__text"><?= e(t('Guarda apodos, preferencias voluntarias y resúmenes. Se puede borrar por persona.')) ?></p>
                        </div>
                        <label class="switch">
                            <input type="checkbox" role="switch" name="michael_memory" value="1"<?= $cfg['memory'] ? ' checked' : '' ?>>
                            <span class="switch__track" aria-hidden="true"></span>
                        </label>
                    </div>
                    <div class="field admin-setting admin-setting--stack">
                        <label class="admin-setting__title" for="michael-personality"><?= e(t('Indicaciones extra de personalidad')) ?></label>
                        <textarea class="textarea" id="michael-personality" name="michael_personality" rows="5" maxlength="<?= (int) Michael::MAX_INSTRUCTIONS ?>"><?= e($cfg['personality']) ?></textarea>
                    </div>
                    <div class="admin-actions">
                        <button type="submit" class="btn btn--primary"><?= e(t('Guardar')) ?></button>
                    </div>
                </fieldset>
            </form>
            <form method="post" action="<?= e($action) ?>" style="margin-top:.75rem">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="test">
                <button type="submit" class="btn btn--ghost"<?= $isPreview ? ' disabled' : '' ?>><?= e(t('Probar Gemini')) ?></button>
            </form>
        <?php else: ?>
            <p class="content-row__muted"><?= e(t('Solo un administrador puede cambiar la configuración.')) ?></p>
        <?php endif; ?>
    </div>
</details>

<section class="panel" style="margin-top:1rem">
    <div class="panel__head">
        <h2><?= icon('messages-square') ?> <?= e(t('Conversaciones')) ?></h2>
    </div>
    <form method="get" action="<?= e($action) ?>" class="admin-filter" style="padding:0 1rem 1rem">
        <input class="input" type="search" name="q" value="<?= e($q) ?>" placeholder="<?= e(t('Buscar por usuario o nombre')) ?>">
        <button type="submit" class="btn btn--ghost"><?= e(t('Buscar')) ?></button>
    </form>

    <?php if ($openChat !== null): ?>
        <div class="admin-settings__body" style="border-top:1px solid var(--border)">
            <p>
                <strong><?= e($openChat['display_name']) ?></strong>
                · @<?= e($openChat['username']) ?>
                <?php
                $paused = (int) ($openChat['manual_pause'] ?? 0) === 1
                    || (!empty($openChat['auto_paused_until']) && strtotime((string) $openChat['auto_paused_until']) > time());
                ?>
                <span class="<?= cx('chip', $paused ? 'chip--warning' : 'chip--success') ?>">
                    <?= $paused ? e(t('Auto en pausa')) : e(t('Auto activo')) ?>
                </span>
            </p>
            <div style="max-height:320px;overflow:auto;background:var(--surface-2);border-radius:12px;padding:.75rem;margin:.5rem 0">
                <?php if ($history === []): ?>
                    <p class="content-row__muted"><?= e(t('Sin mensajes.')) ?></p>
                <?php else: ?>
                    <?php foreach ($history as $m): ?>
                        <?php $mine = (int) $m['sender_id'] === $accountId; ?>
                        <p style="margin:.35rem 0;text-align:<?= $mine ? 'right' : 'left' ?>">
                            <span style="display:inline-block;max-width:85%;padding:.4rem .7rem;border-radius:12px;background:<?= $mine ? 'var(--surface-4)' : 'var(--surface-3)' ?>">
                                <?= e(trim((string) ($m['body'] ?? '')) !== '' ? (string) $m['body'] : '[adjunto]') ?>
                                <?php if (!empty($m['sent_by_michael'])): ?><small class="content-row__muted"> · auto</small><?php endif; ?>
                            </span>
                        </p>
                    <?php endforeach; ?>
                <?php endif; ?>
            </div>
            <form method="post" action="<?= e($action) ?>">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="reply">
                <input type="hidden" name="conversation_id" value="<?= (int) $openChat['conversation_id'] ?>">
                <div class="field">
                    <label class="sr-only" for="michael-reply"><?= e(t('Mensaje')) ?></label>
                    <textarea class="textarea" id="michael-reply" name="reply" rows="3" required<?= $isPreview ? ' disabled' : '' ?>></textarea>
                </div>
                <div class="admin-actions">
                    <button type="submit" class="btn btn--primary"<?= $isPreview ? ' disabled' : '' ?>><?= e(t('Enviar como la cuenta')) ?></button>
                </div>
            </form>
            <div class="admin-actions" style="gap:.5rem;flex-wrap:wrap">
                <form method="post" action="<?= e($action) ?>">
                    <?= csrf_field() ?>
                    <input type="hidden" name="action" value="<?= $paused ? 'resume_chat' : 'pause_chat' ?>">
                    <input type="hidden" name="conversation_id" value="<?= (int) $openChat['conversation_id'] ?>">
                    <input type="hidden" name="peer_user_id" value="<?= (int) $openChat['peer_user_id'] ?>">
                    <button type="submit" class="btn btn--ghost"<?= $isPreview ? ' disabled' : '' ?>>
                        <?= $paused ? e(t('Reanudar auto')) : e(t('Pausar auto')) ?>
                    </button>
                </form>
                <?php if ($canConfigure): ?>
                    <form method="post" action="<?= e($action) ?>" onsubmit="return confirm('¿Borrar memoria de esta persona?');">
                        <?= csrf_field() ?>
                        <input type="hidden" name="action" value="clear_memory">
                        <input type="hidden" name="conversation_id" value="<?= (int) $openChat['conversation_id'] ?>">
                        <input type="hidden" name="peer_user_id" value="<?= (int) $openChat['peer_user_id'] ?>">
                        <button type="submit" class="btn btn--ghost"<?= $isPreview ? ' disabled' : '' ?>><?= e(t('Borrar memoria')) ?></button>
                    </form>
                <?php endif; ?>
                <a class="btn btn--ghost" href="<?= e(url('admin/michael-ai.php', ['q' => $q !== '' ? $q : null])) ?>"><?= e(t('Cerrar chat')) ?></a>
            </div>
        </div>
    <?php endif; ?>

    <div class="table-wrap">
        <table class="table">
            <thead>
                <tr>
                    <th><?= e(t('Persona')) ?></th>
                    <th><?= e(t('Último')) ?></th>
                    <th><?= e(t('Msgs')) ?></th>
                    <th></th>
                </tr>
            </thead>
            <tbody>
                <?php if ($chats === []): ?>
                    <tr><td colspan="4" class="content-row__muted"><?= e(t('Sin conversaciones aún.')) ?></td></tr>
                <?php else: ?>
                    <?php foreach ($chats as $c): ?>
                        <tr>
                            <td>
                                <strong><?= e($c['display_name']) ?></strong><br>
                                <span class="content-row__muted">@<?= e($c['username']) ?></span>
                            </td>
                            <td class="content-row__muted"><?= e((string) ($c['last_message_at'] ?? '—')) ?></td>
                            <td><?= (int) ($c['inbound_count'] ?? 0) ?> / <?= (int) ($c['outbound_count'] ?? 0) ?></td>
                            <td><a href="<?= e(url('admin/michael-ai.php', ['chat' => (int) $c['conversation_id'], 'q' => $q !== '' ? $q : null])) ?>"><?= e(t('Abrir')) ?></a></td>
                        </tr>
                    <?php endforeach; ?>
                <?php endif; ?>
            </tbody>
        </table>
    </div>
    <?php if ($prevUrl || $nextUrl): ?>
        <div class="admin-actions" style="padding:1rem">
            <?php if ($prevUrl): ?><a class="btn btn--ghost" href="<?= e($prevUrl) ?>"><?= e(t('Anterior')) ?></a><?php endif; ?>
            <?php if ($nextUrl): ?><a class="btn btn--ghost" href="<?= e($nextUrl) ?>"><?= e(t('Siguiente')) ?></a><?php endif; ?>
        </div>
    <?php endif; ?>
</section>

<details class="panel" style="margin-top:1rem">
    <summary class="panel__head"><h2><?= icon('history') ?> <?= e(t('Historial administrativo')) ?></h2></summary>
    <div class="admin-settings__body">
        <?php if ($logs === []): ?>
            <p class="content-row__muted"><?= e(t('Sin acciones registradas.')) ?></p>
        <?php else: ?>
            <ul class="list">
                <?php foreach ($logs as $log): ?>
                    <li>
                        <strong><?= e((string) $log['action']) ?></strong>
                        · <?= e((string) ($log['staff_username'] ?? 'sistema')) ?>
                        · <?= e((string) $log['created_at']) ?>
                        <?php if ($log['detail'] !== ''): ?>
                            <br><span class="content-row__muted"><?= e((string) $log['detail']) ?></span>
                        <?php endif; ?>
                    </li>
                <?php endforeach; ?>
            </ul>
        <?php endif; ?>
    </div>
</details>