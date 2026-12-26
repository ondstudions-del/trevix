<?php

use Trevix\Core\View;
use Trevix\Services\Giphy;

/**
 * @var array      $conversations  bandeja (Conversation::inbox)
 * @var array|null $active         conversación abierta (Conversation::findFor)
 * @var array      $messages       mensajes de la conversación abierta, en orden cronológico
 * @var bool       $hasOlder
 * @var array|null $draftTo        persona a la que se escribe por primera vez
 * @var string|null $blockedReason motivo por el que no se puede escribir
 * @var array|null $newSearch      ['term' => string, 'users' => list] para "Nuevo mensaje"
 * @var int        $viewerId
 * @var int        $maxBody
 */
$before = $before ?? 0;
$partner = $active['user'] ?? $draftTo;
$hasChat = $partner !== null;
$isGroup = ($active['type'] ?? 'direct') === 'group';
$showPanel = $hasChat || $newSearch !== null || !empty($lockedChat);

$lastMessage = $messages !== [] ? end($messages) : null;
$lastMine = $lastMessage !== null && $lastMessage['deleted_at'] === null && (int) $lastMessage['sender_id'] === $viewerId;
$seen = $lastMine && $active !== null && (int) ($active['partner_last_read'] ?? 0) >= (int) $lastMessage['id'];
$imageRules = (array) \Trevix\Core\Config::get('app.uploads.image');
?>
<div class="<?= cx('messenger', ['has-active' => $showPanel]) ?>">
    <aside class="messenger__list" aria-label="<?= e(t('Conversaciones')) ?>">
        <header class="messenger__list-head">
            <h1 class="messenger__title"><?= e(t('Mensajes')) ?></h1>
            <?php if ($viewerId > 0): ?>
                <a class="icon-btn" href="<?= e(url('messages.php', ['new' => 1])) ?>" aria-label="<?= e(t('Nuevo mensaje')) ?>" data-tooltip="<?= e(t('Nuevo mensaje')) ?>"><?= icon('message-square-plus') ?></a>
            <?php else: ?>
                <button type="button" class="icon-btn" aria-label="<?= e(t('Nuevo mensaje')) ?>" disabled data-tooltip="<?= e(t('Inicia sesión para escribir')) ?>"><?= icon('message-square-plus') ?></button>
            <?php endif; ?>
        </header>
        <?php if (!empty($privateMode)): ?>
            <div class="private-chats-bar">
                <?= icon('lock-keyhole') ?>
                <strong><?= e(t('Chats privados')) ?></strong>
                <a class="btn btn--ghost btn--sm" href="<?= e(url('messages.php', ['lock' => 1])) ?>"><?= e(t('Cerrar')) ?></a>
            </div>
            <?php if ($conversations === []): ?>
                <p class="messenger__empty"><?= e(t('No tienes chats privados. Abre un chat y elige «Mover a chats privados» en sus opciones.')) ?></p>
            <?php endif; ?>
        <?php elseif ($viewerId > 0): ?>
            <form class="search-field search-field--sm" method="get" action="<?= e(url('messages.php')) ?>" role="search">
                <?= icon('search') ?>
                <label class="sr-only" for="conv-filter"><?= e(t('Buscar conversaciones')) ?></label>
                <input id="conv-filter" type="search" name="q" value="<?= e($searchTerm ?? '') ?>" maxlength="80" placeholder="<?= e(t('Buscar conversaciones')) ?>"
                    autocomplete="off" data-filter-input="#conv-items">
            </form>
            <?php if ($conversations === []): ?>
                <p class="messenger__empty">
                    <?= ($searchTerm ?? '') !== ''
                        ? e(t('Ningún chat ni mensaje coincide con «{term}».', ['term' => $searchTerm]))
                        : t('Aún no tienes conversaciones. Escribe a alguien con el botón {button} o desde su perfil.', ['button' => '<strong>' . e(t('Nuevo mensaje')) . '</strong>']) ?>
                </p>
            <?php endif; ?>
        <?php elseif ($conversations === []): ?>
            <p class="messenger__empty"><?= t('Aún no tienes conversaciones. Escribe a alguien con el botón {button} o desde su perfil.', ['button' => '<strong>' . e(t('Nuevo mensaje')) . '</strong>']) ?></p>
        <?php endif; ?>

        <ul class="conv-list" id="conv-items">
            <?php foreach ($conversations as $conversation): ?>
                <?php $isActive = $active !== null && $active['id'] === $conversation['id'];
                $convIsGroup = ($conversation['type'] ?? 'direct') === 'group';
                $convVerified = $convIsGroup ? !empty($conversation['group']['is_verified']) : !empty($conversation['user']['is_verified']); ?>
                <li data-filter-text="<?= e(mb_strtolower($conversation['user']['display_name'] . ' ' . $conversation['user']['username'])) ?>">
                    <a class="<?= cx('conv', ['is-active' => $isActive, 'is-unread' => $conversation['unread'] > 0]) ?>"
                        href="<?= e(url('messages.php', ['c' => $conversation['id']])) ?>" <?= $isActive ? 'aria-current="page"' : '' ?>>
                        <span class="conv__avatar">
                            <?= avatar($conversation['user'], 'md') ?>
                            <?php if ($conversation['online']): ?><span class="presence" aria-label="<?= e(t('En línea')) ?>"></span><?php endif; ?>
                        </span>
                        <span class="conv__text">
                            <span class="conv__top">
                                <span class="conv__name"><?= e($conversation['user']['display_name']) ?> <?= $convVerified ? icon('badge-check', 'verified', $convIsGroup ? t('Grupo verificado') : t('Cuenta verificada')) : '' ?></span>
                                <span class="conv__time"><?= time_tag((string) $conversation['last_message_at']) ?></span>
                            </span>
                            <span class="conv__preview">
                                <?php if ($conversation['muted']): ?><?= icon('bell-off', 'conv__muted', t('Silenciada')) ?><?php endif; ?>
                                <?= e((string) $conversation['preview']) ?>
                            </span>
                        </span>
                        <?php if ($conversation['unread'] > 0): ?>
                            <span class="badge-count badge-count--static" aria-label="<?= e(t('{n} sin leer', ['n' => (int) $conversation['unread']])) ?>"><?= $conversation['unread'] > 99 ? '99+' : (int) $conversation['unread'] ?></span>
                        <?php endif; ?>
                    </a>
                </li>
            <?php endforeach; ?>
        </ul>
    </aside>

    <section class="messenger__chat" aria-label="<?= e($newSearch !== null ? t('Nuevo mensaje') : t('Conversación')) ?>">
        <?php if ($newSearch !== null): ?>
            <header class="chat__head">
                <a class="icon-btn chat__back" href="<?= e(url('messages.php')) ?>" aria-label="<?= e(t('Volver a conversaciones')) ?>"><?= icon('arrow-left') ?></a>
                <h2 class="chat__name"><?= e(t('Nuevo mensaje')) ?></h2>
            </header>
            <div class="new-message">
                <form class="new-message__search" method="get" action="<?= e(url('messages.php')) ?>" role="search">
                    <input type="hidden" name="new" value="1">
                    <div class="search-field">
                        <?= icon('search') ?>
                        <label class="sr-only" for="new-message-q"><?= e(t('Buscar personas')) ?></label>
                        <input id="new-message-q" type="search" name="q" value="<?= e($newSearch['term']) ?>" maxlength="60"
                            placeholder="<?= e(t('Busca por nombre o @usuario')) ?>" autocomplete="off" autofocus>
                    </div>
                    <button type="submit" class="btn btn--primary btn--sm"><?= e(t('Buscar')) ?></button>
                </form>
                <p class="new-message__label"><?= e($newSearch['term'] !== '' ? t('Resultados') : t('Personas que sigues')) ?></p>
                <?php if ($newSearch['users'] === []): ?>
                    <p class="messenger__empty">
                        <?= $newSearch['term'] !== ''
                            ? e(t('No encontramos a nadie con «{term}».', ['term' => $newSearch['term']]))
                            : e(t('Aún no sigues a nadie. Busca a una persona por su nombre o usuario.')) ?>
                    </p>
                <?php else: ?>
                    <ul class="user-list">
                        <?php foreach ($newSearch['users'] as $person): ?>
                            <li class="user-row">
                                <a class="user-row__link" href="<?= e(profile_url($person)) ?>">
                                    <?= avatar($person, 'md') ?>
                                    <span class="user-row__text">
                                        <span class="user-row__name"><?= e($person['display_name']) ?></span>
                                        <span class="user-row__meta">@<?= e($person['username']) ?></span>
                                    </span>
                                </a>
                                <a class="btn btn--sm btn--secondary" href="<?= e(url('messages.php', ['to' => $person['username']])) ?>"><?= icon('send') ?> <?= e(t('Escribir')) ?></a>
                            </li>
                        <?php endforeach; ?>
                    </ul>
                <?php endif; ?>
            </div>

        <?php elseif (!empty($lockedChat)): ?>
            <header class="chat__head">
                <a class="icon-btn chat__back" href="<?= e(url('messages.php')) ?>" aria-label="<?= e(t('Volver a conversaciones')) ?>"><?= icon('arrow-left') ?></a>
                <h2 class="chat__name"><?= e(t('Chat privado')) ?></h2>
            </header>
            <form class="private-unlock" method="post" action="<?= e(url('api/messages.php')) ?>">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="private_unlock">
                <input type="hidden" name="c" value="<?= (int) $lockedChat ?>">
                <?= icon('lock-keyhole') ?>
                <p><?= e(t('Este chat es privado. Escribe tu PIN para abrirlo.')) ?></p>
                <label class="sr-only" for="private-unlock-pin"><?= e(t('PIN de los chats privados')) ?></label>
                <input class="input" id="private-unlock-pin" name="pin" type="password" inputmode="numeric" pattern="[0-9]{4,8}" minlength="4" maxlength="8"
                    autocomplete="off" required autofocus>
                <button type="submit" class="btn btn--primary"><?= e(t('Abrir')) ?></button>
            </form>

        <?php elseif ($hasChat): ?>
            <?php
            $available = $active === null || $active['available'];
            $online = $active['online'] ?? false;
            $linkProfile = $available && !$isGroup;
            $groupStatus = $isGroup ? tn((int) ($active['group']['members_count'] ?? 0), 'Grupo · {n} participante', 'Grupo · {n} participantes') : '';
            ?>
            <header class="chat__head">
                <a class="icon-btn chat__back" href="<?= e(url('messages.php', !empty($active['private']) ? ['private' => 1] : [])) ?>" aria-label="<?= e(t('Volver a conversaciones')) ?>"><?= icon('arrow-left') ?></a>
                <?php if ($linkProfile): ?>
                    <a class="chat__who" href="<?= e(profile_url($partner)) ?>">
                <?php else: ?>
                    <span class="chat__who">
                <?php endif; ?>
                    <span class="conv__avatar">
                        <?= avatar($partner, 'md') ?>
                        <span class="presence" data-chat-presence <?= $online ? '' : 'hidden' ?>></span>
                    </span>
                    <span>
                        <span class="chat__name"><?= e($partner['display_name']) ?> <?= (!empty($partner['is_verified']) || ($isGroup && !empty($active['group']['is_verified']))) ? icon('badge-check', 'verified', $isGroup ? t('Grupo verificado') : t('Cuenta verificada')) : '' ?></span>
                        <?php $offline = $isGroup ? $groupStatus : ($available ? '@' . $partner['username'] : t('Cuenta no disponible')); ?>
                        <span class="chat__status" data-chat-status data-offline="<?= e($offline) ?>">
                            <?= $online ? e(t('En línea')) : e($offline) ?>
                        </span>
                    </span>
                <?= $linkProfile ? '</a>' : '</span>' ?>
                <?php if ($linkProfile && $viewerId > 0): ?>
                    <a class="icon-btn" href="<?= e(url('gifts.php', ['to' => $partner['username'], 'context' => 'message'])) ?>"
                        aria-label="<?= e(t('Enviar un regalo')) ?>" data-tooltip="<?= e(t('Enviar un regalo')) ?>"><?= icon('gift') ?></a>
                <?php endif; ?>
                <?php if ($active !== null && $viewerId > 0): ?>
                    <div class="dropdown" data-dropdown>
                        <button type="button" class="icon-btn" data-dropdown-trigger aria-haspopup="menu" aria-expanded="false" aria-label="<?= e(t('Opciones de la conversación')) ?>"><?= icon('ellipsis') ?></button>
                        <div class="dropdown__menu" role="menu" hidden>
                            <?php if ($linkProfile): ?>
                                <a class="dropdown__item" role="menuitem" href="<?= e(profile_url($partner)) ?>"><?= icon('user') ?> <?= e(t('Ver perfil')) ?></a>
                            <?php endif; ?>
                            <button type="button" class="dropdown__item js-only" role="menuitem" data-quick-reactions-open><?= icon('smile') ?> <?= e(t('Reacciones rápidas')) ?></button>
                            <form method="post" action="<?= e(url('api/messages.php')) ?>">
                                <?= csrf_field() ?>
                                <input type="hidden" name="action" value="mute">
                                <input type="hidden" name="c" value="<?= (int) $active['id'] ?>">
                                <input type="hidden" name="muted" value="<?= $active['muted'] ? '0' : '1' ?>">
                                <button type="submit" class="dropdown__item" role="menuitem">
                                    <?= $active['muted'] ? icon('bell') . ' ' . e(t('Activar avisos')) : icon('bell-off') . ' ' . e(t('Silenciar conversación')) ?>
                                </button>
                            </form>
                            <form method="post" action="<?= e(url('api/messages.php')) ?>">
                                <?= csrf_field() ?>
                                <input type="hidden" name="action" value="private">
                                <input type="hidden" name="c" value="<?= (int) $active['id'] ?>">
                                <input type="hidden" name="private" value="<?= !empty($active['private']) ? '0' : '1' ?>">
                                <button type="submit" class="dropdown__item" role="menuitem">
                                    <?= icon('lock-keyhole') ?> <?= e(!empty($active['private']) ? t('Quitar de chats privados') : t('Mover a chats privados')) ?>
                                </button>
                            </form>
                        </div>
                    </div>
                <?php endif; ?>
            </header>

            <div class="chat__messages" data-chat-scroll aria-live="polite"
                <?php if ($active !== null && $viewerId > 0 && $before === 0): ?>
                    data-chat-poll="<?= e(url('api/messages.php')) ?>" data-conversation="<?= (int) $active['id'] ?>"
                    data-last-id="<?= $lastMessage !== null ? (int) $lastMessage['id'] : 0 ?>"
                    data-first-id="<?= $messages !== [] ? (int) $messages[0]['id'] : 0 ?>"
                    data-quick-reactions="<?= e((string) json_encode(array_values($quickReactions ?? []), JSON_UNESCAPED_UNICODE)) ?>"
                <?php endif; ?>>
                <?php if ($hasOlder): ?>
                    <div class="chat__older">
                        <a class="btn btn--ghost btn--sm" href="<?= e(url('messages.php', ['c' => $active['id'], 'before' => (int) $messages[0]['id']])) ?>" data-chat-older><?= e(t('Cargar mensajes anteriores')) ?></a>
                    </div>
                <?php else: ?>
                    <div class="chat__intro">
                        <?= avatar($partner, 'lg') ?>
                        <strong><?= e($partner['display_name']) ?></strong>
                        <?php if ($isGroup): ?>
                            <span><?= e($groupStatus) ?></span>
                            <?php if (($active['group']['description'] ?? '') !== ''): ?>
                                <span><?= e((string) $active['group']['description']) ?></span>
                            <?php endif; ?>
                        <?php elseif ($available): ?>
                            <span>@<?= e($partner['username']) ?></span>
                        <?php endif; ?>
                        <?php if (!empty($active['e2ee'])): ?>
                            <span><?= e(t('Los mensajes de este chat se muestran aquí. Para escribir, usa la app TREVIX.')) ?></span>
                        <?php elseif ($messages === []): ?>
                            <span><?= e(t('Los mensajes privados solo los ven los participantes de la conversación.')) ?></span>
                        <?php endif; ?>
                    </div>
                <?php endif; ?>
                <div class="chat__list" data-chat-list>
                    <?php foreach ($messages as $message): ?>
                        <?php View::partial('message', [
                            'message' => $message, 'viewerId' => $viewerId, 'isGroup' => $isGroup,
                            'partnerName' => $isGroup ? '' : (string) (($active['nickname'] ?? null) ?: $active['user']['display_name']),
                        ]); ?>
                    <?php endforeach; ?>
                </div>
                <p class="chat__seen" data-chat-seen data-seen-id="<?= (int) ($active['partner_last_read'] ?? 0) ?>" <?= $seen ? '' : 'hidden' ?>><?= icon('check-check') ?> <?= e(t('Visto')) ?></p>
                <?php if ($before > 0): ?>
                    <div class="chat__older">
                        <a class="btn btn--ghost btn--sm" href="<?= e(url('messages.php', ['c' => $active['id']])) ?>"><?= e(t('Ir a los mensajes recientes')) ?></a>
                    </div>
                <?php endif; ?>
            </div>

            <?php if ($blockedReason !== null): ?>
                <p class="chat__blocked"><?= icon('lock') ?> <?= e($blockedReason) ?></p>
            <?php else: ?>
                <form class="chat__composer" method="post" action="<?= e(url('api/messages.php')) ?>" enctype="multipart/form-data" data-chat-form>
                    <?= csrf_field() ?>
                    <input type="hidden" name="action" value="send">
                    <?php if ($active !== null): ?>
                        <input type="hidden" name="c" value="<?= (int) $active['id'] ?>">
                    <?php else: ?>
                        <input type="hidden" name="to" value="<?= e($partner['username']) ?>">
                    <?php endif; ?>
                    <div class="chat__attachment" data-chat-attachment hidden>
                        <img alt="" data-chat-attachment-img>
                        <span data-chat-attachment-name></span>
                        <button type="button" class="icon-btn icon-btn--sm" aria-label="<?= e(t('Quitar imagen')) ?>" data-chat-attachment-clear><?= icon('x') ?></button>
                    </div>
                    <?php View::partial('gif-field'); ?>
                    <div class="voice-recorder" data-voice-recorder hidden>
                        <span class="voice-recorder__dot" aria-hidden="true"></span>
                        <span class="voice-recorder__label" data-voice-label><?= e(t('Grabando…')) ?> <span class="voice-recorder__time" data-voice-time>0:00</span></span>
                        <audio controls preload="metadata" data-voice-preview hidden></audio>
                        <label class="voice-recorder__once" data-tooltip="<?= e(t('Se podrá escuchar una sola vez')) ?>">
                            <input type="checkbox" name="view_once" value="1" data-voice-once-toggle>
                            <span><?= icon('eye') ?> <?= e(t('Una sola vez')) ?></span>
                        </label>
                        <button type="button" class="icon-btn icon-btn--sm" data-voice-cancel aria-label="<?= e(t('Descartar nota de voz')) ?>" data-tooltip="<?= e(t('Descartar')) ?>"><?= icon('trash-2') ?></button>
                        <button type="button" class="btn btn--secondary btn--sm" data-voice-stop><?= icon('square') ?> <?= e(t('Detener')) ?></button>
                    </div>
                    <label class="icon-btn icon-btn--accent chat__attach" for="chat-image" data-tooltip="<?= e(t('Adjuntar imagen')) ?>">
                        <?= icon('image') ?><span class="sr-only"><?= e(t('Adjuntar imagen')) ?></span>
                    </label>
                    <?php if (Giphy::enabled()): ?>
                        <button type="button" class="icon-btn icon-btn--accent chat__attach js-only" data-gif-open data-tooltip="<?= e(t('GIF y stickers')) ?>">
                            <?= icon('sticker') ?><span class="sr-only"><?= e(t('Enviar un GIF o sticker')) ?></span>
                        </button>
                    <?php endif; ?>
                    <button type="button" class="icon-btn icon-btn--accent chat__attach js-only" data-voice-start data-tooltip="<?= e(t('Nota de voz')) ?>">
                        <?= icon('mic') ?><span class="sr-only"><?= e(t('Grabar una nota de voz')) ?></span>
                    </button>
                    <input class="sr-only" id="chat-image" type="file" name="image" accept="<?= e(implode(',', $imageRules['mimes'])) ?>"
                        data-max-bytes="<?= (int) $imageRules['max_bytes'] ?>" data-chat-image>
                    <label class="sr-only" for="chat-input"><?= e(t('Escribe un mensaje')) ?></label>
                    <textarea class="chat__input" id="chat-input" name="body" rows="1" maxlength="<?= $maxBody ?>" placeholder="<?= e(t('Escribe un mensaje…')) ?>" data-autosize data-chat-input></textarea>
                    <button type="submit" class="btn btn--primary btn--icon" aria-label="<?= e(t('Enviar mensaje')) ?>"><?= icon('send') ?></button>
                </form>
            <?php endif; ?>

        <?php else: ?>
            <?php View::partial('empty-state', [
                'icon' => 'send', 'heading' => 'Tus mensajes',
                'text' => 'Selecciona una conversación o empieza una nueva. Los mensajes privados solo los ven los participantes.',
                'actionHref' => $viewerId > 0 ? url('messages.php', ['new' => 1]) : null, 'actionLabel' => 'Nuevo mensaje',
            ]); ?>
        <?php endif; ?>
    </section>
