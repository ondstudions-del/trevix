<?php

use Trevix\Core\Auth;
use Trevix\Core\Config;

/**
 * Música de una publicación. En las fotos se ve una línea corta; si solo hay música, la portada y el disco.
 * La canción suena sola mientras la publicación está a la vista (music.js). En los videos no se muestra.
 *
 * @var array  $song
 * @var bool   $video
 * @var ?int   $clipLength
 * @var string $layout chip|deck
 * @var string $lyrics
 */
$video = $video ?? false;
$layout = $layout ?? 'chip';
$lyrics = trim((string) ($lyrics ?? ''));
if (empty($song['available'])) {
    return;
}
$canPlay = Auth::check();
$start = (int) ($song['start'] ?? 0);
$clip = !empty($clipLength) ? min(60, (int) $clipLength) : (int) Config::get('app.limits.song_clip_seconds', 30);
$end = min((int) $song['duration'], $start + $clip);
$artist = $song['artist']['display_name'] . (!empty($song['featuring']) ? ' · feat. ' . $song['featuring'] : '');
$autoplay = $canPlay && !$video;
$cover = !empty($song['cover']) ? url($song['cover']) : '';
$lines = $lyrics === '' ? [] : array_slice(array_values(array_filter(array_map('trim', preg_split('/\r\n|\r|\n/', $lyrics) ?: []))), 0, 6);
?>
<div class="post__song post-song post-song--<?= e($layout) ?>" data-post-song<?= $video ? ' hidden' : ($autoplay ? ' data-autoplay' : '') ?>>
    <?php if (!$video && $layout === 'deck'): ?>
        <div class="post-song__deck">
            <a class="post-song__art" href="<?= e(url('music.php', ['id' => $song['id']])) ?>">
                <span class="post-song__vinyl" aria-hidden="true"<?= $cover !== '' ? ' style="background-image:url(' . e($cover) . ')"' : '' ?>></span>
                <?php if ($cover !== ''): ?>
                    <img class="post-song__cover" src="<?= e($cover) ?>" alt="">
                <?php else: ?>
                    <span class="post-song__cover post-song__cover--empty"><?= icon('music') ?></span>
                <?php endif; ?>
            </a>
            <a class="post-song__meta" href="<?= e(url('music.php', ['id' => $song['id']])) ?>">
                <strong><?= e($song['title']) ?></strong>
                <span><?= e($artist) ?></span>
            </a>
            <?php if ($canPlay): ?>
                <button type="button" class="post-song__mute js-only" data-song-mute aria-pressed="false"
                    aria-label="<?= e(t('Silenciar la música de las publicaciones')) ?>">
                    <span class="post-song__on"><?= icon('volume-2') ?></span>
                    <span class="post-song__off"><?= icon('volume-x') ?></span>
                </button>
            <?php endif; ?>
        </div>
        <?php if ($lines !== []): ?>
            <div class="post-song__lyrics">
                <?php foreach ($lines as $i => $line): ?>
                    <p<?= $i === 0 ? ' class="is-now"' : '' ?>><?= e($line) ?></p>
                <?php endforeach; ?>
            </div>
        <?php endif; ?>
        <a class="post-song__foot" href="<?= e(url('music.php', ['id' => $song['id']])) ?>"><?= icon('music') ?> <?= e(t('Música')) ?> · <?= e(t('Escuchar')) ?></a>
    <?php elseif (!$video): ?>
        <?php if ($canPlay): ?>
            <button type="button" class="post-song__mute js-only" data-song-mute aria-pressed="false"
                aria-label="<?= e(t('Silenciar la música de las publicaciones')) ?>">
                <span class="post-song__on"><?= icon('volume-2') ?></span>
                <span class="post-song__off"><?= icon('volume-x') ?></span>
            </button>
        <?php else: ?>
            <a class="post-song__mute" href="<?= e(url('login.php')) ?>" aria-label="<?= e(t('Inicia sesión para reproducir')) ?>"><?= icon('play') ?></a>
        <?php endif; ?>
        <a class="post-song__name" href="<?= e(url('music.php', ['id' => $song['id']])) ?>">
            <span class="post-song__text"><strong><?= e($song['title']) ?></strong> · <?= e($artist) ?></span>
            <?php if (!empty($song['is_explicit'])): ?><abbr class="song-chip__explicit" title="<?= e(t('Contenido explícito')) ?>">E</abbr><?php endif; ?>
        </a>
    <?php endif; ?>
    <?php if ($canPlay): ?>
        <audio preload="none" src="<?= e(url($song['src'])) ?>" data-start="<?= $start ?>" data-end="<?= $end ?>"></audio>
    <?php endif; ?>
</div>
