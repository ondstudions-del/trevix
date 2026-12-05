<?php
/**
 * @var string      $title
 * @var string|null $description
 * @var string|null $ogImage   URL absoluta de la imagen al compartir el enlace
 * @var string|null $canonical URL canónica / og:url
 * @var string|null $robots    meta robots (p. ej. index,follow)
 * @var string|null $ogType    og:type (article, profile, website, …)
 * @var array|null  $jsonLd    datos estructurados Schema.org
 * @var string[]    $styles
 */
$styles = $styles ?? [];
$description = $description ?? t('TREVIX — Conecta. Comparte. Descubre. La red social que une fotos, historias, hilos y comunidades.');
$ogImage = $ogImage ?? null;
$canonical = $canonical ?? null;
if (!is_string($canonical) || $canonical === '') {
    $req = (string) ($_SERVER['REQUEST_URI'] ?? '/');
    $canonical = absolute_url(ltrim(explode('?', $req, 2)[0], '/'));
    $qs = parse_url($req, PHP_URL_QUERY);
    if (is_string($qs) && $qs !== '') {
        parse_str($qs, $q);
        // Solo params útiles en canónica (evitar page/tab ruidosos cuando no aportan).
        $keep = array_intersect_key($q, array_flip(['id', 'u', 'c', 'ref']));
        if ($keep !== []) {
            $canonical .= (str_contains($canonical, '?') ? '&' : '?') . http_build_query($keep);
        }
    }
}
$robots = $robots ?? 'index,follow,max-image-preview:large';
$ogType = $ogType ?? ($ogImage ? 'article' : 'website');
$jsonLd = $jsonLd ?? null;
?>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title><?= e($title ?? 'TREVIX') ?></title>
<meta name="description" content="<?= e($description) ?>">
<meta name="robots" content="<?= e($robots) ?>">
<link rel="canonical" href="<?= e($canonical) ?>">
<meta name="theme-color" content="#09090B">
<meta name="color-scheme" content="dark">
<meta property="og:site_name" content="TREVIX">
<meta property="og:locale" content="<?= e(str_replace('_', '-', locale()) === 'en' ? 'en_US' : 'es_ES') ?>">
<meta property="og:type" content="<?= e($ogType) ?>">
<meta property="og:url" content="<?= e($canonical) ?>">
<meta property="og:title" content="<?= e($title ?? 'TREVIX') ?>">
<meta property="og:description" content="<?= e($description) ?>">
<?php if (is_string($ogImage) && $ogImage !== ''): ?>
<meta property="og:image" content="<?= e($ogImage) ?>">
<meta property="og:image:alt" content="<?= e($title ?? 'TREVIX') ?>">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:image" content="<?= e($ogImage) ?>">
<?php else: ?>
<meta name="twitter:card" content="summary">
<?php endif; ?>
<meta name="twitter:title" content="<?= e($title ?? 'TREVIX') ?>">
<meta name="twitter:description" content="<?= e($description) ?>">
<?php if (is_array($jsonLd) && $jsonLd !== []): ?>
<script type="application/ld+json"><?= json_encode($jsonLd, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_HEX_TAG | JSON_HEX_AMP) ?></script>
<?php endif; ?>
<link rel="icon" href="<?= e(asset('img/favicon.svg')) ?>" type="image/svg+xml">
<link rel="preload" href="<?= e(url('assets/fonts/inter-latin-wght.woff2')) ?>" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="<?= e(asset('css/tokens.css')) ?>">
<link rel="stylesheet" href="<?= e(asset('css/base.css')) ?>">
<link rel="stylesheet" href="<?= e(asset('css/components.css')) ?>">
<?php foreach ($styles as $style): ?>
<link rel="stylesheet" href="<?= e(asset('css/' . $style . '.css')) ?>">
<?php endforeach; ?>
<script src="<?= e(asset('js/prefs.js')) ?>"></script>
<script src="<?= e(asset('js/core.js')) ?>" defer></script>
<script type="application/json" id="trevix-config"><?= client_config() ?></script>
