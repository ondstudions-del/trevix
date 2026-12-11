/*
 * TREVIX · Landing page
 */
(function () {
    'use strict';

    const { $, $$, t } = window.Trevix;
    const nav = $('[data-lp-nav]');
    const toggle = $('[data-lp-toggle]');
    const reduceMotion = () => document.documentElement.classList.contains('reduce-motion')
        || window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    /* Navbar con fondo al hacer scroll */
    if (nav) {
        const onScroll = () => nav.classList.toggle('is-scrolled', window.scrollY > 12);
        window.addEventListener('scroll', onScroll, { passive: true });
        onScroll();
    }

    /* Menú móvil */
    if (nav && toggle) {
        const setOpen = (open) => {
            nav.classList.toggle('is-open', open);
            toggle.setAttribute('aria-expanded', String(open));
            toggle.setAttribute('aria-label', open ? t('Cerrar menú') : t('Abrir menú'));
        };
        toggle.addEventListener('click', () => setOpen(!nav.classList.contains('is-open')));
        $$('[data-lp-menu] a').forEach((link) => link.addEventListener('click', () => setOpen(false)));
        document.addEventListener('keydown', (event) => {
            if (event.key === 'Escape' && nav.classList.contains('is-open')) {
                setOpen(false);
                toggle.focus();
            }
        });
        window.matchMedia('(min-width: 901px)').addEventListener('change', (mq) => {
            if (mq.matches) {
                setOpen(false);
            }
        });
    }

    /* Aparición progresiva de secciones */
    const revealables = $$('[data-reveal]');
    if ('IntersectionObserver' in window && !reduceMotion()) {
        const observer = new IntersectionObserver((entries) => {
            entries.forEach((entry) => {
                if (entry.isIntersecting) {
                    entry.target.classList.add('is-visible');
                    observer.unobserve(entry.target);
                }
            });
        }, { threshold: 0.12, rootMargin: '0px 0px -40px 0px' });

        revealables.forEach((el) => {
            const siblings = Array.from(el.parentElement.children).filter((child) => child.hasAttribute('data-reveal'));
            el.style.setProperty('--reveal-delay', Math.min(siblings.indexOf(el), 6) * 80 + 'ms');
            observer.observe(el);
        });
    } else {
        revealables.forEach((el) => el.classList.add('is-visible'));
    }

    /* Inclinación del mockup principal siguiendo el puntero */
    const stage = $('[data-phones]');
    const mainDevice = stage ? $('[data-tilt-target]', stage) : null;
    if (stage && mainDevice && window.matchMedia('(hover: hover) and (min-width: 1101px)').matches) {
        stage.addEventListener('pointermove', (event) => {
            if (reduceMotion()) {
                return;
            }
            const rect = stage.getBoundingClientRect();
            const x = (event.clientX - rect.left) / rect.width - 0.5;
            const y = (event.clientY - rect.top) / rect.height - 0.5;
            mainDevice.style.transform = 'rotateY(' + (-12 + x * 14).toFixed(2) + 'deg) rotateX(' + (6 - y * 10).toFixed(2) + 'deg)';
        });
        stage.addEventListener('pointerleave', () => {
            mainDevice.style.transform = '';
        });
    }

    /* Parallax suave de orbes y float cards */
    const hero = $('[data-hero]');
    if (hero && !reduceMotion() && window.matchMedia('(hover: hover)').matches) {
        const orbs = $$('.orb', hero);
        const floats = $$('.float-card', hero);
        hero.addEventListener('pointermove', (event) => {
            const rect = hero.getBoundingClientRect();
            const x = (event.clientX - rect.left) / rect.width - 0.5;
            const y = (event.clientY - rect.top) / rect.height - 0.5;
            orbs.forEach((orb, i) => {
                const depth = (i + 1) * 12;
                orb.style.translate = (x * depth).toFixed(1) + 'px ' + (y * depth).toFixed(1) + 'px';
            });
            floats.forEach((card, i) => {
                const depth = 8 + i * 6;
                card.style.translate = (x * -depth).toFixed(1) + 'px ' + (y * -depth * 0.6).toFixed(1) + 'px';
            });
        });
    }

    /* Botones magnéticos */
    $$('[data-magnetic]').forEach((btn) => {
        if (!window.matchMedia('(hover: hover)').matches || reduceMotion()) {
            return;
        }
        btn.addEventListener('pointermove', (event) => {
            const rect = btn.getBoundingClientRect();
            const x = event.clientX - rect.left - rect.width / 2;
            const y = event.clientY - rect.top - rect.height / 2;
            btn.style.transform = 'translate(' + (x * 0.18).toFixed(1) + 'px, ' + (y * 0.22).toFixed(1) + 'px)';
        });
        btn.addEventListener('pointerleave', () => {
            btn.style.transform = '';
        });
    });

    /* Pausar marquee al hover */
    const marquee = $('.marquee__track');
    if (marquee) {
        const root = marquee.closest('.marquee');
        root?.addEventListener('pointerenter', () => { marquee.style.animationPlayState = 'paused'; });
        root?.addEventListener('pointerleave', () => { marquee.style.animationPlayState = 'running'; });
    }
})();
