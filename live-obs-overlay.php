<?php
declare(strict_types=1);

/**
 * Browser Source OBS — comentarios o regalos (fondo transparente).
 * URLs: live-obs-comments.php?t=…  |  live-obs-gifts.php?t=…
 */
$token = isset($_GET['t']) ? trim((string) $_GET['t']) : '';
$kind = isset($_GET['kind']) ? strtolower(trim((string) $_GET['kind'])) : 'comments';
if (!preg_match('/^[a-f0-9]{32,64}$/', $token)) {
    http_response_code(404);
    exit;
}
if (!in_array($kind, ['comments', 'gifts'], true)) {
    $kind = 'comments';
}

$feedPath = 'live-obs-feed.php';
$feedQs = http_build_query(['t' => $token, 'kind' => $kind]);
$feedUrl = $feedPath . '?' . $feedQs;
$w = 1280;
$h = 720;

header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store');
?>
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=<?= $w ?>, height=<?= $h ?>" />
  <meta name="color-scheme" content="dark" />
  <title>TREVIX · Live <?= htmlspecialchars($kind, ENT_QUOTES, 'UTF-8') ?></title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%; height: 100%;
      background: transparent;
      overflow: hidden;
      font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
    }
    body {
      display: flex;
      flex-direction: column;
      justify-content: flex-end;
      padding: 16px 20px 48px;
    }
    #stack {
      display: flex;
      flex-direction: column;
      gap: 8px;
      max-width: 520px;
      pointer-events: none;
    }
    .msg {
      align-self: flex-start;
      max-width: 100%;
      padding: 8px 12px;
      border-radius: 14px;
      background: rgba(0, 0, 0, 0.58);
      color: #fff;
      font-size: 17px;
      line-height: 1.35;
      animation: msgIn 0.35s ease-out;
    }
    .msg b { color: #e9d5ff; font-weight: 600; margin-right: 6px; }
    .gift {
      align-self: flex-start;
      display: flex; align-items: center; gap: 12px;
      padding: 12px 16px;
      border-radius: 18px;
      background: linear-gradient(95deg, rgba(190, 24, 93, 0.82), rgba(109, 40, 217, 0.72));
      color: #fff;
      font-size: 18px;
      font-weight: 600;
      animation: giftPop 0.5s cubic-bezier(0.2, 1.2, 0.3, 1);
    }
    .gift img { width: 48px; height: 48px; object-fit: contain; }
    @keyframes msgIn { from { opacity: 0; transform: translateY(14px); } to { opacity: 1; transform: none; } }
    @keyframes giftPop { 0% { opacity: 0; transform: scale(0.65); } 70% { transform: scale(1.04); } 100% { opacity: 1; transform: scale(1); } }
  </style>
</head>
<body>
  <div id="stack" aria-live="polite"></div>
  <script>
    const FEED = <?= json_encode($feedUrl, JSON_UNESCAPED_SLASHES) ?>;
    const KIND = <?= json_encode($kind) ?>;
    const stack = document.getElementById('stack');
    let afterMsg = 0, afterGift = 0;
    const MAX = KIND === 'gifts' ? 6 : 16;

    function trimStack() {
      while (stack.children.length > MAX) stack.removeChild(stack.firstChild);
    }

    function addMsg(m) {
      const el = document.createElement('div');
      el.className = 'msg';
      const name = document.createElement('b');
      name.textContent = (m.name || 'TREVIX') + ':';
      el.appendChild(name);
      el.appendChild(document.createTextNode(' ' + (m.body || '')));
      stack.appendChild(el);
      trimStack();
    }

    function addGift(g) {
      const el = document.createElement('div');
      el.className = 'gift';
      if (g.media_url) {
        const img = document.createElement('img');
        img.src = g.media_url;
        img.alt = '';
        el.appendChild(img);
      }
      const text = document.createElement('span');
      text.textContent = g.line || ((g.from || '') + ' · ' + (g.gift_name || ''));
      el.appendChild(text);
      stack.appendChild(el);
      trimStack();
    }

    async function tick() {
      try {
        const url = FEED + '&after_msg=' + afterMsg + '&after_gift=' + afterGift + '&_=' + Date.now();
        const res = await fetch(url, { cache: 'no-store', credentials: 'omit' });
        if (!res.ok) return;
        const d = await res.json();
        if (!d.active) return;
        if (KIND === 'comments') {
          (d.messages || []).forEach(addMsg);
        } else {
          (d.gifts || []).forEach(addGift);
        }
        afterMsg = d.after_msg ?? afterMsg;
        afterGift = d.after_gift ?? afterGift;
      } catch (_) {}
    }

    tick();
    setInterval(tick, 1500);
  </script>
</body>
</html>