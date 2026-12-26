<?php

use Trevix\Core\View;
use Trevix\Services\OndsSiteService;

/**
 * @var array      $stats
 * @var array|null $brand
 * @var array      $news
 * @var array      $byperon
 * @var array      $cfg
 * @var int        $page
 * @var string     $early_access_url
 * @var array      $legal
 */
$features = [
    ['sparkles', 'Feed inteligente', 'Para ti, Siguiendo, Amigos y Tendencias con el orden que tú eliges.'],
    ['messages-square', 'Hilos y comunidades', 'Debates, grupos públicos o privados y chats cifrados.'],
    ['radio', 'Lives y TREVIX Stream', 'Directos, OBS y chat de voz con tu audiencia.'],
    ['music', 'Música y reels', 'Historias, reels, biblioteca de canciones y perfil con estilo.'],
    ['wallet', 'Monedero y colaborador', 'Regalos, suscripciones y planes para creadores.'],
    ['shield-check', 'Verificado y moderación', 'Insignia de confianza, advertencias claras y equipo activo.'],
];
$totalVisits = number_format((int) $stats['total_pageviews'], 0, ',', '.');
$uniqueVisits = number_format((int) $stats['unique_visitors'], 0, ',', '.');
$profileUrl = OndsSiteService::trevixProfileUrl();
$trevixHome = $cfg['trevix_app'];
?>
<header class="onds-nav" data-onds-nav>
    <div class="container onds-nav__inner">
        <a class="onds-nav__brand" href="<?= e($cfg['canonical'] . '/') ?>" aria-label="OOODAAA inicio">
            <img class="onds-logo onds-logo--wordmark" src="<?= e(onds_asset('img/ooodaaa-white.png')) ?>" alt="OOODAAA" width="128" height="44" decoding="async">
        </a>
        <nav class="onds-nav__links" aria-label="Secciones">
            <a href="#trevix">TREVIX</a>
            <a href="#byperon"><?= e($cfg['byperon_label']) ?></a>
            <a href="#novedades">Novedades</a>
            <a href="#ecosistema">Ecosistema</a>
            <a href="<?= e($early_access_url) ?>">Acceso anticipado</a>
        </nav>
        <a class="btn btn--primary onds-nav__cta" href="<?= e($trevixHome) ?>">Abrir TREVIX</a>
    </div>
</header>