</div>
<?php if ($viewerId > 0 && ($active ?? null) !== null): ?>
    <?php $maxQuick = (int) ($maxQuickReactions ?? 6); $current = array_values($quickReactions ?? []); ?>
    <dialog class="modal quick-reactions" id="quick-reactions" aria-labelledby="quick-reactions-title">
        <form method="post" action="<?= e(url('api/messages.php')) ?>" data-quick-reactions-form>
            <header class="modal__header">
                <h2 class="modal__title" id="quick-reactions-title"><?= e(t('Reacciones rápidas')) ?></h2>
                <button type="button" class="icon-btn" data-close-dialog aria-label="<?= e(t('Cerrar')) ?>"><?= icon('x') ?></button>
            </header>
            <div class="modal__body">
                <?= csrf_field() ?>
                <input type="hidden" name="action" value="quick_reactions">
                <input type="hidden" name="c" value="<?= (int) $active['id'] ?>">
                <p class="field__hint"><?= e(t('Elige hasta {n} emojis. El primero se usa al hacer doble clic en un mensaje.', ['n' => $maxQuick])) ?></p>
                <div class="quick-reactions__slots">
                    <?php for ($i = 0; $i < $maxQuick; $i++): ?>
                        <input class="input quick-reactions__slot" type="text" name="reactions[]" maxlength="16" autocomplete="off"
                            value="<?= e((string) ($current[$i] ?? '')) ?>" aria-label="<?= e(t('Reacción {n}', ['n' => $i + 1])) ?>" data-quick-slot>
                    <?php endfor; ?>
                </div>
                <p class="field__hint"><?= e(t('Toca un emoji para ponerlo en el siguiente espacio libre, o escribe el que quieras.')) ?></p>
                <div class="quick-reactions__palette js-only">
                    <?php foreach (['❤️', '🖤', '😂', '😮', '😢', '😡', '👍', '🔥', '🙏', '👏', '🎉', '😍', '🥰', '😎', '🤔', '💯', '✨', '🤍'] as $emoji): ?>
                        <button type="button" class="quick-reactions__emoji" data-quick-pick="<?= e($emoji) ?>"><?= e($emoji) ?></button>
                    <?php endforeach; ?>
                </div>
            </div>
            <footer class="modal__footer">
                <button type="button" class="btn btn--ghost js-only" data-quick-reset="<?= e((string) json_encode(array_values($defaultReactions ?? []), JSON_UNESCAPED_UNICODE)) ?>"><?= e(t('Restablecer')) ?></button>
                <button type="submit" class="btn btn--primary"><?= e(t('Guardar')) ?></button>
            </footer>
        </form>
    </dialog>
<?php endif; ?>
<?php if ($viewerId > 0): ?>
    <script src="<?= e(asset('js/messages.js')) ?>" defer></script>
<?php endif; ?>
