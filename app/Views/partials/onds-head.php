<?php

use Trevix\Services\OndsSiteService;

/**
 * @var string      $title
 * @var string      $description
 * @var string      $canonical
 * @var array       $cfg
 * @var array       $stats
 * @var array|null  $brand
 */
$canonical = $canonical ?? ($cfg['canonical'] . '/');
$jsonOrg = [
    '@context'    => 'https://schema.org',
    '@type'       => 'Organization',
    'name'        => 'OOODAAA',
    'url'         => $cfg['canonical'] . '/',
    'logo'        => onds_asset('img/favicon.svg'),
    'description' => $description,
    'founder'     => ['@type' => 'Person', 'name' => 'Carlos Eduardo Solorzano Torres'],
    'sameAs'      => [OndsSiteService::trevixProfileUrl()],
];
$jsonWeb = [
    '@context'        => 'https://schema.org',
    '@type'           => 'WebSite',
    'name'            => 'OOODAAA · TREVIX',
    'url'             => $cfg['canonical'] . '/',
    'description'     => $description,
    'publisher'       => ['@type' => 'Organization', 'name' => 'OOODAAA'],
    'potentialAction' => [
        '@type'       => 'SearchAction',
        'target'      => $cfg['trevix_app'] . '/search.php?q={search_term_string}',
        'query-input' => 'required name=search_term_string',
    ],
];
?>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title><?= e($title) ?></title>
<meta name="description" content="<?= e($description) ?>">
<meta name="robots" content="index, follow, max-image-preview:large">
<meta name="author" content="OOODAAA">
<link rel="canonical" href="<?= e($canonical) ?>">
<meta name="theme-color" content="#070b14">
<meta name="color-scheme" content="dark light">
<meta property="og:site_name" content="OOODAAA">
<meta property="og:type" content="website">
<meta property="og:title" content="<?= e($title) ?>">
<meta property="og:description" content="<?= e($description) ?>">
<meta property="og:url" content="<?= e($canonical) ?>">
<meta property="og:image" content="<?= e(onds_asset('img/ond-og.svg')) ?>">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="<?= e($title) ?>">
<meta name="twitter:description" content="<?= e($description) ?>">
<meta name="twitter:image" content="<?= e(onds_asset('img/ond-og.svg')) ?>">
<link rel="icon" href="<?= e(onds_asset('img/onds-icon.png')) ?>" type="image/png" sizes="512x512">
<link rel="preconnect" href="<?= e(onds_assets_origin()) ?>" crossorigin>
<link rel="preload" href="<?= e(onds_asset('fonts/inter-latin-wght.woff2')) ?>" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="<?= e(onds_asset('css/tokens.css')) ?>">
<link rel="stylesheet" href="<?= e(onds_asset('css/base.css')) ?>">
<link rel="stylesheet" href="<?= e(onds_asset('css/components.css')) ?>">
<link rel="stylesheet" href="<?= e(onds_asset('css/onds.css')) ?>">
<script type="application/ld+json"><?= json_encode($jsonOrg, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) ?></script>
<script type="application/ld+json"><?= json_encode($jsonWeb, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES) ?></script>