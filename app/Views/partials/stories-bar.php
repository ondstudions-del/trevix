<?php
/**
 * @var array      $stories  [{user, seen}] propias primero (si hay) y luego las de las cuentas que sigues
 * @var array|null $viewer
 * @var array      $livesByHost  [hostId => live+user] lives activos
 */
$livesByHost = $livesByHost ?? [];
$ownStory = null;
$ownLive = null;
$viewerId = (int) ($viewer['id'] ?? 0);
if ($viewer) {
    foreach ($stories as $story) {
        if ($story['user']['username'] === $viewer['username']) {
            $ownStory = $story;
        }
    }
    $ownLive = $livesByHost[$viewerId] ?? null;
}
$storyUserIds = [];
foreach ($stories as $story) {
    $storyUserIds[(int) $story['user']['id']] = true;
}
$liveOnly = [];
foreach ($livesByHost as $hostId => $live) {
    if ((int) $hostId === $viewerId || isset($storyUserIds[(int) $hostId])) {
        continue;
    }
    $liveOnly[] = $live;
}
?>
<section class="stories" aria-label="<?= e(t('Historias')) ?>" data-stories>
    <button type="button" class="stories__nav stories__nav--prev" data-stories-prev aria-label="<?= e(t('Ver historias anteriores')) ?>" hidden>
        <?= icon('chevron-left') ?>
    </button>
    <ul class="stories__track" data-stories-track>
        <?php if ($viewer && $ownLive !== null): ?>
            <li class="stories__own">
                <a class="story story--live" href="<?= e(url('livekit-live.php', ['id' => (int) $ownLive['id']])) ?>"
                    aria-label="<?= e(t('Ver tu live')) ?>">
                    <span class="story__ring story__ring--live">
                        <?= avatar($viewer, 'lg') ?>
                        <span class="story__live-badge"><?= e(t('VIVO')) ?></span>
                    </span>
                    <span class="story__name"><?= e(t('Tu live')) ?></span>
                </a>
            </li>
        <?php elseif ($viewer && $ownStory !== null): ?>
            <li class="stories__own">
                <a class="story" href="<?= e(url('stories.php', ['u' => $viewer['username']])) ?>" aria-label="<?= e(t('Ver tu historia')) ?>">
                    <span class="story__ring"><?= avatar($viewer, 'lg') ?></span>
                    <span class="story__name"><?= e(t('Tu historia')) ?></span>
                </a>
                <a class="story__add story__add--link" href="<?= e(url('stories.php', ['new' => 1])) ?>" aria-label="<?= e(t('Crear otra historia')) ?>" data-tooltip="<?= e(t('Nueva historia')) ?>"><?= icon('plus') ?></a>
            </li>
        <?php elseif ($viewer): ?>
            <li>
                <a class="story story--own" href="<?= e(url('stories.php', ['new' => 1])) ?>" aria-label="<?= e(t('Crear una historia')) ?>">
                    <span class="story__ring story__ring--own">
                        <?= avatar($viewer, 'lg') ?>
                        <span class="story__add"><?= icon('plus') ?></span>
                    </span>
                    <span class="story__name"><?= e(t('Tu historia')) ?></span>
                </a>
            </li>
        <?php endif; ?>
        <?php foreach ($stories as $story): ?>
            <?php $user = $story['user']; ?>
            <?php if ($ownStory !== null && $story === $ownStory) { continue; } ?>
            <?php
            $uid = (int) $user['id'];
            $live = $livesByHost[$uid] ?? null;
            $href = $live !== null
                ? url('livekit-live.php', ['id' => (int) $live['id']])
                : url('stories.php', ['u' => $user['username']]);
            $label = $live !== null
                ? t('Ver live de {name}', ['name' => $user['display_name']])
                : ($story['seen']
                    ? t('Ver historia de {name} (vista)', ['name' => $user['display_name']])
                    : t('Ver historia de {name}', ['name' => $user['display_name']]));
            ?>
            <li>
                <a class="<?= cx('story', ['story--seen' => $live === null && $story['seen'], 'story--live' => $live !== null]) ?>"
                    href="<?= e($href) ?>" aria-label="<?= e($label) ?>">
                    <span class="<?= cx('story__ring', ['story__ring--live' => $live !== null]) ?>">
                        <?= avatar($user, 'lg') ?>
                        <?php if ($live !== null): ?>
                            <span class="story__live-badge"><?= e(t('VIVO')) ?></span>
                        <?php endif; ?>
                    </span>
                    <span class="story__name"><?= e(explode(' ', $user['display_name'])[0]) ?></span>
                </a>
            </li>
        <?php endforeach; ?>
        <?php foreach ($liveOnly as $live): ?>
            <?php $user = $live['user']; ?>
            <li>
                <a class="story story--live" href="<?= e(url('livekit-live.php', ['id' => (int) $live['id']])) ?>"
                    aria-label="<?= e(t('Ver live de {name}', ['name' => $user['display_name']])) ?>">
                    <span class="story__ring story__ring--live">
                        <?= avatar($user, 'lg') ?>
                        <span class="story__live-badge"><?= e(t('VIVO')) ?></span>
                    </span>
                    <span class="story__name"><?= e(explode(' ', $user['display_name'])[0]) ?></span>
                </a>
            </li>
        <?php endforeach; ?>
    </ul>
    <button type="button" class="stories__nav stories__nav--next" data-stories-next aria-label="<?= e(t('Ver más historias')) ?>" hidden>
        <?= icon('chevron-right') ?>
    </button>
</section>
