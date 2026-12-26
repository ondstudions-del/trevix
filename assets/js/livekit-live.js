/**
 * Reproductor web de lives TREVIX (LiveKit) con pantalla completa tipo YouTube.
 */
(function () {
  'use strict';

  const joinEl = document.getElementById('live-watch-join');
  const videoEl = document.getElementById('live-watch-video');
  const stageEl = document.getElementById('live-watch-stage');
  const playerEl = document.getElementById('live-watch-player');
  const statusEl = document.getElementById('live-watch-status');
  const fsBtn = document.getElementById('live-watch-fs');
  if (!joinEl || !videoEl || !playerEl) return;

  let join;
  try {
    join = JSON.parse(joinEl.textContent || '{}');
  } catch (_) {
    return;
  }
  if (!join.url || !join.token) return;

  function setStatus(text, isError) {
    if (!statusEl) return;
    statusEl.textContent = text || '';
    statusEl.hidden = !text;
    statusEl.classList.toggle('is-error', !!isError);
  }

  function attachTrack(track) {
    if (!track) return;
    const el = track.attach();
    if (track.kind === 'video') {
      el.playsInline = true;
      el.autoplay = true;
      el.muted = false;
      el.className = 'live-watch__media live-watch__media--video';
      videoEl.querySelectorAll('.live-watch__media--video').forEach((n) => n.remove());
      videoEl.appendChild(el);
      setStatus('');
    } else if (track.kind === 'audio') {
      el.autoplay = true;
      el.className = 'live-watch__media live-watch__media--audio';
      videoEl.appendChild(el);
    }
  }

  function detachTrack(track) {
    if (!track) return;
    track.detach().forEach((el) => el.remove());
  }

  function showDownloadFallback(reason) {
    if (!statusEl) return;
    const appUrl = join.app_url || 'https://play.google.com/store/apps/details?id=com.ondsc.trevix';
    const deepLink = join.deep_link || '';
    statusEl.hidden = false;
    statusEl.classList.remove('is-error');
    statusEl.innerHTML = '';

    const box = document.createElement('div');
    box.style.cssText = 'display:flex;flex-direction:column;align-items:center;gap:12px;max-width:340px;text-align:center;padding:16px;';

    const title = document.createElement('strong');
    title.textContent = reason || 'Este live no se pudo reproducir en el navegador.';
    title.style.cssText = 'font-size:15px;color:#FAFAFA;';
    box.appendChild(title);

    const sub = document.createElement('span');
    sub.textContent = 'Descarga la app de TREVIX para verlo en vivo con mejor calidad.';
    sub.style.cssText = 'font-size:13px;color:#A1A1AA;line-height:1.4;';
    box.appendChild(sub);

    const actions = document.createElement('div');
    actions.style.cssText = 'display:flex;flex-wrap:wrap;gap:8px;justify-content:center;margin-top:4px;';

    const dl = document.createElement('a');
    dl.className = 'btn btn--primary btn--sm';
    dl.href = appUrl;
    dl.target = '_blank';
    dl.rel = 'noopener noreferrer';
    dl.textContent = 'Descargar la app';
    actions.appendChild(dl);

    if (deepLink) {
      const open = document.createElement('a');
      open.className = 'btn btn--secondary btn--sm';
      open.href = deepLink;
      open.textContent = 'Abrir en la app';
      actions.appendChild(open);
    }

    box.appendChild(actions);
    statusEl.appendChild(box);
  }

  async function start() {
    const LK = window.LivekitClient;
    if (!LK || !LK.Room) {
      showDownloadFallback('No se pudo cargar el reproductor web.');
      return;
    }
    const room = new LK.Room({
      adaptiveStream: true,
      dynacast: true,
    });
    room
      .on(LK.RoomEvent.TrackSubscribed, (track) => attachTrack(track))
      .on(LK.RoomEvent.TrackUnsubscribed, (track) => detachTrack(track))
      .on(LK.RoomEvent.Disconnected, () => setStatus('La transmisión terminó.', true));

    try {
      await room.connect(join.url, join.token);
      room.remoteParticipants.forEach((p) => {
        p.trackPublications.forEach((pub) => {
          if (pub.isSubscribed && pub.track) attachTrack(pub.track);
        });
      });
      if (!videoEl.querySelector('video')) {
        setStatus('Esperando la señal del live…');
      }
    } catch (_) {
      showDownloadFallback('No se pudo conectar al reproductor web.');
    }
  }

  function isFs() {
    return !!(document.fullscreenElement || document.webkitFullscreenElement);
  }

  async function toggleFs() {
    const target = stageEl || playerEl;
    try {
      if (isFs()) {
        if (document.exitFullscreen) await document.exitFullscreen();
        else if (document.webkitExitFullscreen) document.webkitExitFullscreen();
      } else if (target.requestFullscreen) {
        await target.requestFullscreen();
      } else if (target.webkitRequestFullscreen) {
        target.webkitRequestFullscreen();
      }
    } catch (_) {}
  }

  if (fsBtn) fsBtn.addEventListener('click', toggleFs);
  document.addEventListener('fullscreenchange', () => {
    playerEl.classList.toggle('is-fullscreen', isFs());
  });

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => setTimeout(start, 50));
  } else {
    setTimeout(start, 50);
  }
})();
