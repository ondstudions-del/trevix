<?php

use Trevix\Services\OndsSiteService;

/**
 * @var array $post
 * @var array $cfg
 */
$postUrl = OndsSiteService::trevixPostUrl((int) $post['id']);
$body = trim(strip_tags((string) ($post['body'] ?? '')));
if (mb_strlen($body) > 220) {
    $body = mb_substr($body, 0, 217) . '…';
}
$media = $post['media'][0] ?? null;
$thumb = null;
$mediaLabel = null;
if ($media !== null) {
    $type = (string) ($media['type'] ?? '');
    $mediaLabel = match ($type) {
        'video' => 'Video',
        'image', 'photo' => 'Foto',
        default => null,
    };
    $thumb = $type === 'video' && !empty($media['poster'])
        ? onds_upload_url($media['poster'])
        : onds_upload_url($media['src'] ?? null);
}
$user = $post['user'] ?? [];
$username = (string) ($user['username'] ?? 'onds');
$displayName = trim((string) ($user['display_name'] ?? ''));
if ($displayName === '') {
    $displayName = $username;
}
$avatar = !empty($user['avatar_path']) ? onds_upload_url((string) $user['avatar_path']) : null;
$created = strtotime((string) $post['created_at']);
$iso = $created ? date('c', $created) : '';
$likes = max(0, (int) ($post['likes_count'] ?? 0));
$comments = max(0, (int) ($post['comments_count'] ?? 0));
$initial = mb_strtoupper(mb_substr($displayName, 0, 1));
?>
<article class="onds-post" itemscope itemtype="https://schema.org/BlogPosting">
    <meta itemprop="datePublished" content="<?= e($iso) ?>">
    <meta itemprop="author" content="<?= e('@' . $username) ?>">
    <a class="onds-post__link" href="<?= e($postUrl) ?>" itemprop="url" rel="noopener">
        <header class="onds-post__head">
            <?php if ($avatar): ?>
                <img class="onds-post__avatar" src="<?= e($avatar) ?>" alt="" width="44" height="44" loading="lazy" decoding="async">
            <?php else: ?>
                <span class="onds-post__avatar onds-post__avatar--ph" aria-hidden="true"><?= e($initial) ?></span>
            <?php endif; ?>
            <div class="onds-post__meta">
                <span class="onds-post__name" itemprop="author"><?= e($displayName) ?></span>
                <span class="onds-post__handle">@<?= e($username) ?></span>
            </div>
            <time class="onds-post__date" datetime="<?= e($iso) ?>"><?= e(full_date((string) $post['created_at'], false)) ?></time>
        </header>
        <?php if ($thumb): ?>
            <div class="onds-post__media">
                <img src="<?= e($thumb) ?>" alt="" loading="lazy" decoding="async" width="640" height="360">
                <?php if ($mediaLabel): ?>
                    <span class="onds-post__badge"><?= e($mediaLabel) ?></span>
                <?php endif; ?>
            </div>
        <?php else: ?>
            <div class="onds-post__media onds-post__media--text" aria-hidden="true">
                <span class="onds-post__quote">“</span>
            </div>
        <?php endif; ?>
        <div class="onds-post__body">
            <p class="onds-post__excerpt" itemprop="headline"><?= e($body !== '' ? $body : 'Publicación sin texto — ver en TREVIX') ?></p>
            <footer class="onds-post__foot">
                <p class="onds-post__stats">
                    <?php if ($likes > 0 || $comments > 0): ?>
                        <?php if ($likes > 0): ?>
                            <span><?= e(number_format($likes, 0, ',', '.')) ?> me gusta</span>
                        <?php endif; ?>
                        <?php if ($likes > 0 && $comments > 0): ?><span class="onds-post__dot" aria-hidden="true">·</span><?php endif; ?>
                        <?php if ($comments > 0): ?>
                            <span><?= e(number_format($comments, 0, ',', '.')) ?> comentarios</span>
                        <?php endif; ?>
                    <?php else: ?>
                        <span class="onds-post__stats-muted">Ver interacciones en TREVIX</span>
                    <?php endif; ?>
                </p>
                <span class="onds-post__cta">Ver en TREVIX</span>
            </footer>
        </div>
    </a>
</article>