<main id="main">
    <section class="onds-hero">
        <div class="onds-hero__glow" aria-hidden="true"></div>
        <div class="onds-hero__waves" aria-hidden="true"></div>
        <div class="container onds-hero__grid">
            <div class="onds-hero__copy">
                <p class="onds-eyebrow">Empresa creadora de TREVIX</p>
                <h1>OOODAAA · tecnología con alma, hecha para conectar personas</h1>
                <p class="onds-lead">
                    Somos el equipo detrás de <strong>TREVIX</strong>, la red social donde convergen publicaciones, historias,
                    comunidades, mensajes y lives. Aquí publicamos novedades oficiales desde
                    <?php if ($brand): ?>
                        <a href="<?= e($profileUrl) ?>">@<?= e($brand['username']) ?></a>
                    <?php else: ?>
                        @onds
                    <?php endif; ?>
                    y contamos el camino de productos como <strong><?= e($cfg['byperon_label']) ?> 4.0</strong> y versiones posteriores.
                </p>
                <div class="onds-hero__actions">
                    <a class="btn btn--primary" href="<?= e($early_access_url) ?>">Solicitar acceso anticipado</a>
                    <a class="btn btn--glass" href="<?= e($trevixHome . '/register.php') ?>">Crear cuenta en TREVIX</a>
                </div>
            </div>
            <aside class="onds-stats panel" aria-label="Visitas al sitio">
                <p class="onds-stats__label">Personas que han visitado ond-s.com</p>
                <p class="onds-stats__number" id="onds-visit-total"><?= e($uniqueVisits) ?></p>
                <p class="onds-stats__sub">visitantes únicos · <?= e($totalVisits) ?> visitas totales</p>
            </aside>
        </div>
    </section>

    <section class="onds-section" id="trevix">
        <div class="container">
            <header class="onds-section__head">
                <span class="onds-section__kicker">Producto estrella</span>
                <h2>TREVIX en una mirada</h2>
                <p>Diseño oscuro cálido, degradados de marca y una experiencia pensada para móvil primero (iOS y Android).</p>
            </header>
            <ul class="onds-features">
                <?php foreach ($features as [$icon, $title, $text]): ?>
                    <li class="onds-features__item">
                        <span class="onds-features__icon"><?= icon($icon) ?></span>
                        <h3><?= e($title) ?></h3>
                        <p><?= e($text) ?></p>
                    </li>
                <?php endforeach; ?>
            </ul>
        </div>
    </section>

    <section class="onds-section onds-section--byperon" id="byperon">
        <div class="container">
            <header class="onds-section__head onds-section__head--byperon">
                <span class="onds-section__kicker">Roadmap</span>
                <h2><?= e($cfg['byperon_label']) ?> · visión de producto</h2>
                <p>Línea oficial OOODAAA: evolución de plataformas, betas y comunicados publicados por el equipo en TREVIX.</p>
            </header>
            <div class="onds-byperon-banner">
                <p class="onds-byperon-banner__label">Versión actual</p>
                <p class="onds-byperon-banner__version" aria-hidden="true">4.0</p>
                <div class="onds-byperon-banner__copy">
                    <h3><?= e($cfg['byperon_label']) ?> 4.0 y versiones posteriores</h3>
                    <p>Experiencias conectadas, IA útil y productos que priorizan a las personas — el puente entre OOODAAA y TREVIX.</p>
                </div>
                <a class="btn btn--glass onds-byperon-banner__cta" href="<?= e($profileUrl) ?>">Seguir @<?= e($cfg['username']) ?> en TREVIX</a>
            </div>
            <?php if (!empty($cfg['byperon_intro'])): ?>
                <ul class="onds-byperon-pillars">
                    <?php foreach ($cfg['byperon_intro'] as $i => $line): ?>
                        <li class="onds-byperon-pillars__item">
                            <span class="onds-byperon-pillars__step"><?= (int) $i + 1 ?></span>
                            <p><?= e($line) ?></p>
                        </li>
                    <?php endforeach; ?>
                </ul>
            <?php endif; ?>
            <?php if ($byperon['posts'] === []): ?>
                <div class="onds-byperon-empty">
                    <p>Pronto verás aquí comunicados filtrados con la etiqueta <strong><?= e($cfg['byperon_label']) ?></strong>.</p>
                    <a class="btn btn--primary" href="<?= e($profileUrl) ?>">Ver perfil oficial en TREVIX</a>
                </div>
            <?php else: ?>
                <div class="onds-grid onds-grid--feed">
                    <?php foreach ($byperon['posts'] as $post): ?>
                        <?php View::partial('onds-post-card', ['post' => $post, 'cfg' => $cfg]); ?>
                    <?php endforeach; ?>
                </div>
            <?php endif; ?>
        </div>
    </section>

    <section class="onds-section" id="ecosistema">
        <div class="container">
            <header class="onds-section__head">
                <span class="onds-section__kicker">Plataformas</span>
                <h2>Ecosistema OOODAAA</h2>
                <p>Productos y servicios públicos de la empresa. La distribución IPA es infraestructura interna y no se lista aquí.</p>
            </header>
            <ul class="onds-eco onds-eco--3">
                <li><a href="/store/"><strong>ONDROID Store</strong><span>Tienda oficial de aplicaciones Android</span></a></li>
                <li><a href="/splivmax/"><strong>SPLIVMAX</strong><span>Entretenimiento y streaming OOODAAA</span></a></li>
                <li><a href="<?= e($trevixHome) ?>"><strong>TREVIX</strong><span>Red social · treviix.app</span></a></li>
            </ul>
        </div>
    </section>

    <section class="onds-section" id="acceso">
        <div class="container onds-cta panel">
            <div>
                <h2>Acceso anticipado Android</h2>
                <p>Prueba TREVIX antes del lanzamiento en Google Play. Lista oficial de verificadores y builds Alpha.</p>
            </div>
            <a class="btn btn--primary" href="<?= e($early_access_url) ?>">Quiero acceso anticipado</a>
        </div>
    </section>

    <section class="onds-section" id="novedades">
        <div class="container">
            <header class="onds-section__head">
                <span class="onds-section__kicker">Comunicación</span>
                <h2>Novedades de @onds</h2>
                <p>Todas las publicaciones públicas de la cuenta oficial, sincronizadas desde TREVIX.</p>
            </header>
            <?php if ($news['posts'] === []): ?>
                <p class="onds-empty">Aún no hay publicaciones públicas de @<?= e($cfg['username']) ?>. Cuando publiques en TREVIX, aparecerán aquí automáticamente.</p>
            <?php else: ?>
                <div class="onds-grid onds-grid--feed">
                    <?php foreach ($news['posts'] as $post): ?>
                        <?php View::partial('onds-post-card', ['post' => $post, 'cfg' => $cfg]); ?>
                    <?php endforeach; ?>
                </div>
            <?php endif; ?>
            <?php if ($news['hasMore']): ?>
                <p class="onds-pager">
                    <a class="btn btn--ghost" href="?page=<?= (int) $page + 1 ?>#novedades">Cargar más novedades</a>
                </p>
            <?php endif; ?>
        </div>
    </section>
</main>

<footer class="onds-footer">
    <div class="container onds-footer__inner">
        <div>
            <div class="onds-footer__brand-row">
                <img class="onds-logo--wordmark" src="<?= e(onds_asset('img/ooodaaa-white.png')) ?>" alt="OOODAAA" width="93" height="32" decoding="async">
                <p class="onds-footer__brand">OOODAAA · <?= e($legal['country'] ?? 'Colombia') ?></p>
            </div>
            <p class="onds-footer__muted">Fundador: <?= e($legal['founder'] ?? '') ?> · <?= e($legal['email'] ?? '') ?></p>
        </div>
        <nav class="onds-footer__links" aria-label="Legal y TREVIX">
            <a href="<?= e($trevixHome . '/legal.php') ?>">Legal TREVIX</a>
            <a href="<?= e($trevixHome) ?>">Ir a TREVIX</a>
            <a href="onds-sitemap.xml">Sitemap</a>
        </nav>
    </div>
</footer>