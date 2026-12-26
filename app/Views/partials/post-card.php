<?php

use Trevix\Core\Auth;
use Trevix\Core\View;

/**
 * Tarjeta de publicación con la estructura que devuelve Post::feed().
 * Me gusta y guardar son formularios reales: funcionan sin JavaScript y posts.js los envía con fetch.
 *
 * @var array      $post
 * @var array|null $viewer
 * @var int|null   $sponsoredId Campaña de ODA-DS cuando la publicación se muestra como anuncio en el feed.
 */
$sponsoredId ??= null;
$author = $post['user'];
$media = $post['media'] ?? [];
$mediaCount = count($media);
$isThread = ($post['format'] ?? 'post') === 'thread';
$isOwn = !empty($viewer) && (int) $viewer['id'] === (int) $author['id'];
$postId = (int) $post['id'];
$authorId = 'post-' . $postId . '-author';
$postUrl = url('post.php', ['id' => $postId]);
$canInteract = Auth::check();

$song = $post['song'] ?? null;
$songLyrics = trim((string) ($song['lyrics'] ?? ''));
$bodyText = trim((string) ($post['body'] ?? ''));
$bodyLines = array_values(array_filter(array_map('trim', preg_split('/\r\n|\r|\n/', $bodyText) ?: [])));
$lyricsFromBody = $song !== null && $mediaCount === 0 && $songLyrics === '' && count($bodyLines) >= 3;
$postLyrics = $songLyrics !== '' ? $songLyrics : ($lyricsFromBody ? $bodyText : '');
$noteBubble = $bodyText !== '' && $background === null && $mediaCount === 0 && $song === null && $gif === null && empty($post['poll'])
    && empty($post['shared']) && mb_strlen($bodyText) <= 220;
$gif = $post['gif'] ?? null;
$event = $post['event'] ?? null;
$lifeEvent = $post['life_event'] ?? null;
$location = $post['location'] ?? null;
$background = ($post['background'] ?? null) ?: null;
$isRepost = ($post['body'] ?? '') === '' && $mediaCount === 0 && $song === null && $gif === null && $event === null && $lifeEvent === null
    && (!empty($post['shared']) || !empty($post['shared_missing']));
$canFeature = !empty($viewer) && Auth::check() && \Trevix\Services\Moderation::isAdmin($viewer)
    && ($post['visibility'] ?? 'public') === 'public' && ($post['community']['visibility'] ?? 'public') === 'public';
