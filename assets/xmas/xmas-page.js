/* Regalos de Navidad (web): árbol 3D, cuenta regresiva y resumen del envío antes de confirmar. */
(function () {
  'use strict';

  const canvas = document.querySelector('[data-xmas-canvas]');
  if (canvas && window.XmasScene) {
    const loading = document.querySelector('[data-xmas-loading]');
    let gifts = [];
    try { gifts = JSON.parse(document.getElementById('xmas-gifts').textContent || '[]'); } catch (e) { gifts = []; }
    window.XmasScene.create(canvas, {
      modelsBase: canvas.dataset.models,
      gifts,
      onReady: () => loading && loading.remove(),
      onGiftTap: (g) => {
        const row = document.getElementById('regalo-' + g.id);
        if (row) row.scrollIntoView({ behavior: 'smooth', block: 'center' });
      },
    });
  }

  const cd = document.querySelector('[data-xmas-countdown]');
  if (cd) {
    let left = parseInt(cd.dataset.xmasCountdown, 10) || 0;
    const fmt = () => {
      const d = Math.floor(left / 86400), h = Math.floor((left % 86400) / 3600), m = Math.floor((left % 3600) / 60), s = left % 60;
      cd.textContent = '⏳ ' + d + 'd ' + String(h).padStart(2, '0') + 'h ' + String(m).padStart(2, '0') + 'm ' + String(s).padStart(2, '0') + 's';
    };
    fmt();
    setInterval(() => { if (left > 0) { left--; fmt(); } else { location.reload(); } }, 1000);
  }

  const form = document.querySelector('[data-xmas-form]');
  if (form) {
    const summary = form.querySelector('[data-xmas-summary]');
    const qty = form.querySelector('[data-xmas-qty]');
    const pct = parseInt(summary.dataset.commission, 10) || 0;
    const money = (c) => 'US$ ' + (c / 100).toFixed(2).replace('.', ',');
    const update = () => {
      const p = form.querySelector('input[name="price_cents"]:checked');
      const price = p ? parseInt(p.value, 10) : 0;
      const n = parseInt(qty.value, 10) || 1;
      const total = price * n;
      const net = total - Math.round((price * pct) / 100) * n;
      summary.textContent = n + ' × ' + money(price) + ' = ' + money(total) + ' · comisión TREVIX ' + pct + '% · recibe ' + money(net);
    };
    form.addEventListener('change', update);
    update();
    form.addEventListener('submit', (e) => {
      const btn = form.querySelector('[data-xmas-confirm]');
      if (!window.confirm(summary.textContent + '\n\n' + btn.dataset.xmasConfirm)) { e.preventDefault(); return; }
      btn.disabled = true;
    });
  }
})();