// Al compartir un "compartido" se comparte la publicación original.
$shareTarget = $isRepost ? ($post['shared'] ?? null) : $post;
$privateCommunity = ($shareTarget['community']['visibility'] ?? 'public') === 'private';
$canShare = $canInteract && $shareTarget !== null && ($shareTarget['visibility'] ?? 'public') === 'public' && !$privateCommunity;
$shareHint = match (true) {
    $shareTarget === null => t('La publicación original ya no está disponible'),
    $privateCommunity     => t('Las publicaciones de comunidades privadas no se pueden compartir'),
    default               => t('Solo se pueden compartir publicaciones públicas'),
};
// La página de la comunidad marca las publicaciones que quien mira puede moderar.
$canModerate = $canInteract && !$isOwn && !empty($post['community']['can_moderate']);
$visibilityIcons = [
    'followers'   => ['users', t('Visible para seguidores')],
    'private'     => ['lock', t('Solo tú puedes verla')],
    'subscribers' => ['crown', t('Exclusiva para suscriptores')],
];
$loginHint = 'data-tooltip="' . e(t('Inicia sesión para dar me gusta, comentar o guardar')) . '"';
$playHint = t('Inicia sesión para reproducir');
?>
<article class="<?= cx('post', ['post--thread' => $isThread, 'post--featured' => !empty($post['featured']), 'post--sponsored' => $sponsoredId !== null]) ?>" aria-labelledby="<?= $authorId ?>" data-post-id="<?= $postId ?>">
    <?php if ($sponsoredId !== null): ?>
        <p class="post__context post__context--sponsored">
            <?= icon('megaphone') ?> <?= e(t('Patrocinador')) ?>
            <a href="<?= e(url('ads.php', ['go' => $sponsoredId])) ?>"><?= e(t('Ver publicación')) ?></a>
        </p>
    <?php elseif (!empty($post['featured'])): ?>
        <p class="post__context post__context--featured"><?= icon('star') ?> <?= e(t('Destacado')) ?></p>
    <?php endif; ?>
    <?php if ($isRepost): ?>
        <p class="post__context"><?= icon('repeat-2') ?> <?= e($isOwn ? t('Compartiste') : t('{name} compartió', ['name' => $author['display_name']])) ?></p>
    <?php endif; ?>
    <header class="post__header">
        <a class="post__avatar" href="<?= e(profile_url($author)) ?>" tabindex="-1" aria-hidden="true"><?= avatar($author, 'md') ?></a>
        <div class="post__meta">
            <div class="post__byline">
                <a class="post__author" id="<?= $authorId ?>" href="<?= e(profile_url($author)) ?>"><?= e($author['display_name']) ?></a>
                <?= !empty($author['is_verified']) ? icon('badge-check', 'verified', t('Cuenta verificada')) : '' ?>
                <span class="post__handle">@<?= e($author['username']) ?></span>
                <span class="post__dot" aria-hidden="true">·</span>
                <a class="post__time" href="<?= e($postUrl) ?>"><?= time_tag($post['created_at']) ?></a>
                <?php if (!empty($post['is_edited'])): ?>
                    <span class="post__edited">· <?= e(t('editado')) ?></span>
                <?php endif; ?>
                <?php if (isset($visibilityIcons[$post['visibility'] ?? 'public'])): ?>
                    <?php [$visIcon, $visLabel] = $visibilityIcons[$post['visibility']]; ?>
                    <span class="post__visibility" data-tooltip="<?= e($visLabel) ?>"><?= icon($visIcon, '', $visLabel) ?></span>
                <?php endif; ?>
                <?php if (!empty($post['is_adult'])): ?>
                    <span class="post__adult" data-tooltip="<?= e(t('Contenido para adultos: no se muestra a menores de edad')) ?>">+18</span>
                <?php endif; ?>
            </div>
            <?php if (!empty($post['community'])): ?>
                <a class="post__community" href="<?= e(community_url($post['community'])) ?>">
                    <?= icon(($post['community']['visibility'] ?? 'public') === 'private' ? 'lock' : 'users-round') ?> <?= e($post['community']['name']) ?> <?= !empty($post['community']['is_verified']) ? icon('badge-check', 'verified', t('Comunidad verificada')) : '' ?>
                </a>
            <?php elseif ($isThread): ?>
                <span class="post__format"><?= icon('messages-square') ?> <?= e(t('Hilo')) ?></span>
            <?php endif; ?>
            <?php if ($location !== null): ?>
                <?php if ($location['lat'] !== null && $location['lng'] !== null): ?>
                    <a class="post__location" href="<?= e('https://www.openstreetmap.org/?mlat=' . $location['lat'] . '&mlon=' . $location['lng'] . '#map=13/' . $location['lat'] . '/' . $location['lng']) ?>"
                        target="_blank" rel="noopener noreferrer"><?= icon('map-pin') ?> <?= e($location['name']) ?></a>
                <?php else: ?>
                    <span class="post__location"><?= icon('map-pin') ?> <?= e($location['name']) ?></span>
                <?php endif; ?>
            <?php endif; ?>
        </div>

        <div class="dropdown" data-dropdown>
            <button type="button" class="icon-btn icon-btn--sm" data-dropdown-trigger aria-haspopup="menu" aria-expanded="false" aria-label="<?= e(t('Opciones de la publicación')) ?>">
                <?= icon('ellipsis') ?>
            </button>
            <div class="dropdown__menu" role="menu" hidden>
                <?php if ($isOwn && $canInteract): ?>
                    <a class="dropdown__item" role="menuitem" href="<?= e(url('edit-post.php', ['id' => $postId])) ?>"><?= icon('pencil') ?> <?= e(t('Editar publicación')) ?></a>
                    <?php if (\Trevix\Models\User::isCreator($viewer) && array_filter($media, static fn (array $m): bool => $m['type'] === 'video') !== []): ?>
                        <a class="dropdown__item" role="menuitem" href="<?= e(url('playlist.php', ['add' => $postId])) ?>"><?= icon('list') ?> <?= e(t('Agregar a una lista')) ?></a>
                    <?php endif; ?>
                    <?php if (($post['visibility'] ?? '') === 'public' && empty($post['community']) && !$isRepost): ?>
                        <a class="dropdown__item" role="menuitem" href="<?= e(url('ads.php', ['kind' => 'post', 'target' => $postId])) ?>"><?= icon('megaphone') ?> <?= e(t('Promocionar con ODA-DS')) ?></a>
                    <?php endif; ?>
                    <form method="post" action="<?= e(url('api/posts.php')) ?>" data-confirm="<?= e(t('¿Eliminar esta publicación? Se borrarán también sus comentarios y archivos. Esta acción no se puede deshacer.')) ?>" data-confirm-label="<?= e(t('Eliminar')) ?>">
                        <?= csrf_field() ?>
                        <input type="hidden" name="action" value="delete">
                        <input type="hidden" name="post_id" value="<?= $postId ?>">
                        <button type="submit" class="dropdown__item dropdown__item--danger" role="menuitem"><?= icon('trash-2') ?> <?= e(t('Eliminar')) ?></button>
                    </form>
                <?php elseif (!$isOwn): ?>
                    <a class="dropdown__item" role="menuitem" href="<?= e(profile_url($author)) ?>"><?= icon('user') ?> <?= e(t('Ver perfil de @{username}', ['username' => $author['username']])) ?></a>
                    <?php if ($canInteract && $sponsoredId === null): ?>
                        <form method="post" action="<?= e(url('api/posts.php')) ?>" data-not-interested>
                            <?= csrf_field() ?>
                            <input type="hidden" name="action" value="not_interested">
                            <input type="hidden" name="post_id" value="<?= $postId ?>">
                            <button type="submit" class="dropdown__item" role="menuitem"><?= icon('eye-off') ?> <?= e(t('No me importa')) ?></button>
                        </form>
                    <?php endif; ?>
                    <?php if ($canInteract): ?>
                        <?php $followsAuthor = !empty($author['viewer_follows']); ?>
                        <form method="post" action="<?= e(url('api/follows.php')) ?>" data-follow-menu
                            data-user-id="<?= (int) $author['id'] ?>" data-username="<?= e($author['username']) ?>" data-private="<?= !empty($author['is_private']) ? '1' : '0' ?>">
                            <?= csrf_field() ?>
                            <input type="hidden" name="action" value="<?= $followsAuthor ? 'unfollow' : 'follow' ?>">
                            <input type="hidden" name="user_id" value="<?= (int) $author['id'] ?>">
                            <button type="submit" class="dropdown__item" role="menuitem">
                                <span class="dropdown__icon" data-follow-icon="none"<?= $followsAuthor ? ' hidden' : '' ?>><?= icon('user-plus') ?></span>
                                <span class="dropdown__icon" data-follow-icon="active"<?= $followsAuthor ? '' : ' hidden' ?>><?= icon('user-minus') ?></span>
                                <span data-follow-label><?= e($followsAuthor ? t('Dejar de seguir a @{username}', ['username' => $author['username']]) : t('Seguir a @{username}', ['username' => $author['username']])) ?></span>
                            </button>
                        </form>
                    <?php endif; ?>
                    <?php if ($canModerate): ?>
                        <form method="post" action="<?= e(url('api/communities.php')) ?>"
                            data-confirm="<?= e(t('¿Quitar esta publicación de {name}? No se borra: vuelve al perfil de su autor.', ['name' => $post['community']['name']])) ?>" data-confirm-label="<?= e(t('Quitar')) ?>">
                            <?= csrf_field() ?>
                            <input type="hidden" name="action" value="remove_post">
                            <input type="hidden" name="community_id" value="<?= (int) $post['community']['id'] ?>">
                            <input type="hidden" name="post_id" value="<?= $postId ?>">
                            <button type="submit" class="dropdown__item dropdown__item--danger" role="menuitem"><?= icon('shield') ?> <?= e(t('Quitar de la comunidad')) ?></button>
                        </form>
                    <?php endif; ?>
                    <a class="dropdown__item dropdown__item--danger" role="menuitem" href="<?= e(url('report.php', ['type' => 'post', 'id' => $postId])) ?>"
                        data-report="post" data-report-id="<?= $postId ?>" data-report-label="<?= e(t('la publicación de @{username}', ['username' => $author['username']])) ?>"><?= icon('flag') ?> <?= e(t('Reportar')) ?></a>
                <?php endif; ?>
                <?php if ($canInteract && $shareTarget !== null): ?>
                    <button type="button" class="dropdown__item js-only" role="menuitem" data-send-post="<?= (int) $shareTarget['id'] ?>"
                        data-send-label="<?= e($shareTarget['user']['display_name'] . ' · @' . $shareTarget['user']['username']) ?>"><?= icon('send') ?> <?= e(t('Enviar por mensaje')) ?></button>
                <?php endif; ?>
                <?php if (($post['visibility'] ?? 'public') === 'public' && ($post['community']['visibility'] ?? 'public') === 'public'): ?>
                    <button type="button" class="dropdown__item js-only" role="menuitem" data-share-out="<?= e($postUrl) ?>" data-share-signal="<?= $postId ?>"
                        data-share-title="<?= e(trim(t('{name} en TREVIX: {text}', ['name' => $author['display_name'], 'text' => mb_strimwidth((string) ($post['body'] ?? ''), 0, 120, '…')]), ': ')) ?>"><?= icon('share-2') ?> <?= e(t('Compartir en otras redes')) ?></button>
                <?php endif; ?>
                <?php if ($canFeature): ?>
                    <form method="post" action="<?= e(url('admin/content.php')) ?>">
                        <?= csrf_field() ?>
                        <input type="hidden" name="id" value="<?= $postId ?>">
                        <input type="hidden" name="action" value="<?= !empty($post['featured']) ? 'unfeature' : 'feature' ?>">
                        <button type="submit" class="dropdown__item" role="menuitem"><?= icon('star') ?> <?= e(!empty($post['featured']) ? t('Quitar de destacadas') : t('Destacar publicación')) ?></button>
                    </form>
                <?php endif; ?>
                <button type="button" class="dropdown__item" role="menuitem" data-copy-url="<?= e($postUrl) ?>"><?= icon('link') ?> <?= e(t('Copiar enlace')) ?></button>
                <?php if (($post['body'] ?? '') !== ''): ?>
                    <button type="button" class="dropdown__item" role="menuitem" data-copy-text="<?= e($post['body']) ?>"><?= icon('copy') ?> <?= e(t('Copiar texto')) ?></button>
                <?php endif; ?>
            </div>
        </div>
    </header>


    <?php if ($lifeEvent !== null): ?>
        <div class="post-life">
            <span class="post-life__icon"><?= icon($lifeEvent['icon']) ?></span>
            <strong class="post-life__label"><?= e(t($lifeEvent['label'])) ?></strong>
        </div>
    <?php endif; ?>

    <?php if (($post['body'] ?? '') !== '' && !$lyricsFromBody): ?>
        <?php if ($background !== null): ?>
            <div class="post__body post__body--bg story-bg--<?= e($background) ?>"><?= format_post_body($post['body']) ?></div>
        <?php elseif ($noteBubble): ?>
            <div class="post__body post__body--note" data-collapsible><?= format_post_body($post['body']) ?></div>
        <?php else: ?>
            <div class="post__body" data-collapsible><?= format_post_body($post['body']) ?></div>
        <?php endif; ?>
        <?php if ($canInteract): ?>
            <div class="post__translate js-only" data-translate-box>
                <button type="button" class="post__translate-btn" data-translate="<?= $postId ?>" aria-expanded="false">
                    <?= icon('languages') ?> <span data-translate-label><?= e(t('Traducir')) ?></span>
                </button>
                <div class="post__translation" data-translation hidden aria-live="polite"></div>
            </div>
        <?php endif; ?>
    <?php endif; ?>

    <?php if (!empty($post['live']) && is_array($post['live'])): ?>
        <?php
        $live = $post['live'];
        $liveId = (int) ($live['id'] ?? 0);
        $liveTitle = trim((string) ($live['title'] ?? ''));
        $liveUrl = $liveId > 0 ? url('livekit-live.php', ['id' => $liveId]) : $postUrl;
        ?>
        <a class="post__live" href="<?= e($liveUrl) ?>">
            <span class="post__live-avatar"><?= avatar($author, 'sm') ?></span>
            <span class="post__live-copy">
                <strong><?= e(t('EN VIVO')) ?></strong>
                <span><?= e($liveTitle !== '' ? $liveTitle : t('Entra a la transmisión')) ?></span>
            </span>
            <span class="post__live-go" aria-hidden="true"><?= icon('play') ?></span>
        </a>
    <?php endif; ?>

    <?php
    try {
        $xmasTree = \Trevix\Models\Xmas::treesByPostIds([(int) $postId])[(int) $postId] ?? null;
    } catch (\Throwable) {
        $xmasTree = null;
    }
    ?>
    <?php if ($xmasTree !== null): ?>
        <?php if (empty($GLOBALS['__xmas_css'])): $GLOBALS['__xmas_css'] = true; ?><link rel="stylesheet" href="<?= e(asset('xmas/xmas.css')) ?>"><?php endif; ?>
        <a class="post__xmas" href="<?= e(url('xmas.php', ['tree' => (int) $xmasTree['id']])) ?>">
            <span class="post__xmas-icon" aria-hidden="true"><?= icon('tree-pine') ?></span>
            <span class="post__xmas-copy">
                <strong><?= e(t('REGALOS DE NAVIDAD')) ?></strong>
                <span><?= e(t('{n} regalos bajo el árbol', ['n' => (int) $xmasTree['gifts_count']])) ?></span>
            </span>
            <span class="post__xmas-cta"><?= icon('gift') ?> <?= e(t('Dejar un regalo')) ?></span>
        </a>
    <?php endif; ?>

    <?php if ($gif !== null): ?>
        <div class="post__gif<?= ($gif['kind'] ?? '') === 'sticker' ? ' post__gif--sticker' : '' ?>"><?php View::partial('gif', ['gif' => $gif]); ?></div>
    <?php endif; ?>

    <?php if ($event !== null): ?>
        <?php View::partial('event-card', ['event' => $event]); ?>
    <?php endif; ?>

    <?php if ($song !== null): ?>
        <?php
        $synced = $mediaCount === 1 && !empty($media[0]['song_sync']);
        $hasVideo = array_filter($media, static fn (array $m): bool => $m['type'] === 'video') !== [];
        View::partial('post-song', [
            'song'       => $song,
            'video'      => $hasVideo,
            'clipLength' => $synced && !empty($media[0]['duration']) ? (int) $media[0]['duration'] : null,
            'layout'     => $mediaCount > 0 ? 'chip' : 'deck',
            'lyrics'     => $postLyrics,
        ]);
        ?>
    <?php endif; ?>

    <?php if ($mediaCount > 0): ?>
        <div class="post__media <?= $mediaCount > 1 ? 'post__media--reel' : 'post__media--n1' ?>" data-lightbox-group>
            <?php foreach ($media as $i => $item): ?>
                <figure class="post__media-item">
                    <?php $filterClass = !empty($item['filter']) ? ' class="story-filter--' . e($item['filter']) . '"' : ''; ?>
                    <?php if ($item['type'] === 'video'): ?>
                        <?php if ($canInteract): ?>
                            <video src="<?= e(url($item['src'])) ?>"<?= !empty($item['poster']) ? ' poster="' . e(url($item['poster'])) . '"' : '' ?> controls preload="metadata" playsinline<?= $filterClass ?><?= !empty($item['song_sync']) && $song !== null ? ' data-song-sync' : '' ?>></video>
                        <?php else: ?>
                            <div class="media-login">
                                <video src="<?= e(url($item['src'])) ?>"<?= !empty($item['poster']) ? ' poster="' . e(url($item['poster'])) . '"' : '' ?> preload="metadata" playsinline muted<?= $filterClass ?> data-login-media></video>
                                <a class="media-login__gate" href="<?= e(url('login.php')) ?>">
                                    <span class="media-login__play" aria-hidden="true"><?= icon('play') ?></span>
                                    <span><?= e($playHint) ?></span>
                                </a>
                            </div>
                        <?php endif; ?>
                    <?php else: ?>
                        <button type="button" class="post__media-open" data-lightbox-index="<?= $i ?>" aria-label="<?= e(t('Ver imagen {i} de {n}', ['i' => $i + 1, 'n' => $mediaCount])) ?>">
                            <img src="<?= e(url($item['src'])) ?>" alt="<?= e($item['alt'] ?? '') ?>" loading="lazy" decoding="async"<?= $filterClass ?>>
                        </button>
                    <?php endif; ?>
                </figure>
            <?php endforeach; ?>
        </div>
    <?php endif; ?>

    <?php if (!empty($post['poll'])): ?>
        <?php View::partial('post-poll', ['postId' => $postId, 'poll' => $post['poll']]); ?>
    <?php endif; ?>

    <?php if (!empty($post['shared'])): ?>
        <?php View::partial('post-embed', ['post' => $post['shared']]); ?>
    <?php elseif (!empty($post['shared_missing'])): ?>
        <div class="post-embed post-embed--missing"><?= icon('eye-off') ?> <?= e(t('La publicación original ya no está disponible.')) ?></div>
    <?php endif; ?>

    <footer class="post__actions">
        <?php $liked = !empty($post['viewer_liked']); ?>
        <form class="post__action-form" method="post" action="<?= e(url('api/likes.php')) ?>" data-toggle-form="like">
            <?= csrf_field() ?>
            <input type="hidden" name="post_id" value="<?= $postId ?>">
            <button type="submit" class="<?= cx('action', 'action--like', ['is-active' => $liked]) ?>" aria-pressed="<?= $liked ? 'true' : 'false' ?>"
                aria-label="<?= e(t('Me gusta')) ?>" <?= $canInteract ? '' : 'disabled ' . $loginHint ?>>
                <?= icon('heart') ?>
                <span data-count><?= e(compact_number((int) $post['likes_count'])) ?></span>
            </button>
        </form>

        <a class="action action--comment" href="<?= e($postUrl) ?>#comentarios" aria-label="<?= e(t('Comentarios ({n})', ['n' => (int) $post['comments_count']])) ?>">
            <?= icon('message-circle') ?>
            <span><?= e(compact_number((int) $post['comments_count'])) ?></span>
        </a>

        <?php if ($canShare): ?>
            <button type="button" class="action action--share" aria-label="<?= e(t('Compartir ({n})', ['n' => (int) $post['shares_count']])) ?>"
                data-share-post="<?= (int) $shareTarget['id'] ?>"
                data-share-author="<?= e($shareTarget['user']['display_name'] . ' · @' . $shareTarget['user']['username']) ?>"
                data-share-text="<?= e(mb_strimwidth((string) ($shareTarget['body'] ?? ''), 0, 180, '…')) ?>">
                <?= icon('repeat-2') ?>
                <span><?= e(compact_number((int) $post['shares_count'])) ?></span>
            </button>
        <?php else: ?>
            <button type="button" class="action action--share" disabled <?= $canInteract ? 'data-tooltip="' . e($shareHint) . '"' : $loginHint ?>
                aria-label="<?= e(t('Compartir ({n})', ['n' => (int) $post['shares_count']])) ?>">
                <?= icon('repeat-2') ?>
                <span><?= e(compact_number((int) $post['shares_count'])) ?></span>
            </button>
        <?php endif; ?>

        <?php if ($isOwn && isset($post['views_count'])): ?>
            <span class="action action--views" role="img" aria-label="<?= e(t('{n} visualizaciones (solo tú lo ves)', ['n' => (int) $post['views_count']])) ?>"
                data-tooltip="<?= e(t('Visualizaciones · solo tú lo ves')) ?>">
                <?= icon('eye') ?>
                <span><?= e(compact_number((int) $post['views_count'])) ?></span>
            </span>
        <?php endif; ?>

        <?php if ($canInteract && !$isOwn): ?>
            <a class="action action--gift" href="<?= e(url('gifts.php', ['context' => 'post', 'ref' => $postId])) ?>"
                aria-label="<?= e(t('Enviar un regalo a @{username}', ['username' => $author['username']])) ?>"><?= icon('gift') ?></a>
        <?php endif; ?>

        <?php $saved = !empty($post['viewer_saved']); ?>
        <form class="post__action-form" method="post" action="<?= e(url('api/saves.php')) ?>" data-toggle-form="save">
            <?= csrf_field() ?>
            <input type="hidden" name="post_id" value="<?= $postId ?>">
            <button type="submit" class="<?= cx('action', 'action--save', ['is-active' => $saved]) ?>" aria-pressed="<?= $saved ? 'true' : 'false' ?>"
                aria-label="<?= e(t('Guardar publicación')) ?>" <?= $canInteract ? '' : 'disabled ' . $loginHint ?>>
                <?= icon('bookmark') ?>
            </button>
        </form>
    </footer>

    <?php if (!empty($post['replies'])): ?>
        <div class="post__replies">
            <?php foreach ($post['replies'] as $reply): ?>
                <div class="reply">
                    <a href="<?= e(profile_url($reply['user'])) ?>" tabindex="-1" aria-hidden="true"><?= avatar($reply['user'], 'sm') ?></a>
                    <div class="reply__content">
                        <div class="reply__byline">
                            <a class="reply__author" href="<?= e(profile_url($reply['user'])) ?>"><?= e($reply['user']['display_name']) ?></a>
                            <?= time_tag($reply['created_at']) ?>
                        </div>
                        <p class="reply__body"><?= format_post_body($reply['body']) ?></p>
                    </div>
                </div>
            <?php endforeach; ?>
            <a class="post__all-replies" href="<?= e($postUrl) ?>#comentarios">
                <?= e(tn((int) $post['comments_count'], 'Ver {n} comentario', 'Ver los {n} comentarios', ['n' => compact_number((int) $post['comments_count'])])) ?>
            </a>
        </div>
    <?php endif; ?>
</article>
