/* THE BATTLE DRAGONS — vuelo infinito 3D.
 * Three.js r147 + modelos GLB descargados en el teléfono (carpeta local).
 * Flutter ⇄ JS: canal `TrevixGame` (JS→Flutter) y objeto global `TG` (Flutter→JS). */
(function () {
  'use strict';

  var TG = (window.TG = {});
  var post = function (o) {
    try { window.TrevixGame.postMessage(JSON.stringify(o)); } catch (e) { /* sin canal (navegador) */ }
  };

  // ───────────────────────── util ─────────────────────────
  var clamp = function (v, a, b) { return Math.max(a, Math.min(b, v)); };
  var lerp = function (a, b, t) { return a + (b - a) * t; };
  var rnd = function (a, b) { return a + Math.random() * (b - a); };
  var pick = function (a) { return a[(Math.random() * a.length) | 0]; };
  var $ = function (id) { return document.getElementById(id); };
  var smooth = function (a, b, x) { var t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
  var col = function (hex) { return new THREE.Color(hex).convertSRGBToLinear(); };
  function wpick(list) {
    var sum = 0, i;
    for (i = 0; i < list.length; i++) sum += list[i][1];
    var r = Math.random() * sum;
    for (i = 0; i < list.length; i++) { r -= list[i][1]; if (r <= 0) return list[i]; }
    return list[list.length - 1];
  }
  function hash(i, j) { var h = Math.sin(i * 127.1 + j * 311.7) * 43758.5453; return h - Math.floor(h); }
  function vnoise(x, y) {
    var i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j;
    var u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    return lerp(lerp(hash(i, j), hash(i + 1, j), u), lerp(hash(i, j + 1), hash(i + 1, j + 1), u), v);
  }
  function fbm(x, y) { var s = 0, a = 0.5, f = 1; for (var k = 0; k < 4; k++) { s += a * vnoise(x * f, y * f); f *= 2.03; a *= 0.5; } return s; }

  // ───────────────────────── constantes ─────────────────────────
  var BX = 6.0, BY0 = -2.7, BY1 = 4.3;        // límites de vuelo
  var DR = 0.75;                               // radio del dragón
  var SPAWN_Z = -240;
  var DAY_LEN = 170;                           // segundos de un ciclo día → noche
  var SEASON_M = 650;                          // metros por estación
  var FILES = ['dragon_fly', 'wyvern_fly', 'eagle', 'bat', 'bee', 'dragonfly', 'gem', 'gem_ruby', 'chest',
    'pu_magnet', 'pu_shield', 'pu_boost', 'pu_mult', 'pu_energy',
    'tree_spring', 'tree_summer', 'tree_autumn', 'tree_winter', 'fir_snow', 'pine_tall', 'pine_wide', 'oak', 'birch',
    'boulder', 'snowman', 'pumpkin', 'tulips', 'balloon_red', 'balloon_blue', 'balloon_sun', 'balloon_basket',
    'Pterodactylus', 'Oviraptor', 'Plesiosaurus', 'Carnotaurus', 'Trex', 'Spinosaurus',
    'GolofaBeetle', 'AtlasBeetle', 'RainbowScarab', 'TitanBeetle', 'HarlequinBeetle', 'Manticora', 'Asianladybeetle', 'RoseChafer'];

  var SEASONS = [
    { name: 'Primavera', icon: '🌸', grass: 0x8fd16a, forest: 0x4f9e48, rock: 0x8f8577, snow: 0xf4f6ff, water: 0x4fb3d9, snowLine: 30, treeLine: 14,
      trees: [['tree_spring', 3, [4.5, 6.5]], ['pine_tall', 4, [5, 8]], ['birch', 3, [5.5, 8.5]]], deco: 'tulips',
      fx: { colors: [0xf9a8d4, 0xfbcfe8, 0xffffff], fall: 1.1, sway: 1.8, size: 0.3, n: 1 } },
    { name: 'Verano', icon: '☀️', grass: 0x71c04a, forest: 0x2f7d36, rock: 0x93806a, snow: 0xf4f6ff, water: 0x3aa6d8, snowLine: 44, treeLine: 18,
      trees: [['oak', 3, [5, 8]], ['tree_summer', 2, [4.5, 6.5]], ['pine_tall', 3, [5, 8]], ['pine_wide', 3, [4.5, 7]]], deco: 'boulder',
      fx: { colors: [0xfde68a, 0xfef3c7], fall: 0.2, sway: 1.2, size: 0.16, n: 0.35 } },
    { name: 'Otoño', icon: '🍂', grass: 0xc9a24e, forest: 0xb5652c, rock: 0x8a7464, snow: 0xf4f6ff, water: 0x3b8fb5, snowLine: 36, treeLine: 16,
      trees: [['tree_autumn', 5, [4.5, 6.5]], ['pine_wide', 3, [4.5, 7]], ['pine_tall', 2, [5, 8]]], deco: 'pumpkin',
      fx: { colors: [0xf59e0b, 0xea580c, 0xdc2626, 0xfacc15], fall: 1.6, sway: 2.4, size: 0.34, n: 1 } },
    { name: 'Invierno', icon: '❄️', grass: 0xeaf1f8, forest: 0xc3d0e0, rock: 0x8e97a8, snow: 0xffffff, water: 0x9fd3ea, snowLine: -90, treeLine: 12,
      trees: [['fir_snow', 6, [4.5, 7.5]], ['tree_winter', 3, [4.5, 6.5]]], deco: 'snowman',
      fx: { colors: [0xffffff, 0xe0f2fe], fall: 2.2, sway: 1.0, size: 0.26, n: 1.4 } }
  ];

  // Ciclo del día: t ∈ [0,1). Colores sRGB.
  var TOD = [
    { t: 0.00, top: 0x3f7fe0, hor: 0xcfe8ff, bot: 0xa9cbe8, sun: 0xfff1d6, light: 0xfff4e0, li: 1.25, hs: 0xdbeaff, hg: 0x5d6b4a, hi: 0.95, stars: 0, moon: 0, elev: 0.2, cloud: 0xffffff },
    { t: 0.30, top: 0x2f6fd6, hor: 0xbfe0ff, bot: 0x9fc3e6, sun: 0xfff6e0, light: 0xffffff, li: 1.3, hs: 0xe2eeff, hg: 0x5d6b4a, hi: 1.0, stars: 0, moon: 0, elev: 0.3, cloud: 0xffffff },
    { t: 0.42, top: 0x3e5fae, hor: 0xffc98a, bot: 0xc9a2a0, sun: 0xffb36b, light: 0xffc89a, li: 1.1, hs: 0xffd9b8, hg: 0x5a4a52, hi: 0.85, stars: 0, moon: 0, elev: 0.16, cloud: 0xffd7b5 },
    { t: 0.50, top: 0x3b2a6e, hor: 0xff7a59, bot: 0x6b3b5e, sun: 0xff6a3d, light: 0xff9a6b, li: 0.9, hs: 0xffb08f, hg: 0x4a3550, hi: 0.75, stars: 0.05, moon: 0, elev: 0.075, cloud: 0xffb39a },
    { t: 0.57, top: 0x14123a, hor: 0x8a3f7a, bot: 0x2a1a3a, sun: 0xff5a4d, light: 0x9a7ab8, li: 0.55, hs: 0x8f7ab8, hg: 0x2a2440, hi: 0.6, stars: 0.55, moon: 0.4, elev: -0.12, cloud: 0x9a86b8 },
    { t: 0.65, top: 0x050816, hor: 0x1a2350, bot: 0x070a18, sun: 0x000000, light: 0x8fa6ff, li: 0.42, hs: 0x5a6aa8, hg: 0x141a30, hi: 0.5, stars: 1, moon: 1, elev: -0.3, cloud: 0x46507a },
    { t: 0.88, top: 0x050816, hor: 0x1a2350, bot: 0x070a18, sun: 0x000000, light: 0x8fa6ff, li: 0.42, hs: 0x5a6aa8, hg: 0x141a30, hi: 0.5, stars: 1, moon: 1, elev: -0.3, cloud: 0x46507a },
    { t: 0.95, top: 0x2a2f6e, hor: 0xffa48c, bot: 0x6a5a7a, sun: 0xff9a7a, light: 0xffc0a0, li: 0.8, hs: 0xffc7b5, hg: 0x4a4650, hi: 0.7, stars: 0.2, moon: 0.2, elev: 0.07, cloud: 0xffc2b0 },
    { t: 1.00, top: 0x3f7fe0, hor: 0xcfe8ff, bot: 0xa9cbe8, sun: 0xfff1d6, light: 0xfff4e0, li: 1.25, hs: 0xdbeaff, hg: 0x5d6b4a, hi: 0.95, stars: 0, moon: 0, elev: 0.2, cloud: 0xffffff }
  ];

  // mode: swoop (picada), dash (embestida), stinger/shooter (disparan), sweep (cruza), swarm (bandada), thrower (lanza rocas)
  var ENEMIES = [
    { key: 'eagle', tier: 1, h: 2.6, r: 1.0, mode: 'swoop', hp: 1, name: 'Águila', day: true },
    { key: 'Pterodactylus', tier: 1, h: 3.0, r: 1.1, mode: 'swoop', hp: 1, name: 'Pterodáctilo', anim: ['attack', 'idle'] },
    { key: 'bee', tier: 1, h: 1.9, r: 0.85, mode: 'stinger', hp: 1, name: 'Abeja gigante', day: true },
    { key: 'dragonfly', tier: 1, h: 2.6, r: 0.9, mode: 'dash', hp: 1, name: 'Libélula', day: true },
    { key: 'Asianladybeetle', tier: 1, h: 1.8, r: 0.85, mode: 'dash', hp: 1, name: 'Mariquita gigante', anim: ['fly', 'buzz'] },
    { key: 'RoseChafer', tier: 1, h: 1.8, r: 0.85, mode: 'dash', hp: 1, name: 'Escarabajo rosa', anim: ['fly', 'buzz'] },
    { key: 'bat', tier: 1, h: 1.7, r: 0.8, mode: 'swarm', hp: 1, name: 'Murciélagos', night: true },
    { key: 'HarlequinBeetle', tier: 2, h: 2.2, r: 1.0, mode: 'dash', hp: 2, name: 'Escarabajo arlequín', anim: ['fly', 'buzz'] },
    { key: 'GolofaBeetle', tier: 2, h: 2.7, r: 1.2, mode: 'dash', hp: 2, name: 'Golofa', anim: ['fly', 'buzz'] },
    { key: 'AtlasBeetle', tier: 2, h: 2.8, r: 1.25, mode: 'dash', hp: 2, name: 'Escarabajo Atlas', anim: ['fly', 'buzz'] },
    { key: 'wyvern_fly', tier: 2, h: 5.2, r: 1.7, mode: 'shooter', hp: 3, name: 'Guiverno' },
    { key: 'Plesiosaurus', tier: 2, h: 4.2, r: 1.9, mode: 'sweep', hp: 2, name: 'Plesiosaurio', anim: ['walk', 'idle'] },
    { key: 'Oviraptor', tier: 2, h: 2.6, r: 1.1, mode: 'thrower', hp: 2, name: 'Oviraptor', anim: ['idle'] },
    { key: 'RainbowScarab', tier: 3, h: 3.0, r: 1.3, mode: 'stinger', hp: 3, name: 'Escarabajo arcoíris', anim: ['fly', 'buzz'] },
    { key: 'TitanBeetle', tier: 3, h: 4.6, r: 2.1, mode: 'dash', hp: 4, name: 'Escarabajo Titán', anim: ['fly', 'run'] },
    { key: 'Manticora', tier: 3, h: 4.2, r: 2.0, mode: 'dash', hp: 4, name: 'Mantícora', anim: ['fly', 'run'] },
    { key: 'Carnotaurus', tier: 3, h: 5.6, r: 2.4, mode: 'thrower', hp: 5, name: 'Carnotauro', anim: ['idle'] },
    { key: 'Trex', tier: 3, h: 6.2, r: 2.6, mode: 'thrower', hp: 6, name: 'T-Rex', anim: ['idle'] },
    { key: 'Spinosaurus', tier: 3, h: 6.2, r: 2.6, mode: 'thrower', hp: 6, name: 'Espinosaurio', anim: ['idle'] }
  ];

  var PU = {
    magnet: { color: 0xef4444, icon: '🧲', name: 'Imán', dur: 9, model: 'pu_magnet' },
    shield: { color: 0x38bdf8, icon: '🛡️', name: 'Escudo', dur: 14, model: 'pu_shield' },
    boost: { color: 0xfacc15, icon: '⚡', name: 'Impulso', dur: 4.2, model: 'pu_boost' },
    mult: { color: 0xa855f7, icon: '×2', name: 'Multiplicador', dur: 10, model: 'pu_mult' },
    energy: { color: 0x22c55e, icon: '💚', name: 'Energía', dur: 0, model: 'pu_energy' }
  };

  // ───────────────────────── estado ─────────────────────────
  var S = TG.state = {
    mode: 'boot', t: 0, playT: 0, dist: 0, score: 0, coins: 0, enemies: 0, kills: 0,
    hearts: 3, maxHearts: 3, hits: 0, invuln: 0, shield: 0, magnet: 0, mult: 0, boost: 0, bonus: 0,
    level: 1, spawnCursor: 40, season: 0, shake: 0, slow: 1, puTimer: 14, portalTimer: 55, overT: 0,
    fire: 2, fireMax: 2, fireCd: 0, combo: 0, comboT: 0, tod: 0.05, todFixed: null, god: false,
    points: 0, lvMin: 0, lvNext: 1500, lvUp: false
  };
  var P = { x: 0, y: 0.6, tx: 0, ty: 0.6, vx: 0, vy: 0 };
  var bests = { best: 0 };
  var muted = false;
  var W = { s: 0, v: 0 };   // avance del paisaje (no se reinicia)

  // ───────────────────────── renderer / escena ─────────────────────────
  var canvas = $('c');
  var renderer = new THREE.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false, powerPreference: 'high-performance' });
  // Calidad adaptativa: si el móvil no sostiene ~50 fps baja la resolución y luego la densidad de árboles.
  var Q = { max: Math.min(window.devicePixelRatio || 1, 1.5), pr: 1, trees: 1, acc: 0, n: 0, good: 0, drops: 0, warm: 3, fixed: /fixq/.test(location.search) };
  Q.pr = Q.max;
  renderer.setPixelRatio(Q.pr);
  function qualityTick(dt) {
    if ((S.mode !== 'play' && S.mode !== 'menu') || Q.fixed) return;
    if (Q.warm > 0) { Q.warm -= dt; return; }
    Q.acc += dt; Q.n++;
    if (Q.acc < 1.5) return;
    var avg = Q.acc / Q.n; Q.acc = 0; Q.n = 0;
    if (avg > 1 / 48) {
      Q.good = 0; Q.drops++;
      if (Q.pr > 1.0) { Q.pr = Math.max(1.0, Q.pr - 0.2); renderer.setPixelRatio(Q.pr); Q.warm = 1; }
      else if (Q.trees > 0.5) Q.trees = Math.max(0.5, Q.trees - 0.25);
      else if (Q.pr > 0.75) { Q.pr = Math.max(0.75, Q.pr - 0.125); renderer.setPixelRatio(Q.pr); Q.warm = 1; }
    } else if (avg < 1 / 56 && Q.drops < 3 && ++Q.good >= 4) {
      Q.good = 0;
      if (Q.pr < Q.max && Q.trees >= 1) { Q.pr = Math.min(Q.max, Q.pr + 0.1); renderer.setPixelRatio(Q.pr); Q.warm = 1; }
      else if (Q.trees < 1) Q.trees = Math.min(1, Q.trees + 0.25);
    }
  }
  renderer.outputEncoding = THREE.sRGBEncoding;
  var scene = new THREE.Scene();
  var camera = new THREE.PerspectiveCamera(62, 1, 0.1, 1200);
  scene.fog = new THREE.Fog(0xcfe8ff, 90, 420);
  var hemi = new THREE.HemisphereLight(0xdfe6ff, 0x5b3d8f, 0.95);
  scene.add(hemi);
  var sunLight = new THREE.DirectionalLight(0xffffff, 1.2);
  sunLight.position.set(-4, 9, 6);
  scene.add(sunLight);

  function resize() {
    var w = window.innerWidth, h = window.innerHeight;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }
  window.addEventListener('resize', resize);
  resize();

  // ───────────────────────── cielo: sol, luna, estrellas ─────────────────────────
  var skyU = {
    top: { value: new THREE.Color() }, hor: { value: new THREE.Color() }, bot: { value: new THREE.Color() },
    sunDir: { value: new THREE.Vector3(0, 0.4, -1).normalize() }, sunCol: { value: new THREE.Color() }, sunI: { value: 1 },
    moonDir: { value: new THREE.Vector3(0.4, 0.2, -1).normalize() }, moonI: { value: 0 }
  };
  var sky = new THREE.Mesh(new THREE.SphereGeometry(900, 32, 20), new THREE.ShaderMaterial({
    uniforms: skyU, side: THREE.BackSide, depthWrite: false, fog: false,
    vertexShader: 'varying vec3 vd; void main(){ vd = position; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: [
      'uniform vec3 top; uniform vec3 hor; uniform vec3 bot; uniform vec3 sunDir; uniform vec3 sunCol; uniform float sunI;',
      'uniform vec3 moonDir; uniform float moonI; varying vec3 vd;',
      'void main(){',
      ' vec3 d = normalize(vd); float h = d.y;',
      ' vec3 c = h > 0.0 ? mix(hor, top, pow(smoothstep(0.0, 0.62, h), 0.75)) : mix(hor, bot, smoothstep(0.0, -0.3, h));',
      ' float s = max(dot(d, sunDir), 0.0);',
      ' c += sunCol * (pow(s, 5.0) * 0.32 + pow(s, 48.0) * 0.55) * sunI;',
      ' c = mix(c, vec3(1.0, 0.97, 0.88), smoothstep(0.99875, 0.9992, s) * sunI);',
      ' float m = max(dot(d, moonDir), 0.0);',
      ' float disc = smoothstep(0.99915, 0.9995, m);',
      ' vec3 mc = vec3(0.93, 0.94, 1.0) - vec3(0.12) * smoothstep(0.9997, 1.0, dot(normalize(d + vec3(0.004,0.003,0.0)), moonDir));',
      ' c = mix(c, mc, disc * moonI);',
      ' c += vec3(0.45, 0.55, 0.9) * pow(m, 60.0) * 0.35 * moonI;',
      ' gl_FragColor = vec4(c, 1.0);',
      '}'].join(String.fromCharCode(10))
  }));
  sky.renderOrder = -10;
  scene.add(sky);

  var starsGeo = new THREE.BufferGeometry();
  (function () {
    var n = 520, a = new Float32Array(n * 3);
    for (var i = 0; i < n; i++) {
      var th = Math.random() * Math.PI * 2, ph = Math.acos(rnd(0.02, 1)), r = 800;
      a[i * 3] = Math.sin(ph) * Math.cos(th) * r; a[i * 3 + 1] = Math.cos(ph) * r; a[i * 3 + 2] = Math.sin(ph) * Math.sin(th) * r;
    }
    starsGeo.setAttribute('position', new THREE.BufferAttribute(a, 3));
  })();
  function softTexture(inner, outer, mid) {
    var c = document.createElement('canvas'); c.width = c.height = 128;
    var x = c.getContext('2d');
    var g = x.createRadialGradient(64, 64, 2, 64, 64, 62);
    g.addColorStop(0, inner); if (mid) g.addColorStop(0.35, mid); g.addColorStop(1, outer);
    x.fillStyle = g; x.fillRect(0, 0, 128, 128);
    var t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
  }
  var dotTex = softTexture('rgba(255,255,255,1)', 'rgba(255,255,255,0)', 'rgba(255,255,255,.75)');
  var starsMat = new THREE.PointsMaterial({ color: 0xffffff, map: dotTex, size: 3.2, sizeAttenuation: false, transparent: true, opacity: 0, fog: false, depthWrite: false });
  var stars = new THREE.Points(starsGeo, starsMat);
  stars.renderOrder = -9;
  scene.add(stars);
  var shoot = new THREE.Sprite(new THREE.SpriteMaterial({ map: (function () {
    var c = document.createElement('canvas'); c.width = 256; c.height = 16;
    var x = c.getContext('2d'); var g = x.createLinearGradient(0, 0, 256, 0);
    g.addColorStop(0, 'rgba(255,255,255,0)'); g.addColorStop(0.85, 'rgba(220,235,255,.9)'); g.addColorStop(1, 'rgba(255,255,255,1)');
    x.fillStyle = g; x.fillRect(0, 6, 256, 4);
    var t = new THREE.CanvasTexture(c); return t;
  })(), transparent: true, fog: false, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0 }));
  shoot.scale.set(60, 3.5, 1);
  scene.add(shoot);
  var shootS = { t: 0, next: 4, x: 0, y: 0, vx: 0, vy: 0 };

  // ───────────────────────── materiales / texturas ─────────────────────────
  function canvasTex(w, h, draw) {
    var c = document.createElement('canvas'); c.width = w; c.height = h;
    draw(c.getContext('2d'), w, h);
    var t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
  }
  var coinFace = canvasTex(128, 128, function (x) {
    var g = x.createRadialGradient(52, 48, 6, 64, 64, 64);
    g.addColorStop(0, '#fff7c2'); g.addColorStop(0.55, '#fbbf24'); g.addColorStop(1, '#b45309');
    x.fillStyle = g; x.beginPath(); x.arc(64, 64, 64, 0, 7); x.fill();
    x.strokeStyle = 'rgba(120,53,15,.55)'; x.lineWidth = 6; x.beginPath(); x.arc(64, 64, 52, 0, 7); x.stroke();
    x.fillStyle = '#92400e'; x.font = 'bold 70px "Space Grotesk",Arial,sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillText('#', 64, 68);
  });
  var M = {
    cloud: new THREE.MeshLambertMaterial({ color: col(0xffffff), emissive: col(0x3a3f4a) }),
    cloudDark: new THREE.MeshLambertMaterial({ color: col(0x55536e), emissive: col(0x0c0c14) }),
    rock: new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true }),
    terrain: new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true }),
    arch: new THREE.MeshStandardMaterial({ color: col(0xf5e9c8), emissive: col(0x7c3aed), emissiveIntensity: 0.45, roughness: 0.45, metalness: 0.35 }),
    archRune: new THREE.MeshBasicMaterial({ color: col(0x22d3ee) }),
    ring: new THREE.MeshBasicMaterial({ color: col(0x22d3ee) }),
    ringDone: new THREE.MeshBasicMaterial({ color: col(0x86efac) }),
    portal: new THREE.MeshBasicMaterial({ color: col(0xc084fc) }),
    coinSide: new THREE.MeshStandardMaterial({ color: col(0xf59e0b), emissive: col(0x92400e), emissiveIntensity: 0.4, metalness: 0.8, roughness: 0.3 }),
    coinFace: new THREE.MeshStandardMaterial({ map: coinFace, emissive: col(0xb45309), emissiveIntensity: 0.25, metalness: 0.55, roughness: 0.35 }),
    bolt: new THREE.MeshBasicMaterial({ color: col(0xfffbd1), fog: false }),
    rope: new THREE.MeshLambertMaterial({ color: col(0x6b4f3a) }),
    grass: SEASONS.map(function (s) { return new THREE.MeshLambertMaterial({ color: col(s.grass), flatShading: true }); })
  };
  var G = {
    puff: new THREE.IcosahedronGeometry(1, 2),
    coin: (function () { var g = new THREE.CylinderGeometry(0.5, 0.5, 0.12, 22); g.rotateX(Math.PI / 2); return g; })(),
    seg: new THREE.CylinderGeometry(0.07, 0.07, 1, 5)
  };
  var coinMats = [M.coinSide, M.coinFace, M.coinFace];

  function glowTex(c1, c2) { return softTexture(c1, 'rgba(0,0,0,0)', c2); }
  var TX = {
    fire: glowTex('rgba(255,250,220,1)', 'rgba(255,140,40,.85)'),
    fireBlue: glowTex('rgba(240,250,255,1)', 'rgba(130,110,255,.85)'),
    enemyFire: glowTex('rgba(255,235,235,1)', 'rgba(239,40,80,.85)'),
    sting: glowTex('rgba(255,255,220,1)', 'rgba(250,204,21,.85)'),
    halo: glowTex('rgba(255,255,255,.9)', 'rgba(255,255,255,.35)'),
    warn: canvasTex(128, 128, function (x) {
      x.fillStyle = '#ef4444'; x.beginPath(); x.arc(64, 64, 56, 0, 7); x.fill();
      x.strokeStyle = '#fff'; x.lineWidth = 8; x.stroke();
      x.fillStyle = '#fff'; x.font = 'bold 84px Arial'; x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText('!', 64, 70);
    })
  };
  var portalTex = canvasTex(256, 256, function (x) {
    x.translate(128, 128);
    for (var i = 0; i < 64; i++) {
      var a = i / 64 * Math.PI * 2;
      var g = x.createLinearGradient(0, 0, Math.cos(a) * 126, Math.sin(a) * 126);
      g.addColorStop(0, 'rgba(255,255,255,0.95)'); g.addColorStop(0.5, i % 2 ? 'rgba(168,85,247,.7)' : 'rgba(34,211,238,.7)'); g.addColorStop(1, 'rgba(37,99,235,0)');
      x.strokeStyle = g; x.lineWidth = 7; x.beginPath(); x.moveTo(0, 0);
      x.quadraticCurveTo(Math.cos(a + 0.8) * 70, Math.sin(a + 0.8) * 70, Math.cos(a + 1.6) * 126, Math.sin(a + 1.6) * 126); x.stroke();
    }
  });
  // Nubes tipo cúmulo (base plana, sombreado inferior)
  function cumulusTex(seed) {
    return canvasTex(512, 256, function (x, w, h) {
      var n = 16 + (seed % 3) * 4;
      for (var i = 0; i < n; i++) {
        var f = i / n, cx = 60 + Math.random() * (w - 120);
        var mid = 1 - Math.abs(cx - w / 2) / (w / 2);
        var r = (26 + Math.random() * 46) * (0.55 + mid * 0.75);
        var cy = h * 0.74 - r * (0.35 + Math.random() * 0.55) * (0.6 + mid);
        var g = x.createRadialGradient(cx - r * 0.25, cy - r * 0.3, r * 0.1, cx, cy, r);
        g.addColorStop(0, 'rgba(255,255,255,1)'); g.addColorStop(0.7, 'rgba(250,251,255,.92)'); g.addColorStop(1, 'rgba(240,244,255,0)');
        x.fillStyle = g; x.beginPath(); x.arc(cx, cy, r, 0, 7); x.fill();
        if (f < 0) break;
      }
      x.globalCompositeOperation = 'source-atop';
      var sh = x.createLinearGradient(0, h * 0.25, 0, h * 0.78);
      sh.addColorStop(0, 'rgba(255,255,255,0)'); sh.addColorStop(1, 'rgba(120,132,170,.55)');
      x.fillStyle = sh; x.fillRect(0, 0, w, h);
      x.globalCompositeOperation = 'destination-out';
      var cut = x.createLinearGradient(0, h * 0.7, 0, h * 0.82);
      cut.addColorStop(0, 'rgba(0,0,0,0)'); cut.addColorStop(1, 'rgba(0,0,0,1)');
      x.fillStyle = cut; x.fillRect(0, h * 0.7, w, h * 0.3);
    });
  }
  var cloudTexs = [0, 1, 2, 3].map(cumulusTex);

  // ───────────────────────── audio (sintetizado) ─────────────────────────
  var actx = null;
  function audio() {
    if (actx && actx.state === 'suspended') { try { actx.resume(); } catch (e) { /* */ } }
    if (actx || muted) return actx;
    try { actx = new (window.AudioContext || window.webkitAudioContext)(); } catch (e) { actx = null; }
    return actx;
  }
  function beep(f, d, type, vol, slide) {
    if (muted) return;
    var a = audio(); if (!a) return;
    try {
      var o = a.createOscillator(), g = a.createGain();
      o.type = type || 'sine'; o.frequency.value = f;
      if (slide) o.frequency.exponentialRampToValueAtTime(Math.max(30, f * slide), a.currentTime + d);
      g.gain.value = vol || 0.06;
      g.gain.exponentialRampToValueAtTime(0.0001, a.currentTime + d);
      o.connect(g); g.connect(a.destination); o.start(); o.stop(a.currentTime + d);
    } catch (e) { /* ignore */ }
  }
  function noise(d, vol, freq) {
    if (muted) return;
    var a = audio(); if (!a) return;
    try {
      var n = Math.floor(a.sampleRate * d), b = a.createBuffer(1, n, a.sampleRate), ch = b.getChannelData(0);
      for (var i = 0; i < n; i++) ch[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 2);
      var s = a.createBufferSource(), f = a.createBiquadFilter(), g = a.createGain();
      f.type = 'lowpass'; f.frequency.value = freq || 900; g.gain.value = vol || 0.12;
      s.buffer = b; s.connect(f); f.connect(g); g.connect(a.destination); s.start();
    } catch (e) { /* ignore */ }
  }
  var sfx = {
    coin: function (k) { var f = 880 * Math.pow(1.03, Math.min(k || 0, 16)); beep(f, 0.08, 'triangle', 0.045, 1.5); setTimeout(function () { beep(f * 1.5, 0.09, 'triangle', 0.035); }, 50); },
    gem: function () { beep(1200, 0.1, 'sine', 0.05, 1.3); setTimeout(function () { beep(1600, 0.16, 'sine', 0.05, 1.2); }, 70); },
    hit: function () { beep(160, 0.35, 'sawtooth', 0.12, 0.4); noise(0.25, 0.12, 600); },
    power: function () { beep(520, 0.12, 'square', 0.04, 2); setTimeout(function () { beep(780, 0.18, 'square', 0.04, 1.5); }, 90); },
    smash: function () { noise(0.35, 0.18, 1400); beep(220, 0.25, 'square', 0.05, 0.4); },
    fire: function () { noise(0.28, 0.1, 2200); beep(300, 0.18, 'sawtooth', 0.03, 0.6); },
    warn: function () { beep(980, 0.08, 'square', 0.03); setTimeout(function () { beep(980, 0.08, 'square', 0.03); }, 120); },
    thunder: function () { noise(0.9, 0.2, 400); },
    portal: function () { beep(300, 0.6, 'sine', 0.08, 3); },
    over: function () { beep(330, 0.7, 'sawtooth', 0.1, 0.25); },
    ring: function () { beep(660, 0.12, 'sine', 0.06, 1.6); },
    combo: function () { [660, 880, 1100].forEach(function (f, i) { setTimeout(function () { beep(f, 0.1, 'triangle', 0.05); }, i * 70); }); }
  };

  // ───────────────────────── partículas ─────────────────────────
  var NP = 420;
  var pPos = new Float32Array(NP * 3), pCol = new Float32Array(NP * 3), pVel = new Float32Array(NP * 3), pLife = new Float32Array(NP);
  var pGeo = new THREE.BufferGeometry();
  pGeo.setAttribute('position', new THREE.BufferAttribute(pPos, 3));
  pGeo.setAttribute('color', new THREE.BufferAttribute(pCol, 3));
  var pPts = new THREE.Points(pGeo, new THREE.PointsMaterial({ size: 0.28, map: dotTex, vertexColors: true, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
  pPts.frustumCulled = false;
  scene.add(pPts);
  var pHead = 0;
  var tmpC = new THREE.Color();
  function emit(x, y, z, color, n, spd, life) {
    tmpC.setHex(color).convertSRGBToLinear();
    for (var i = 0; i < n; i++) {
      var k = pHead; pHead = (pHead + 1) % NP;
      pPos[k * 3] = x; pPos[k * 3 + 1] = y; pPos[k * 3 + 2] = z;
      pVel[k * 3] = rnd(-1, 1) * spd; pVel[k * 3 + 1] = rnd(-1, 1) * spd; pVel[k * 3 + 2] = rnd(-1, 1) * spd;
      pCol[k * 3] = tmpC.r; pCol[k * 3 + 1] = tmpC.g; pCol[k * 3 + 2] = tmpC.b;
      pLife[k] = (life || 0.6) * rnd(0.7, 1.15);
    }
  }
  function updateParticles(dt, v) {
    for (var i = 0; i < NP; i++) {
      if (pLife[i] <= 0) { pPos[i * 3 + 1] = -999; continue; }
      pLife[i] -= dt;
      pPos[i * 3] += pVel[i * 3] * dt;
      pPos[i * 3 + 1] += pVel[i * 3 + 1] * dt;
      pPos[i * 3 + 2] += (pVel[i * 3 + 2] + v) * dt;
      var f = 1 - dt * 2.2 * (pLife[i] < 0.35 ? 1 : 0.15);
      pCol[i * 3] *= f; pCol[i * 3 + 1] *= f; pCol[i * 3 + 2] *= f;
    }
    pGeo.attributes.position.needsUpdate = true;
    pGeo.attributes.color.needsUpdate = true;
  }
  for (var q = 0; q < NP; q++) pPos[q * 3 + 1] = -999;

  // Destellos / explosiones (sprites)
  var booms = [];
  for (var bi = 0; bi < 18; bi++) {
    var bs = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.fire, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
    bs.visible = false; scene.add(bs); booms.push({ s: bs, life: 0, max: 1, s0: 1, s1: 2 });
  }
  var boomHead = 0;
  function boom(x, y, z, size, tex, life) {
    var b = booms[boomHead]; boomHead = (boomHead + 1) % booms.length;
    b.s.material.map = tex || TX.fire; b.s.position.set(x, y, z); b.s.visible = true;
    b.life = b.max = life || 0.45; b.s0 = size * 0.4; b.s1 = size;
  }
  function updateBooms(dt, v) {
    for (var i = 0; i < booms.length; i++) {
      var b = booms[i]; if (b.life <= 0) continue;
      b.life -= dt; b.s.position.z += v * dt;
      var k = 1 - b.life / b.max;
      var sc = lerp(b.s0, b.s1, 1 - Math.pow(1 - k, 3));
      b.s.scale.set(sc, sc, 1); b.s.material.opacity = 1 - k;
      if (b.life <= 0) b.s.visible = false;
    }
  }

  // Clima de estación (pétalos, polen, hojas, nieve)
  var NW = 320, wPos = new Float32Array(NW * 3), wCol = new Float32Array(NW * 3), wPh = new Float32Array(NW);
  var wGeo = new THREE.BufferGeometry();
  for (var wi = 0; wi < NW; wi++) { wPos[wi * 3] = rnd(-34, 34); wPos[wi * 3 + 1] = rnd(-12, 18); wPos[wi * 3 + 2] = rnd(-110, 10); wPh[wi] = Math.random() * 6.28; }
  wGeo.setAttribute('position', new THREE.BufferAttribute(wPos, 3));
  wGeo.setAttribute('color', new THREE.BufferAttribute(wCol, 3));
  var wMat = new THREE.PointsMaterial({ size: 0.3, map: dotTex, vertexColors: true, transparent: true, depthWrite: false, opacity: 0.95 });
  var weather = new THREE.Points(wGeo, wMat);
  weather.frustumCulled = false;
  scene.add(weather);
  var weatherSeason = -1;
  function weatherColors(si) {
    weatherSeason = si;
    var fx = SEASONS[si].fx;
    for (var i = 0; i < NW; i++) {
      var on = (i / NW) < fx.n / 1.4;
      tmpC.setHex(pick(fx.colors)).convertSRGBToLinear();
      wCol[i * 3] = on ? tmpC.r : 0; wCol[i * 3 + 1] = on ? tmpC.g : 0; wCol[i * 3 + 2] = on ? tmpC.b : 0;
      if (!on) wPos[i * 3 + 1] = -999;
    }
    wMat.size = fx.size;
    wGeo.attributes.color.needsUpdate = true;
  }
  function updateWeather(dt, v) {
    var fx = SEASONS[weatherSeason].fx, on = fx.n / 1.4;
    for (var i = 0; i < NW; i++) {
      if ((i / NW) >= on) continue;
      wPh[i] += dt * fx.sway;
      wPos[i * 3] += Math.sin(wPh[i]) * dt * 0.9;
      wPos[i * 3 + 1] -= fx.fall * dt * (0.6 + (i % 5) * 0.12);
      wPos[i * 3 + 2] += v * dt;
      if (wPos[i * 3 + 2] > 1 || wPos[i * 3 + 1] < -14) {
        wPos[i * 3] = camera.position.x + rnd(-34, 34); wPos[i * 3 + 1] = rnd(-6, 20); wPos[i * 3 + 2] = rnd(-120, -40);
      }
    }
    wGeo.attributes.position.needsUpdate = true;
  }

  // Líneas de velocidad
  var NS = 90, sPos = new Float32Array(NS * 3);
  var sGeo = new THREE.BufferGeometry();
  for (var si = 0; si < NS; si++) { sPos[si * 3] = rnd(-16, 16); sPos[si * 3 + 1] = rnd(-8, 12); sPos[si * 3 + 2] = rnd(-120, 10); }
  sGeo.setAttribute('position', new THREE.BufferAttribute(sPos, 3));
  var speedLines = new THREE.Points(sGeo, new THREE.PointsMaterial({ color: 0xffffff, map: dotTex, size: 0.14, transparent: true, opacity: 0, depthWrite: false }));
  speedLines.frustumCulled = false;
  scene.add(speedLines);

  // ───────────────────────── modelos ─────────────────────────
  var models = {};
  var loader = new THREE.GLTFLoader();
  function loadAll(done) {
    var n = 0, total = FILES.length;
    FILES.forEach(function (k) {
      loader.load('models/' + k + '.glb', function (g) {
        g.scene.updateMatrixWorld(true);
        var box = new THREE.Box3().setFromObject(g.scene);
        var size = new THREE.Vector3(); box.getSize(size);
        var ctr = new THREE.Vector3(); box.getCenter(ctr);
        models[k] = { scene: g.scene, anims: g.animations || [], size: size, center: ctr, min: box.min.clone() };
        step();
      }, undefined, function () { step(); });
    });
    function step() {
      n++;
      post({ t: 'loading', p: n / total });
      if (n === total) done();
    }
  }

  // Clona un modelo y lo encaja: size = tamaño en la dimensión `by` ('max' | 'h' | 'w'); base = apoyado en y=0.
  function fit(key, size, opt) {
    opt = opt || {};
    var m = models[key], root = new THREE.Group();
    if (!m) {
      var f = new THREE.Mesh(G.puff, new THREE.MeshLambertMaterial({ color: 0xdc2626, flatShading: true }));
      f.scale.setScalar(size * 0.45); if (opt.base) f.position.y = size * 0.45; root.add(f);
      return root;
    }
    var inst = THREE.SkeletonUtils.clone(m.scene);
    var dim = opt.by === 'h' ? m.size.y : opt.by === 'w' ? m.size.x : Math.max(m.size.x, m.size.y, m.size.z);
    var s = size / (dim || 1);
    inst.scale.setScalar(s);
    inst.position.set(-m.center.x * s, -(opt.base ? m.min.y : m.center.y) * s, -m.center.z * s);
    root.add(inst);
    root.userData.inst = inst; root.userData.key = key;
    return root;
  }
  function mixerFor(root, prefs) {
    var m = models[root.userData.key];
    if (!m || !m.anims.length || !root.userData.inst) return null;
    var mx = new THREE.AnimationMixer(root.userData.inst);
    var clip = null;
    (prefs || ['fly', 'buzz', 'idle']).some(function (n) { clip = m.anims.filter(function (a) { return a.name === n; })[0]; return !!clip; });
    clip = clip || m.anims[0];
    var a = mx.clipAction(clip); a.play(); a.time = Math.random() * clip.duration;
    mx.userData = { anims: m.anims, current: a };
    return mx;
  }
  function playOnce(mx, name, back) {
    if (!mx) return;
    var clip = mx.userData.anims.filter(function (a) { return a.name === name; })[0];
    if (!clip) return;
    var a = mx.clipAction(clip); a.reset(); a.setLoop(THREE.LoopOnce, 1); a.clampWhenFinished = false; a.play();
    mx.userData.current.crossFadeTo(a, 0.15, false);
    setTimeout(function () { try { a.crossFadeTo(mx.userData.current.reset().play(), 0.25, false); } catch (e) { /* */ } }, (back || 0.8) * 1000);
  }
  // Aleteo mezclado en CPU: los morph targets por textura se rompen en GPUs móviles con mallas grandes
  // (la malla del dragón supera el ancho máximo de textura y las alas se separan de la membrana).
  function morphsOf(root) {
    var out = [];
    root.traverse(function (o) {
      var ma = o.isMesh && o.geometry.morphAttributes;
      if (!ma || !ma.position || ma.position.length < 2) return;
      var src = o.geometry, g = src.clone();
      g.morphAttributes = {};
      var dp = [ma.position[0].array, ma.position[1].array], dn = ma.normal ? [ma.normal[0].array, ma.normal[1].array] : null;
      var lo = -1, hi = -1;
      for (var j = 0; j < dp[0].length; j++) if (dp[0][j] !== 0 || dp[1][j] !== 0) { if (lo < 0) lo = j; hi = j; }
      if (lo < 0) return;
      lo -= lo % 3; hi += 3 - hi % 3;
      o.geometry = g;
      o.morphTargetInfluences = undefined; o.morphTargetDictionary = undefined;
      o.frustumCulled = false;
      var nor = g.attributes.normal;
      out.push({ geo: g, pos: g.attributes.position, nor: dn && nor ? nor : null, p0: src.attributes.position.array, n0: nor ? src.attributes.normal.array : null, dp: dp, dn: dn, lo: lo, hi: hi, w: -1 });
    });
    return out;
  }
  function blendInto(attr, base, a, b, wa, wb, lo, hi) {
    var o = attr.array;
    for (var j = lo; j < hi; j++) o[j] = base[j] + a[j] * wa + b[j] * wb;
    attr.updateRange.offset = lo; attr.updateRange.count = hi - lo;
    attr.needsUpdate = true;
  }
  function setFlap(list, s, amt) {
    var up = 0.5 + 0.5 * s * amt, dn = 1 - up;
    for (var i = 0; i < list.length; i++) {
      var m = list[i];
      if (Math.abs(m.w - up) < 0.002) continue;
      m.w = up;
      blendInto(m.pos, m.p0, m.dp[0], m.dp[1], up, dn, m.lo, m.hi);
      if (m.nor) blendInto(m.nor, m.n0, m.dn[0], m.dn[1], up, dn, m.lo, m.hi);
    }
  }
  // Lambert en vez de PBR para la vegetación: cientos de instancias por tramo, mucho más barato en móviles.
  var lambertCache = {};
  function lambertOf(mat) {
    if (!mat.isMeshStandardMaterial) return mat;
    if (lambertCache[mat.uuid]) return lambertCache[mat.uuid];
    var l = new THREE.MeshLambertMaterial({
      color: mat.color, map: mat.map, vertexColors: mat.vertexColors, transparent: mat.transparent, opacity: mat.opacity,
      alphaTest: mat.alphaTest, side: mat.side, emissive: mat.emissive, emissiveMap: mat.emissiveMap
    });
    lambertCache[mat.uuid] = l;
    return l;
  }
  // Une las piezas de un modelo sin texturas en una sola geometría con color por vértice: 1 draw call por árbol en vez de 3-4.
  var vcMat = new THREE.MeshLambertMaterial({ vertexColors: true });
  function mergeParts(parts) {
    var chunksP = [], chunksN = [], chunksC = [], total = 0;
    var vp = new THREE.Vector3(), nm = new THREE.Matrix3();
    parts.forEach(function (p) {
      // Lectura vía fromBufferAttribute: los modelos vienen cuantizados (KHR_mesh_quantization, enteros normalizados).
      var src = p.geo, idx = src.index, pa = src.attributes.position, na = src.attributes.normal;
      var n = idx ? idx.count : pa.count, P3 = new Float32Array(n * 3), N3 = new Float32Array(n * 3), C3 = new Float32Array(n * 3), col3 = p.mat.color;
      nm.getNormalMatrix(p.m);
      for (var i = 0; i < n; i++) {
        var k = idx ? idx.getX(i) : i;
        vp.fromBufferAttribute(pa, k).applyMatrix4(p.m); P3[i * 3] = vp.x; P3[i * 3 + 1] = vp.y; P3[i * 3 + 2] = vp.z;
        if (na) { vp.fromBufferAttribute(na, k).applyMatrix3(nm).normalize(); N3[i * 3] = vp.x; N3[i * 3 + 1] = vp.y; N3[i * 3 + 2] = vp.z; }
        C3[i * 3] = col3.r; C3[i * 3 + 1] = col3.g; C3[i * 3 + 2] = col3.b;
      }
      chunksP.push(P3); chunksN.push(N3); chunksC.push(C3);
      total += n * 3;
    });
    function cat(list) { var a = new Float32Array(total), o = 0; list.forEach(function (x) { a.set(x, o); o += x.length; }); return a; }
    var geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(cat(chunksP), 3));
    geo.setAttribute('normal', new THREE.BufferAttribute(cat(chunksN), 3));
    geo.setAttribute('color', new THREE.BufferAttribute(cat(chunksC), 3));
    return { geo: geo, mat: vcMat, m: new THREE.Matrix4() };
  }
  // Partes de un modelo para InstancedMesh (altura 1, base en y=0)
  var partsCache = {};
  function partsOf(key) {
    if (partsCache[key]) return partsCache[key];
    var m = models[key], out = [];
    if (m) {
      var h = m.size.y || 1;
      var N = new THREE.Matrix4().makeScale(1 / h, 1 / h, 1 / h).multiply(new THREE.Matrix4().makeTranslation(-m.center.x, -m.min.y, -m.center.z));
      m.scene.traverse(function (o) { if (o.isMesh) out.push({ geo: o.geometry, mat: lambertOf(o.material), m: N.clone().multiply(o.matrixWorld) }); });
      if (out.length > 1 && out.every(function (p) { return !p.mat.map && !p.mat.transparent && !p.mat.vertexColors && p.geo.attributes.normal; })) out = [mergeParts(out)];
    }
    partsCache[key] = out;
    return out;
  }

  // ───────────────────────── terreno: valle con montañas boscosas y río ─────────────────────────
  var CH_LEN = 140, CH_W = 560, NXT = 56, NZT = 18, NCH = 6, BEHIND = 190;
  var BIN_X = [-CH_W / 2, -45, 45, CH_W / 2];
  function riverX(s) { return Math.sin(s * 0.0065) * 26 + Math.sin(s * 0.017) * 7; }
  function terrainH(x, s) {
    var ax = Math.abs(x);
    var side = smooth(18, 120, ax);
    var hills = (fbm(x * 0.018, s * 0.018) - 0.45) * 16;
    var peaks = Math.pow(fbm(x * 0.008 + 11.3, s * 0.008), 1.45) * 150 * side;
    var h = -48 + hills + peaks;
    var d = Math.abs(x - riverX(s));
    var carve = smooth(13, 5, d) * (1 - side);
    return lerp(h, -51, carve);
  }
  var cA = new THREE.Color(), cB = new THREE.Color();
  var seasonCols = SEASONS.map(function (s) {
    return { grass: col(s.grass), forest: col(s.forest), rock: col(s.rock), snow: col(s.snow), water: col(s.water) };
  });
  function terrainColor(h, slope, x, s, si, out) {
    var se = SEASONS[si], c = seasonCols[si];
    out.copy(c.grass).lerp(c.forest, smooth(-46, -30, h) * 0.85 + fbm(x * 0.05, s * 0.05) * 0.2);
    out.lerp(c.rock, smooth(se.treeLine - 3, se.treeLine + 6, h + slope * 1.5));
    out.lerp(c.snow, smooth(se.snowLine - 2, se.snowLine + 4, h + (fbm(x * 0.08, s * 0.08) - 0.5) * 6));
    if (h < -50.5) out.copy(c.water);
    var j = 0.93 + hash(Math.round(x * 3), Math.round(s * 3)) * 0.12;
    out.r *= j; out.g *= j; out.b *= j;
    return out;
  }
  var chunks = [], chunkJobs = [];
  function makeChunk(i) {
    var geo = new THREE.PlaneGeometry(CH_W, CH_LEN, NXT, NZT);
    geo.rotateX(-Math.PI / 2);
    geo.translate(0, 0, -CH_LEN / 2);
    geo.setAttribute('color', new THREE.BufferAttribute(new Float32Array(geo.attributes.position.count * 3), 3));
    var mesh = new THREE.Mesh(geo, M.terrain);
    var g = new THREE.Group(); g.add(mesh);
    var bins = [0, 1, 2].map(function () { var b = new THREE.Group(); g.add(b); return b; });
    scene.add(g);
    var ch = { g: g, geo: geo, bins: bins, s0: -BEHIND + i * CH_LEN, pool: {}, season: -1, job: null };
    chunks.push(ch);
    return ch;
  }
  var mtx = new THREE.Matrix4(), mtx2 = new THREE.Matrix4(), qt = new THREE.Quaternion(), v3 = new THREE.Vector3(), sc3 = new THREE.Vector3(), yAxis = new THREE.Vector3(0, 1, 0);
  // Un tramo se reconstruye por pasos (filas de terreno, tandas de árboles, instancias) para no congelar ningún fotograma.
  function buildChunk(ch, si) {
    ch.season = si;
    ch.job = { row: 0, k: 0, n: Math.round(230 * Q.trees), lists: {}, step: 0 };
    ch.g.visible = false;
    if (chunkJobs.indexOf(ch) < 0) chunkJobs.push(ch);
  }
  function buildChunkNow(ch, si) {
    buildChunk(ch, si);
    while (!chunkStep(ch)) { /* */ }
    chunkJobs.splice(chunkJobs.indexOf(ch), 1);
  }
  function runChunkJobs(budgetMs) {
    var t0 = performance.now();
    while (chunkJobs.length && performance.now() - t0 < budgetMs) {
      if (chunkStep(chunkJobs[0])) chunkJobs.shift();
    }
  }
  function chunkStep(ch) {
    var j = ch.job, si = ch.season, se = SEASONS[si];
    if (j.step === 0) {
      var pos = ch.geo.attributes.position, colA = ch.geo.attributes.color;
      var i0 = j.row * (NXT + 1), i1 = Math.min(pos.count, i0 + 3 * (NXT + 1));
      for (var i = i0; i < i1; i++) {
        var x = pos.getX(i), z = pos.getZ(i), s = ch.s0 - z;
        var h = terrainH(x, s);
        var slope = Math.abs(terrainH(x + 3, s) - h) + Math.abs(terrainH(x, s + 3) - h);
        pos.setY(i, h);
        terrainColor(h, slope, x, s, si, cA);
        colA.setXYZ(i, cA.r, cA.g, cA.b);
      }
      j.row += 3;
      if (i1 >= pos.count) {
        pos.needsUpdate = true; colA.needsUpdate = true;
        ch.geo.computeVertexNormals();
        ch.geo.computeBoundingSphere();
        j.step = 1;
      }
      return false;
    }
    if (j.step === 1) {
      for (var end = Math.min(j.n, j.k + 40); j.k < end; j.k++) {
        var tx = rnd(-CH_W / 2 + 8, CH_W / 2 - 8), tz = -rnd(0, CH_LEN), ts = ch.s0 - tz;
        var th = terrainH(tx, ts);
        if (th > se.treeLine + 2 || th < -50.3) continue;
        var sl = Math.abs(terrainH(tx + 2, ts) - th) + Math.abs(terrainH(tx, ts + 2) - th);
        if (sl > 3.6) continue;
        var tdef = wpick(se.trees), hgt = rnd(tdef[2][0], tdef[2][1]) * (Math.abs(tx) > 60 ? 1.6 : 1.15);
        qt.setFromAxisAngle(yAxis, Math.random() * 6.28);
        mtx.compose(v3.set(tx, th - 0.4, tz), qt, sc3.set(hgt, hgt, hgt));
        var lk = tdef[0] + '|' + (tx < BIN_X[1] ? 0 : tx <= BIN_X[2] ? 1 : 2);
        (j.lists[lk] = j.lists[lk] || []).push(mtx.clone());
      }
      if (j.k >= j.n) j.step = 2;
      return false;
    }
    Object.keys(ch.pool).forEach(function (id) { ch.pool[id].visible = false; });
    Object.keys(j.lists).forEach(function (lk) {
      var list = j.lists[lk], key = lk.split('|')[0], b = +lk.split('|')[1];
      partsOf(key).forEach(function (part, pi) {
        var id = lk + '#' + pi, im = ch.pool[id];
        if (!im || im.instanceMatrix.count < list.length) {
          if (im) { ch.bins[b].remove(im); im.dispose(); }
          im = ch.pool[id] = new THREE.InstancedMesh(part.geo, part.mat, Math.ceil(list.length * 1.3) + 4);
          im.frustumCulled = false;
          ch.bins[b].add(im);
        }
        for (var n = 0; n < list.length; n++) im.setMatrixAt(n, mtx2.multiplyMatrices(list[n], part.m));
        im.count = list.length;
        im.instanceMatrix.needsUpdate = true;
        im.visible = true;
      });
    });
    ch.job = null;
    return true;
  }
  function updateTerrain() {
    var maxS = -Infinity, i;
    for (i = 0; i < chunks.length; i++) maxS = Math.max(maxS, chunks[i].s0);
    for (i = 0; i < chunks.length; i++) {
      var ch = chunks[i];
      if (ch.s0 + CH_LEN < W.s - BEHIND) { ch.s0 = maxS + CH_LEN; maxS = ch.s0; buildChunk(ch, S.season); }
      ch.g.position.z = W.s - ch.s0;
      ch.g.visible = !ch.job;
    }
    runChunkJobs(chunkJobs.length > 1 ? 6 : 3);
  }
  // Árboles por franjas (izquierda / centro / derecha): solo se dibujan las que entran en cámara y antes de la niebla total.
  var frustum = new THREE.Frustum(), projM = new THREE.Matrix4(), binBox = new THREE.Box3();
  function cullTerrain() {
    camera.updateMatrixWorld();
    frustum.setFromProjectionMatrix(projM.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse));
    var far = camera.position.z - scene.fog.far - 20;
    for (var i = 0; i < chunks.length; i++) {
      var ch = chunks[i], z = ch.g.position.z;
      for (var b = 0; b < 3; b++) {
        var x0 = BIN_X[b], x1 = BIN_X[b + 1];
        binBox.min.set(x0, -60, z - CH_LEN); binBox.max.set(x1, 150, z);
        ch.bins[b].visible = z > far && frustum.intersectsBox(binBox);
      }
    }
  }

  // Nubes del cielo: un solo InstancedMesh de billboards (atlas 2×2) ordenado de lejos a cerca; antes eran 64 draw calls.
  var cloudAtlas = (function () {
    var c = document.createElement('canvas'); c.width = 1024; c.height = 512;
    var x = c.getContext('2d');
    cloudTexs.forEach(function (t, i) { x.drawImage(t.image, (i % 2) * 512, Math.floor(i / 2) * 256); });
    var t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
  })();
  var NCL = 64;
  var cloudU = THREE.UniformsUtils.merge([THREE.UniformsLib.fog, { map: { value: null }, color: { value: new THREE.Color(1, 1, 1) }, opacity: { value: 0.95 } }]);
  cloudU.map.value = cloudAtlas;
  var cloudMat = new THREE.ShaderMaterial({
    uniforms: cloudU, transparent: true, depthWrite: false, fog: true,
    vertexShader: [
      'attribute vec4 iA; attribute float iT; varying vec2 vUv; varying float vFogDepth;',
      'void main(){',
      ' vec4 mv = modelViewMatrix * vec4(iA.xyz, 1.0);',
      ' mv.xy += position.xy * vec2(iA.w, iA.w * 0.5);',
      ' vUv = (uv + vec2(mod(iT, 2.0), 1.0 - floor(iT / 2.0))) * 0.5;',
      ' vFogDepth = -mv.z;',
      ' gl_Position = projectionMatrix * mv;',
      '}'
    ].join('\n'),
    fragmentShader: [
      'uniform sampler2D map; uniform vec3 color; uniform float opacity; uniform vec3 fogColor; uniform float fogNear; uniform float fogFar;',
      'varying vec2 vUv; varying float vFogDepth;',
      'void main(){',
      ' vec4 t = texture2D(map, vUv);',
      ' gl_FragColor = linearToOutputTexel(vec4(color * t.rgb, t.a * opacity));',
      ' gl_FragColor.rgb = mix(gl_FragColor.rgb, fogColor, smoothstep(fogNear, fogFar, vFogDepth));',
      '}'
    ].join('\n')
  });
  var cloudGeo = new THREE.InstancedBufferGeometry();
  var cq = new THREE.PlaneGeometry(1, 1);
  cloudGeo.setIndex(cq.index); cloudGeo.setAttribute('position', cq.attributes.position); cloudGeo.setAttribute('uv', cq.attributes.uv);
  var cloudA = new THREE.InstancedBufferAttribute(new Float32Array(NCL * 4), 4), cloudT = new THREE.InstancedBufferAttribute(new Float32Array(NCL), 1);
  cloudA.setUsage(THREE.DynamicDrawUsage); cloudT.setUsage(THREE.DynamicDrawUsage);
  cloudGeo.setAttribute('iA', cloudA); cloudGeo.setAttribute('iT', cloudT);
  cloudGeo.instanceCount = NCL;
  var cloudMesh = new THREE.Mesh(cloudGeo, cloudMat);
  cloudMesh.frustumCulled = false; cloudMesh.renderOrder = -1;
  scene.add(cloudMesh);
  var skyClouds = [];
  function placeSkyCloud(c, z) {
    if (c.layer === 0) { c.w = rnd(50, 120); c.x = rnd(12, 260) * (Math.random() < 0.5 ? -1 : 1); c.y = rnd(-34, -16); }
    else if (c.layer === 1) { c.w = rnd(40, 95); c.x = (Math.random() < 0.5 ? -1 : 1) * rnd(26, 200); c.y = rnd(5, 28); }
    else { c.w = rnd(90, 200); c.x = rnd(-400, 400); c.y = rnd(55, 140); }
    c.z = z;
  }
  for (var ci = 0; ci < NCL; ci++) {
    var cl = { layer: ci < 20 ? 0 : ci < 52 ? 1 : 2, tile: ci % 4, x: 0, y: 0, z: 0, w: 1, d: 0 };
    placeSkyCloud(cl, rnd(-760, 20));
    skyClouds.push(cl);
  }
  function byDepth(a, b) { return b.d - a.d; }
  function updateSkyClouds(dt, v) {
    var cp = camera.position;
    for (var i = 0; i < NCL; i++) {
      var c = skyClouds[i];
      c.z += v * dt * (c.layer === 2 ? 0.35 : 1) + dt * 0.6;
      if (c.z > 60) placeSkyCloud(c, rnd(-800, -700));
      c.d = (c.x - cp.x) * (c.x - cp.x) + (c.y - cp.y) * (c.y - cp.y) + (c.z - cp.z) * (c.z - cp.z);
    }
    var list = skyClouds.slice().sort(byDepth), a = cloudA.array, t = cloudT.array;
    for (var j = 0; j < NCL; j++) {
      var q = list[j];
      a[j * 4] = q.x; a[j * 4 + 1] = q.y; a[j * 4 + 2] = q.z; a[j * 4 + 3] = q.w; t[j] = q.tile;
    }
    cloudA.needsUpdate = true; cloudT.needsUpdate = true;
  }

  // ───────────────────────── ciclo de día y estaciones ─────────────────────────
  var todC = { top: new THREE.Color(), hor: new THREE.Color(), bot: new THREE.Color(), sun: new THREE.Color(), light: new THREE.Color(), hs: new THREE.Color(), hg: new THREE.Color(), cloud: new THREE.Color() };
  var todV = { li: 1, hi: 1, stars: 0, moon: 0, elev: 0.4 };
  function sampleTod(t) {
    t = ((t % 1) + 1) % 1;
    var a = TOD[0], b = TOD[1];
    for (var i = 0; i < TOD.length - 1; i++) if (t >= TOD[i].t && t <= TOD[i + 1].t) { a = TOD[i]; b = TOD[i + 1]; break; }
    var k = smooth(0, 1, (t - a.t) / Math.max(1e-4, b.t - a.t));
    Object.keys(todC).forEach(function (n) { todC[n].setHex(a[n]).lerp(cA.setHex(b[n]), k); });
    Object.keys(todV).forEach(function (n) { todV[n] = lerp(a[n], b[n], k); });
  }
  var fogLin = new THREE.Color();
  function applyTod(dt) {
    var t = S.todFixed !== null ? S.todFixed : S.tod;
    sampleTod(t);
    skyU.top.value.copy(todC.top); skyU.hor.value.copy(todC.hor); skyU.bot.value.copy(todC.bot);
    skyU.sunCol.value.copy(todC.sun);
    skyU.sunI.value = smooth(-0.12, 0.05, todV.elev);
    skyU.sunDir.value.set(-0.38, todV.elev, -1).normalize();
    skyU.moonI.value = todV.moon;
    fogLin.copy(todC.hor).lerp(cB.copy(todC.top), 0.12).convertSRGBToLinear();
    scene.fog.color.copy(fogLin);
    sunLight.color.copy(todC.light).convertSRGBToLinear(); sunLight.intensity = todV.li;
    hemi.color.copy(todC.hs).convertSRGBToLinear(); hemi.groundColor.copy(todC.hg).convertSRGBToLinear(); hemi.intensity = todV.hi;
    starsMat.opacity = todV.stars;
    cloudU.color.value.copy(todC.cloud).convertSRGBToLinear(); cloudU.opacity.value = 0.95 - todV.stars * 0.5;
    M.cloud.emissive.copy(todC.cloud).multiplyScalar(0.14).convertSRGBToLinear();
    // estrella fugaz
    shootS.next -= dt;
    if (todV.stars > 0.7 && shootS.next <= 0 && shootS.t <= 0) {
      shootS.t = 0.9; shootS.next = rnd(5, 11);
      shootS.x = rnd(-300, 200); shootS.y = rnd(160, 320); shootS.vx = rnd(260, 360); shootS.vy = -rnd(80, 150);
    }
    if (shootS.t > 0) {
      shootS.t -= dt; shootS.x += shootS.vx * dt; shootS.y += shootS.vy * dt;
      shoot.position.set(camera.position.x + shootS.x, camera.position.y + shootS.y, camera.position.z - 600);
      shoot.material.rotation = Math.atan2(shootS.vy, shootS.vx);
      shoot.material.opacity = Math.sin(clamp(shootS.t / 0.9, 0, 1) * Math.PI);
    } else shoot.material.opacity = 0;
  }
  function todName(t) {
    t = ((t % 1) + 1) % 1;
    return t < 0.38 ? 'Día' : t < 0.55 ? 'Atardecer' : t < 0.92 ? 'Noche' : 'Amanecer';
  }
  function isNight() { var t = ((S.tod % 1) + 1) % 1; return t > 0.56 && t < 0.93; }

  // ───────────────────────── dragón ─────────────────────────
  var dragon = { pivot: new THREE.Group(), body: new THREE.Group(), morphs: [], ph: 0, amt: 1, glide: 0, aura: null, shield: null };
  dragon.pivot.add(dragon.body);
  scene.add(dragon.pivot);
  dragon.shield = new THREE.Mesh(new THREE.SphereGeometry(1.9, 24, 16), new THREE.MeshBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.2, depthWrite: false, blending: THREE.AdditiveBlending }));
  dragon.shield.visible = false; dragon.pivot.add(dragon.shield);
  dragon.aura = new THREE.Sprite(new THREE.SpriteMaterial({ map: softTexture('rgba(167,139,250,.9)', 'rgba(167,139,250,0)'), transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending }));
  dragon.aura.scale.set(6, 6, 1); dragon.pivot.add(dragon.aura);

  function buildDragon() {
    var d = fit('dragon_fly', 4.6, { by: 'w' });
    d.rotation.y = Math.PI;      // el modelo mira a +Z; el vuelo va hacia -Z
    dragon.body.add(d);
    dragon.morphs = morphsOf(d);
  }
  function applyLevel() {
    dragon.pivot.scale.setScalar(0.92 + 0.04 * (S.level - 1));
    dragon.aura.material.opacity = S.level >= 4 ? 0.22 + 0.06 * (S.level - 4) : 0;
    S.maxHearts = 3 + (S.level >= 3 ? 1 : 0) + (S.level >= 5 ? 1 : 0);
    S.fireMax = 2 + (S.level >= 3 ? 1 : 0) + (S.level >= 5 ? 1 : 0);
  }

  // ───────────────────────── objetos del mundo ─────────────────────────
  var world = [], shots = [];
  function add(o) { scene.add(o.g); world.push(o); return o; }
  function remove(o) {
    scene.remove(o.g);
    if (o.geos) o.geos.forEach(function (g) { g.dispose(); });
    if (o.morphs) o.morphs.forEach(function (m) { m.geo.dispose(); });
    var i = world.indexOf(o); if (i >= 0) world.splice(i, 1);
  }

  function spawnCoin(x, y, z) {
    var m = new THREE.Mesh(G.coin, coinMats);
    m.position.set(x, y, z);
    return add({ g: m, type: 'coin' });
  }
  function spawnGem(x, y, z, ruby) {
    var g = new THREE.Group();
    var gm = fit(ruby ? 'gem_ruby' : 'gem', 1.25); g.add(gm);
    var h = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.halo, color: ruby ? 0xfb7185 : 0x67e8f9, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0.7 }));
    h.scale.set(2.6, 2.6, 1); g.add(h);
    g.position.set(x, y, z);
    return add({ g: g, type: 'gem', ruby: !!ruby, spin: gm });
  }
  function spawnChest(x, y, z) {
    var g = new THREE.Group();
    var c = fit('chest', 2.0); g.add(c);
    var h = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.halo, color: 0xfde68a, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: 0.8 }));
    h.scale.set(4.4, 4.4, 1); g.add(h);
    g.position.set(x, y, z);
    return add({ g: g, type: 'chest', spin: c });
  }

  // Nube cúmulo sólida (obstáculo): base plana, centro alto
  function spawnCumulus(x, y, z, w, dark) {
    var g = new THREE.Group(), n = 9 + ((w * 2) | 0);
    for (var i = 0; i < n; i++) {
      var f = (i / (n - 1)) * 2 - 1, mid = 1 - Math.abs(f);
      var r = w * rnd(0.32, 0.46) * (0.55 + mid * 0.65);
      var m = new THREE.Mesh(G.puff, dark ? M.cloudDark : M.cloud);
      m.position.set(f * w + rnd(-0.2, 0.2) * w * 0.3, r * rnd(0.35, 0.75) * (0.5 + mid), rnd(-0.55, 0.55) * w * 0.55);
      m.scale.set(r, r * 0.86, r);
      g.add(m);
    }
    var base = new THREE.Mesh(G.puff, dark ? M.cloudDark : M.cloud);
    base.scale.set(w * 1.05, w * 0.2, w * 0.55); base.position.y = w * 0.05; g.add(base);
    g.position.set(x, y - w * 0.3, z);
    return add({ g: g, type: 'ell', cols: [{ x: 0, y: w * 0.32, z: 0, rx: w * 1.12, ry: w * 0.45, rz: w * 0.6 }], bob: Math.random() * 6 });
  }

  function decoKey(si) { return SEASONS[si].deco; }
  function treeKey(si) { return wpick(SEASONS[si].trees)[0]; }
  function rockGeo(R, H, segs, colorTop, colorBot, jit) {
    var g = new THREE.ConeGeometry(R, H, segs, 4);
    var p = g.attributes.position, c = new Float32Array(p.count * 3), a = new THREE.Color(), b = new THREE.Color(colorTop), d = new THREE.Color(colorBot);
    for (var i = 0; i < p.count; i++) {
      var y = p.getY(i), k = (y + H / 2) / H;
      if (k < 0.98) { var j = 1 + (hash(p.getX(i) * 7.1, p.getZ(i) * 3.3 + y) - 0.5) * jit; p.setX(i, p.getX(i) * j); p.setZ(i, p.getZ(i) * j); p.setY(i, y + (hash(y, p.getX(i)) - 0.5) * H * 0.05); }
      a.copy(d).lerp(b, k).convertSRGBToLinear();
      c[i * 3] = a.r; c[i * 3 + 1] = a.g; c[i * 3 + 2] = a.b;
    }
    g.setAttribute('color', new THREE.BufferAttribute(c, 3));
    g.computeVertexNormals();
    return g;
  }
  function spawnIsland(x, y, z, R, opts) {
    opts = opts || {};
    var si = S.season, g = new THREE.Group();
    var rg = rockGeo(R, R * 1.7, 9, 0x8a6f55, 0x4b4458, 0.28);
    rg.rotateX(Math.PI);
    var rock = new THREE.Mesh(rg, M.rock); rock.position.y = -R * 0.85; g.add(rock);
    var top = new THREE.Mesh(new THREE.CylinderGeometry(R * 1.06, R * 0.98, R * 0.26, 9), M.grass[si]);
    top.position.y = R * 0.0; g.add(top);
    var nt = opts.bare ? 0 : 2 + ((Math.random() * 3) | 0);
    for (var i = 0; i < nt; i++) {
      var a = rnd(0, 6.28), rr = rnd(0.15, 0.7) * R;
      var t = fit(treeKey(si), R * rnd(0.75, 1.15), { by: 'h', base: true });
      t.position.set(Math.cos(a) * rr, R * 0.12, Math.sin(a) * rr); t.rotation.y = rnd(0, 6); g.add(t);
    }
    if (!opts.bare && Math.random() < 0.7) {
      var dk = decoKey(si), dsz = dk === 'snowman' ? R * 0.55 : dk === 'boulder' ? R * 0.4 : R * 0.32;
      var d = fit(dk, dsz, { by: 'h', base: true }); d.position.set(rnd(-0.5, 0.5) * R, R * 0.12, rnd(-0.5, 0.5) * R); d.rotation.y = rnd(-1, 1); g.add(d);
    }
    g.rotation.y = rnd(0, 6);
    g.position.set(x, y, z);
    return add({ g: g, type: 'ell', geos: [rg, top.geometry], bob: Math.random() * 6,
      cols: [{ x: 0, y: -R * 0.45, z: 0, rx: R * 0.95, ry: R * 0.75, rz: R * 0.95 }, { x: 0, y: R * 0.55, z: 0, rx: R * 0.7, ry: R * 0.55, rz: R * 0.7 }] });
  }
  function spawnPeak(x, tipY, z, H) {
    var si = S.season, se = SEASONS[si], R = H * 0.26;
    var top = si === 3 ? 0xffffff : 0xf4f6ff, bot = se.forest;
    var geo = rockGeo(R, H, 9, se.rock, bot, 0.3);
    var p = geo.attributes.position, c = geo.attributes.color, a = new THREE.Color();
    for (var i = 0; i < p.count; i++) {
      var k = (p.getY(i) + H / 2) / H;
      a.setHex(bot).lerp(cB.setHex(0x6b625a), smooth(0.3, 0.5, k)).lerp(cB.setHex(top), smooth(0.7, 0.78, k)).convertSRGBToLinear();
      c.setXYZ(i, a.r, a.g, a.b);
    }
    var g = new THREE.Group();
    var body = new THREE.Mesh(geo, M.rock); g.add(body);
    for (var t = 0; t < 10; t++) {
      var f = rnd(0.05, 0.45), ang = rnd(0, 6.28), rr = R * (1 - f) * 0.92;
      var tr = fit(si === 3 ? 'fir_snow' : pick(['pine_tall', 'pine_wide']), rnd(3.4, 5.2), { by: 'h', base: true });
      tr.position.set(Math.cos(ang) * rr, -H / 2 + f * H, Math.sin(ang) * rr); g.add(tr);
    }
    g.position.set(x, tipY - H / 2, z);
    return add({ g: g, type: 'cone', R: R, H: H, baseY: tipY - H, geos: [geo] });
  }
  function spawnBalloon(x, y, z) {
    var g = new THREE.Group();
    var env = fit(pick(['balloon_red', 'balloon_blue', 'balloon_sun']), 6.4, { by: 'h' }); env.position.y = 1.6; g.add(env);
    var bk = fit('balloon_basket', 1.3, { by: 'w', base: true }); bk.position.y = -3.6; g.add(bk);
    for (var i = 0; i < 4; i++) {
      var r = new THREE.Mesh(G.seg, M.rope), a = i * Math.PI / 2 + 0.78;
      r.scale.set(0.6, 2.0, 0.6); r.position.set(Math.cos(a) * 0.55, -2.55, Math.sin(a) * 0.55); g.add(r);
    }
    g.position.set(x, y, z);
    return add({ g: g, type: 'ell', balloon: true, vy: rnd(0.25, 0.7), bob: Math.random() * 6,
      cols: [{ x: 0, y: 2.0, z: 0, rx: 2.5, ry: 2.9, rz: 2.5 }, { x: 0, y: -3.1, z: 0, rx: 0.8, ry: 0.6, rz: 0.8 }] });
  }
  function spawnRing(x, y, z, R, tube, mat, kind) {
    var g = new THREE.Group();
    var m = new THREE.Mesh(new THREE.TorusGeometry(R, tube, 12, 48), mat); g.add(m);
    var geos = [m.geometry];
    if (kind === 'arch') {
      for (var i = 0; i < 8; i++) {
        var a = i / 8 * Math.PI * 2, rune = new THREE.Mesh(G.puff, M.archRune);
        rune.scale.setScalar(tube * 0.55); rune.position.set(Math.cos(a) * R, Math.sin(a) * R, tube * 0.7); g.add(rune);
      }
      var gl = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.halo, color: 0xa78bfa, transparent: true, opacity: 0.35, depthWrite: false, blending: THREE.AdditiveBlending }));
      gl.scale.set(R * 3, R * 3, 1); g.add(gl);
    } else {
      var hl = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.halo, color: 0x22d3ee, transparent: true, opacity: 0.25, depthWrite: false, blending: THREE.AdditiveBlending }));
      hl.scale.set(R * 2.8, R * 2.8, 1); g.add(hl);
    }
    g.position.set(x, y, z);
    return add({ g: g, type: 'ring', R: R, tube: tube, kind: kind, done: false, mesh: m, geos: geos });
  }
  function spawnStorm(x, y, z) {
    var g = new THREE.Group(), mat = M.cloudDark.clone();
    for (var i = 0; i < 14; i++) {
      var f = (i / 13) * 2 - 1, r = rnd(1.8, 2.8) * (0.7 + (1 - Math.abs(f)) * 0.5);
      var m = new THREE.Mesh(G.puff, mat);
      m.position.set(f * 6.5, rnd(0, 1.2), rnd(-1, 1) * 3); m.scale.set(r, r * 0.7, r); g.add(m);
    }
    var bolt = new THREE.Group(); bolt.visible = false; g.add(bolt);
    for (var b = 0; b < 7; b++) { var s = new THREE.Mesh(G.seg, M.bolt); bolt.add(s); }
    var tele = new THREE.Mesh(new THREE.CylinderGeometry(0.9, 0.9, 1, 10, 1, true), new THREE.MeshBasicMaterial({ color: 0xfde047, transparent: true, opacity: 0, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending }));
    g.add(tele);
    g.position.set(x, y, z);
    return add({ g: g, type: 'storm', mat: mat, bolt: bolt, tele: tele, geos: [tele.geometry], warn: 0, boltT: 0, next: rnd(0.2, 0.8), bx: 0 });
  }
  function shapeBolt(o) {
    var ytop = -0.5, ybot = -(o.g.position.y - BY0) - 5, pts = [], n = o.bolt.children.length;
    for (var i = 0; i <= n; i++) pts.push(new THREE.Vector3(o.bx + (i && i < n ? rnd(-0.7, 0.7) : 0), lerp(ytop, ybot, i / n), rnd(-0.3, 0.3)));
    o.bolt.children.forEach(function (s, i) {
      var a = pts[i], b = pts[i + 1];
      s.position.copy(a).add(b).multiplyScalar(0.5);
      s.scale.set(1.6, a.distanceTo(b), 1.6);
      s.quaternion.setFromUnitVectors(yAxis, v3.copy(b).sub(a).normalize());
    });
  }
  function spawnPortal(x, y, z) {
    var g = new THREE.Group();
    var ring = new THREE.Mesh(new THREE.TorusGeometry(2.7, 0.3, 12, 44), M.portal); g.add(ring);
    var disc = new THREE.Mesh(new THREE.CircleGeometry(2.45, 40), new THREE.MeshBasicMaterial({ map: portalTex, transparent: true, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending }));
    disc.position.z = 0.02; g.add(disc);
    g.position.set(x, y, z);
    return add({ g: g, type: 'portal', R: 2.45, disc: disc, done: false, geos: [ring.geometry, disc.geometry] });
  }
  function spawnPower(kind, x, y, z) {
    var cfg = PU[kind], g = new THREE.Group();
    var h = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.halo, color: cfg.color, transparent: true, opacity: 0.75, depthWrite: false, blending: THREE.AdditiveBlending }));
    h.scale.set(3.4, 3.4, 1); g.add(h);
    var m = fit(cfg.model, 1.7); g.add(m);
    var ring = new THREE.Mesh(new THREE.TorusGeometry(1.35, 0.05, 6, 32), new THREE.MeshBasicMaterial({ color: cfg.color })); g.add(ring);
    g.position.set(x, y, z);
    return add({ g: g, type: 'power', kind: kind, ring: ring, spin: m, geos: [ring.geometry] });
  }

  // ───────────────────────── enemigos ─────────────────────────
  function spawnEnemy(def, x, y, z) {
    var g = new THREE.Group();
    var body = fit(def.key, def.h * 1.2);
    g.add(body);
    var warn = new THREE.Sprite(new THREE.SpriteMaterial({ map: TX.warn, transparent: true, depthWrite: false, depthTest: false }));
    warn.scale.set(1.1, 1.1, 1); warn.position.y = def.h * 0.75; warn.visible = false; g.add(warn);
    g.position.set(x, y, z);
    var o = add({
      g: g, body: body, warnS: warn, type: 'enemy', def: def, hp: def.hp, r: def.r, t: Math.random() * 6, phase: 'approach', pt: 0,
      mixer: mixerFor(body, def.anim), morphs: morphsOf(body), bx: x, by: y, counted: false, vel: new THREE.Vector3(), tgt: new THREE.Vector3(),
      shots: 0, nextShot: rnd(0.8, 1.4), sweepV: (x < 0 ? 1 : -1) * rnd(4, 6)
    });
    return o;
  }
  function spawnTitan(def, side, z0) {
    var R = def.h * 0.62, zz = z0 === undefined ? SPAWN_Z : z0;
    var isl = spawnIsland(side * rnd(4.5, 6.5), BY0 - def.h * 0.55 - 1.4, zz, R, { bare: true });
    var e = spawnEnemy(def, isl.g.position.x, isl.g.position.y + def.h * 0.5 + R * 0.12, zz);
    e.island = isl;
    e.body.rotation.y = side > 0 ? -0.5 : 0.5;
    return e;
  }

  function lookDir(o, v) { if (v.lengthSq() > 1e-4) o.g.lookAt(v3.copy(o.g.position).add(v)); }

  function updateEnemy(o, dt, speed) {
    var def = o.def, p = o.g.position;
    o.t += dt; o.pt += dt;
    if (o.mixer) o.mixer.update(dt);
    if (o.morphs.length) setFlap(o.morphs, Math.sin(o.t * 7), 1);
    if (o.hitT > 0) { o.hitT -= dt; o.body.scale.setScalar(1 + o.hitT * 0.8); }
    o.warnS.visible = o.phase === 'warn' && Math.floor(o.pt * 10) % 2 === 0;
    var play = S.mode === 'play';
    switch (def.mode) {
      case 'swoop':
        if (o.phase === 'approach') {
          p.z += (speed + 6) * dt;
          p.y = lerp(p.y, BY1 + 3.2, 1 - Math.exp(-1.2 * dt));
          p.x = lerp(p.x, clamp(P.x * 0.6 + o.bx * 0.4, -BX - 2, BX + 2), 1 - Math.exp(-0.8 * dt));
          o.g.rotation.set(0.35, 0, Math.sin(o.t * 2) * 0.2);
          if (p.z > -62 && play) { o.phase = 'warn'; o.pt = 0; sfx.warn(); }
        } else if (o.phase === 'warn') {
          p.z += speed * dt * 0.55;
          o.tgt.set(P.x, P.y, 0);
          if (o.pt > 0.55) { o.phase = 'dive'; o.vel.copy(o.tgt).sub(p).normalize().multiplyScalar(44 + diff() * 12); playOnce(o.mixer, 'attack', 1.2); }
        } else {
          p.addScaledVector(o.vel, dt);
          lookDir(o, o.vel);
        }
        break;
      case 'dash':
        if (o.phase === 'approach') {
          p.z += (speed + 4) * dt;
          var hk = 1 - Math.exp(-0.9 * dt);
          p.x = lerp(p.x, P.x, hk); p.y = lerp(p.y, P.y + Math.sin(o.t * 2) * 0.8, hk);
          o.g.rotation.set(0, 0, Math.sin(o.t * 3) * 0.25);
          if (p.z > -40 && play) { o.phase = 'warn'; o.pt = 0; sfx.warn(); }
        } else if (o.phase === 'warn') {
          p.z += speed * dt * 0.2;
          p.x += Math.sin(o.t * 60) * 0.04;
          o.tgt.set(P.x, P.y, 2);
          if (o.pt > 0.45) { o.phase = 'dive'; o.vel.copy(o.tgt).sub(p).normalize().multiplyScalar(40 + diff() * 10); }
        } else { p.addScaledVector(o.vel, dt); lookDir(o, o.vel); }
        break;
      case 'stinger':
      case 'shooter': {
        var holdZ = def.mode === 'shooter' ? -48 : -36, stay = def.mode === 'shooter' ? 8 : 6;
        if (o.phase === 'approach') {
          p.z += (speed + 8) * dt;
          if (p.z > holdZ - 6) { o.phase = 'hold'; o.pt = 0; }
          p.x = lerp(p.x, P.x, 1 - Math.exp(-1 * dt));
        } else if (o.phase === 'hold' || o.phase === 'warn') {
          p.z = lerp(p.z, holdZ, 1 - Math.exp(-2 * dt));
          p.x = lerp(p.x, clamp(P.x + Math.sin(o.t * 1.3) * 3.2, -BX, BX), 1 - Math.exp(-1.4 * dt));
          p.y = lerp(p.y, clamp(P.y + 1.2 + Math.cos(o.t * 1.7) * 1.4, BY0, BY1 + 1), 1 - Math.exp(-1.4 * dt));
          o.g.lookAt(v3.set(P.x, P.y, 6));
          o.nextShot -= dt;
          if (o.phase === 'hold' && o.nextShot <= 0 && play) { o.phase = 'warn'; o.pt = 0; sfx.warn(); }
          if (o.phase === 'warn' && o.pt > 0.42) {
            o.phase = 'hold'; o.nextShot = lerp(1.7, 1.1, diff()); o.shots++;
            enemyShot(def.mode === 'shooter' ? 'fire' : 'sting', p.x, p.y, p.z + 1.2);
          }
          if (o.pt > stay && o.phase === 'hold' && o.shots > 0) { o.phase = 'leave'; }
          if (!play && o.phase !== 'approach') o.phase = 'leave';
        } else {
          p.y += 12 * dt; p.z -= 18 * dt; p.x += (p.x > 0 ? 1 : -1) * 8 * dt;
          if (p.y > 30) o.gone = true;
        }
        break;
      }
      case 'sweep':
        p.z += speed * dt * 0.8;
        p.x += o.sweepV * dt;
        p.y = o.by + Math.sin(o.t * 2) * 0.8;
        o.g.rotation.set(0, o.sweepV > 0 ? Math.PI / 2 : -Math.PI / 2, 0);
        if (Math.abs(p.x) > BX + 6 && ((p.x > 0) === (o.sweepV > 0))) o.sweepV = -o.sweepV;
        break;
      case 'swarm':
        if (o.phase === 'approach') {
          p.z += (speed + 9) * dt;
          p.x = o.bx + Math.sin(o.t * 3.2) * 1.6 + (P.x - o.bx) * smooth(-140, -30, p.z) * 0.8;
          p.y = o.by + Math.cos(o.t * 4.1) * 0.9 + (P.y - o.by) * smooth(-140, -30, p.z) * 0.6;
          o.g.rotation.set(0.2, 0, Math.sin(o.t * 9) * 0.4);
        }
        break;
      case 'thrower':
        p.z = o.island ? o.island.g.position.z : p.z + speed * dt;
        o.g.lookAt(v3.set(P.x, p.y, 8));
        o.nextShot -= dt;
        if (play && p.z > -130 && p.z < -28) {
          if (o.phase !== 'warn' && o.nextShot <= 0) { o.phase = 'warn'; o.pt = 0; sfx.warn(); playOnce(o.mixer, 'attack', 0.9); }
          if (o.phase === 'warn' && o.pt > 0.55) { o.phase = 'idle'; o.nextShot = lerp(2.2, 1.4, diff()); enemyShot('rock', p.x, p.y + def.h * 0.4, p.z); }
        } else if (o.phase === 'warn') o.phase = 'idle';
        break;
    }
  }

  function enemyShot(kind, x, y, z) {
    var g, r, sp, grav = 0;
    if (kind === 'rock') {
      g = fit('boulder', 1.7); r = 0.85;
      var T = 1.15 + Math.max(0, -z - 60) / 120;
      var vel = new THREE.Vector3((P.x - x) / T, 0, (0 - z) / T);
      grav = -16; vel.y = (P.y - y) / T - 0.5 * grav * T;
      g.position.set(x, y, z); scene.add(g);
      shots.push({ g: g, vel: vel, r: r, grav: grav, kind: kind, life: 6, enemy: true });
      sfx.smash();
      return;
    }
    g = new THREE.Sprite(new THREE.SpriteMaterial({ map: kind === 'fire' ? TX.enemyFire : TX.sting, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
    sp = kind === 'fire' ? 2.0 : 1.1; r = kind === 'fire' ? 0.75 : 0.45;
    g.scale.set(sp, sp, 1);
    g.position.set(x, y, z); scene.add(g);
    var spd = (kind === 'fire' ? 30 : 34) + diff() * 8;
    var v = new THREE.Vector3(P.x - x, P.y - y, 0 - z).normalize().multiplyScalar(spd);
    shots.push({ g: g, vel: v, r: r, grav: 0, kind: kind, life: 5, enemy: true });
    if (kind === 'fire') sfx.fire();
  }
  var fireBtnEl = null;
  function playerFire() {
    if (S.mode !== 'play' || S.fire < 1 || S.fireCd > 0) return;
    S.fire -= 1; S.fireCd = 0.22;
    var hx = P.x, hy = P.y + 0.2, hz = -2.4;
    var best = null, bd = 1e9;
    for (var i = 0; i < world.length; i++) {
      var o = world[i];
      if (o.type !== 'enemy' || o.dead) continue;
      var e = o.g.position;
      if (e.z > -6 || e.z < -150) continue;
      var lat = Math.hypot(e.x - hx, e.y - hy);
      if (lat > 4 + (-e.z) * 0.05) continue;
      var sc = lat * 6 - e.z;
      if (sc < bd) { bd = sc; best = e; }
    }
    var v = best ? new THREE.Vector3(best.x - hx, best.y - hy, best.z - hz).normalize().multiplyScalar(95) : new THREE.Vector3(0, 0, -95);
    var g = new THREE.Sprite(new THREE.SpriteMaterial({ map: S.level >= 5 ? TX.fireBlue : TX.fire, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
    g.scale.set(2.0, 2.0, 1); g.position.set(hx, hy, hz); scene.add(g);
    shots.push({ g: g, vel: v, r: 0.9, grav: 0, kind: 'player', life: 1.8, enemy: false });
    boom(hx, hy, hz, 2.4, S.level >= 5 ? TX.fireBlue : TX.fire, 0.25);
    sfx.fire();
    if (fireBtnEl) { fireBtnEl.classList.remove('pop'); void fireBtnEl.offsetWidth; fireBtnEl.classList.add('pop'); }
  }
  function killEnemy(o, byFire) {
    if (o.dead) return;
    o.dead = true;
    var p = o.g.position, pts = 80 * o.def.tier + (o.def.mode === 'thrower' || o.def.mode === 'shooter' ? 120 : 0);
    addScore(pts); S.kills++;
    if (!o.counted) { o.counted = true; S.enemies++; }
    boom(p.x, p.y, p.z, o.def.h * 2.2, TX.fire, 0.55);
    emit(p.x, p.y, p.z, 0xfacc15, 34, 9, 0.8); emit(p.x, p.y, p.z, 0xf97316, 24, 6, 0.7);
    sfx.smash();
    floatText('+' + Math.round(pts * scoreMul()), byFire ? '#fde68a' : '#fff');
    if (o.def.tier >= 2) { for (var i = 0; i < 4; i++) spawnCoin(p.x + rnd(-1.5, 1.5), clamp(p.y + rnd(-1, 1), BY0, BY1), p.z + rnd(-2, 2)); }
    remove(o);
  }
  function updateShots(dt, speed) {
    for (var i = shots.length - 1; i >= 0; i--) {
      var s = shots[i], p = s.g.position;
      s.life -= dt;
      s.vel.y += s.grav * dt;
      p.addScaledVector(s.vel, dt);
      if (s.kind === 'rock') { s.g.rotation.x += dt * 5; s.g.rotation.z += dt * 3; if (Math.random() < 0.5) emit(p.x, p.y, p.z, 0xa8a29e, 1, 0.6, 0.4); }
      else if (Math.random() < 0.8) emit(p.x, p.y, p.z, s.kind === 'player' ? (S.level >= 5 ? 0x818cf8 : 0xfb923c) : s.kind === 'fire' ? 0xf43f5e : 0xfacc15, 1, 0.8, 0.35);
      var dead = s.life <= 0 || p.z > 14 || p.y < -40;
      if (!dead && s.enemy && S.mode === 'play') {
        if (Math.hypot(p.x - P.x, p.y - P.y, p.z * 0.8) < s.r + DR * 0.75) {
          dead = true; boom(p.x, p.y, p.z, 3, s.kind === 'fire' ? TX.enemyFire : TX.fire, 0.35); hurt();
        }
      }
      if (!dead && !s.enemy) {
        for (var j = world.length - 1; j >= 0; j--) {
          var o = world[j];
          if (o.type === 'enemy' && !o.dead) {
            var e = o.g.position;
            if (Math.hypot(e.x - p.x, e.y - p.y, e.z - p.z) < o.r + s.r + 0.4) {
              dead = true; o.hp--; o.hitT = 0.25;
              emit(p.x, p.y, p.z, 0xfb923c, 14, 6, 0.5); boom(p.x, p.y, p.z, 2.6, TX.fire, 0.3);
              if (o.hp <= 0) killEnemy(o, true); else sfx.smash();
              break;
            }
          } else if ((o.type === 'ell' || o.type === 'cone') && hitsSolid(o, p.x, p.y, p.z, 0.3)) { dead = true; boom(p.x, p.y, p.z, 2, TX.fire, 0.25); break; }
        }
        if (!dead) {
          for (var k = shots.length - 1; k >= 0; k--) {
            var es = shots[k];
            if (es.enemy && es.g.position.distanceTo(p) < es.r + s.r + 0.6) {
              boom(es.g.position.x, es.g.position.y, es.g.position.z, 2.6, TX.fire, 0.3); addScore(25);
              scene.remove(es.g); shots.splice(k, 1); if (k < i) i--; dead = true; break;
            }
          }
        }
      }
      if (dead) { scene.remove(s.g); shots.splice(i, 1); }
    }
  }

  // ───────────────────────── generador de patrones ─────────────────────────
  function diff() { return clamp(S.dist / 3400, 0, 1); }
  function tierAvail() { return S.dist > 1500 ? 3 : S.dist > 550 ? 2 : 1; }

  function coinTrail(x0, y0, z0, n, dz, wave) {
    for (var i = 0; i < n; i++) {
      var w = wave ? Math.sin(i * 0.55) * wave : 0;
      spawnCoin(clamp(x0 + w, -BX, BX), clamp(y0 + (wave ? Math.cos(i * 0.4) * wave * 0.4 : 0), BY0, BY1), z0 - i * dz);
    }
    return n * dz;
  }
  function coinSpiral(x0, y0, z0, n) {
    for (var i = 0; i < n; i++) { var a = i * 0.5; spawnCoin(clamp(x0 + Math.cos(a) * 2.2, -BX, BX), clamp(y0 + Math.sin(a) * 1.8, BY0, BY1), z0 - i * 2.6); }
    return n * 2.6;
  }
  function patCoins() {
    var x = rnd(-BX * 0.8, BX * 0.8), y = rnd(BY0 + 0.6, BY1 - 0.6), r = Math.random();
    var len = r < 0.35 ? coinSpiral(clamp(x, -3.5, 3.5), clamp(y, -0.8, 2.4), SPAWN_Z, 18) : coinTrail(x, y, SPAWN_Z, (rnd(10, 16)) | 0, 3.0, Math.random() < 0.6 ? rnd(1.5, 3.5) : 0);
    if (Math.random() < 0.45) spawnGem(clamp(x, -4, 4), clamp(y, BY0 + 0.5, BY1 - 0.5), SPAWN_Z - len - 4, Math.random() < 0.3);
    return len + 6;
  }
  function placeAround(gx, gy, count, z0, zspan, gapR) {
    var tries = 0, placed = 0;
    while (placed < count && tries++ < 50) {
      var x = rnd(-BX - 1.5, BX + 1.5), y = rnd(BY0 - 0.5, BY1 + 0.5), z = z0 - rnd(0, zspan);
      var k = Math.random(), rad;
      if (k < 0.45) { rad = rnd(2.2, 3.2); if (Math.hypot(x - gx, y - gy) < rad * 1.15 + gapR) continue; spawnCumulus(x, y, z, rad, false); }
      else if (k < 0.8) { rad = rnd(1.8, 2.6); if (Math.hypot(x - gx, y - gy) < rad * 1.2 + gapR) continue; spawnIsland(x, y, z, rad); }
      else { if (Math.hypot(x - gx, y - gy) < 3.2 + gapR) continue; spawnBalloon(x, y - 1, z); }
      placed++;
    }
  }
  function patWall() {
    var gx = rnd(-BX * 0.65, BX * 0.65), gy = rnd(BY0 + 0.5, BY1 - 0.5);
    placeAround(gx, gy, (3 + diff() * 4 + Math.random() * 2) | 0, SPAWN_Z, 40, 2.6 - diff() * 0.6);
    coinTrail(gx, gy, SPAWN_Z + 8, 8, 4.5, 0);
    return 46;
  }
  function patBalloons() {
    var n = 3 + ((Math.random() * 3) | 0);
    for (var i = 0; i < n; i++) spawnBalloon(rnd(-BX, BX), rnd(BY0 - 2, BY1 - 1), SPAWN_Z - i * 16);
    coinTrail(rnd(-3, 3), rnd(0, 2.5), SPAWN_Z + 4, 12, 5.5, 2.4);
    if (Math.random() < 0.4) spawnGem(rnd(-3, 3), rnd(0, 3), SPAWN_Z - n * 16 - 6, true);
    return n * 16 + 10;
  }
  function patRings() {
    var n = 3 + ((Math.random() * 3) | 0), x = rnd(-3, 3), y = rnd(-0.5, 2.6);
    var chain = { n: n, got: 0 };
    for (var i = 0; i < n; i++) {
      x = clamp(x + rnd(-2.4, 2.4), -4.5, 4.5); y = clamp(y + rnd(-1.4, 1.4), BY0 + 0.4, BY1 - 0.4);
      var r = spawnRing(x, y, SPAWN_Z - i * 18, 2.5, 0.22, M.ring, 'ring'); r.chain = chain;
      coinTrail(x, y, SPAWN_Z - i * 18 + 6, 3, 3, 0);
    }
    return n * 18;
  }
  function patArch() {
    var x = rnd(-2.4, 2.4), y = rnd(-0.3, 2.0);
    spawnRing(x, y, SPAWN_Z, 4.6, 0.55, M.arch, 'arch');
    coinTrail(x, y, SPAWN_Z + 10, 5, 3.6, 0);
    if (Math.random() < 0.5) spawnGem(x, y, SPAWN_Z - 4, Math.random() < 0.5);
    return 32;
  }
  function patPeaks() {
    var gap = rnd(-3, 3), n = 4;
    for (var i = 0; i < n; i++) {
      var side = i % 2 ? 1 : -1;
      var x = gap + side * rnd(4.6, 8);
      spawnPeak(x, rnd(-1.5, 4.2), SPAWN_Z - i * 15, rnd(52, 60));
    }
    if (Math.random() < 0.6) spawnPeak(clamp(gap + rnd(-10, 10), -15, 15), rnd(-4, 1), SPAWN_Z - 66, rnd(50, 56));
    coinTrail(gap, rnd(0.5, 2.5), SPAWN_Z + 4, 12, 4, 1.6);
    return 70;
  }
  function patStorm() {
    spawnStorm(rnd(-1.5, 1.5), BY1 + 4.2, SPAWN_Z);
    if (Math.random() < 0.5) spawnCumulus(rnd(-6, 6), rnd(BY0, BY1), SPAWN_Z - 30, rnd(2.2, 3), true);
    coinTrail(rnd(-4, 4), rnd(-1.5, 1.5), SPAWN_Z + 6, 9, 4, 2);
    return 52;
  }
  function enemyPool() {
    var tier = tierAvail(), night = isNight();
    return ENEMIES.filter(function (e) {
      if (e.night && !night) return false;
      if (e.day && night && Math.random() < 0.7) return false;
      if (e.mode === 'thrower') return false;
      return e.tier <= tier && (tier === 1 || e.tier >= tier - 1);
    });
  }
  function patEnemies() {
    var pool = enemyPool(), count = 1 + ((diff() * 2.2 + Math.random() * 0.9) | 0), len = 30;
    for (var i = 0; i < count; i++) {
      var def = pick(pool), z = SPAWN_Z - i * 22;
      if (def.mode === 'swarm') {
        var bx = rnd(-3, 3), by = rnd(-0.5, 2.5);
        for (var b = 0; b < 5; b++) spawnEnemy(def, bx + (b - 2) * 1.6, by + Math.abs(b - 2) * 0.5, z - Math.abs(b - 2) * 3);
      } else if (def.mode === 'sweep') spawnEnemy(def, (Math.random() < 0.5 ? -1 : 1) * (BX + 4), rnd(BY0 + 0.8, BY1 - 0.5), z);
      else if (def.mode === 'swoop') spawnEnemy(def, rnd(-6, 6), BY1 + 5, z);
      else spawnEnemy(def, rnd(-4.5, 4.5), rnd(BY0 + 0.8, BY1 - 0.6), z);
      if (def.mode === 'shooter' || def.mode === 'stinger') { len = 90; break; }
    }
    coinTrail(rnd(-4, 4), rnd(0, 3), SPAWN_Z - 20, 6, 3.5, 2);
    return len + count * 14;
  }
  function patTitan() {
    var tier = tierAvail();
    var pool = ENEMIES.filter(function (e) { return e.mode === 'thrower' && e.tier <= tier; });
    var side = Math.random() < 0.5 ? -1 : 1;
    spawnTitan(pick(pool), side);
    coinTrail(-side * 2.5, rnd(0.5, 3), SPAWN_Z + 6, 12, 4.2, 1.5);
    return 80;
  }
  function patTreasure() {
    var x = rnd(-3, 3), y = rnd(-0.5, 2.5);
    spawnChest(x, y, SPAWN_Z - 30);
    for (var i = 0; i < 6; i++) { var a = i / 6 * Math.PI * 2; spawnGem(clamp(x + Math.cos(a) * 2.6, -BX, BX), clamp(y + Math.sin(a) * 2.0, BY0, BY1), SPAWN_Z - 30 + 6, i % 3 === 0); }
    placeAround(x, y, 3, SPAWN_Z - 4, 20, 3.2);
    return 50;
  }
  function patPower() {
    var kinds = ['magnet', 'shield', 'boost', 'mult', 'energy'];
    var k = (S.hearts < S.maxHearts && Math.random() < 0.4) ? 'energy' : pick(kinds);
    var x = rnd(-4.5, 4.5), y = rnd(BY0 + 1, BY1 - 0.8);
    spawnPower(k, x, y, SPAWN_Z);
    coinTrail(x, y, SPAWN_Z + 8, 6, 3.4, 0);
    return 24;
  }
  function patPortal() {
    var x = rnd(-3, 3), y = rnd(-0.2, 2.2);
    spawnPortal(x, y, SPAWN_Z);
    coinTrail(x, y, SPAWN_Z + 10, 6, 3.2, 0);
    return 34;
  }
  function nextPattern() {
    if (S.bonus > 0) return patCoins();
    if (S.portalTimer <= 0 && S.dist > 300) { S.portalTimer = rnd(60, 85); return patPortal(); }
    if (S.puTimer <= 0) { S.puTimer = rnd(13, 20); return patPower(); }
    var d = diff();
    var list = [[patCoins, 2.2], [patWall, 2.6], [patRings, 1.6], [patBalloons, 1.2]];
    if (S.dist > 120) list.push([patEnemies, 2.6 + d * 2.4]);
    if (S.dist > 220) list.push([patArch, 1.1]);
    if (S.dist > 140) list.push([patPeaks, 1.5]);
    if (S.dist > 420) list.push([patStorm, 1.2 + d]);
    if (S.dist > 600) list.push([patTitan, 0.9 + d]);
    if (S.dist > 250) list.push([patTreasure, 0.45]);
    return wpick(list)[0]();
  }

  // ───────────────────────── HUD ─────────────────────────
  var hudCache = {};
  function setText(id, v) { if (hudCache[id] !== v) { hudCache[id] = v; $(id).textContent = v; } }
  function hudHearts() {
    var s = '';
    for (var i = 0; i < S.maxHearts; i++) s += i < S.hearts ? '❤️' : '<span class="off">❤️</span>';
    if (hudCache.hearts !== s) { hudCache.hearts = s; $('hearts').innerHTML = s; }
  }
  function hudChips() {
    var items = [];
    if (S.shield > 0) items.push(['shield', S.shield / PU.shield.dur]);
    if (S.magnet > 0) items.push(['magnet', S.magnet / PU.magnet.dur]);
    if (S.mult > 0) items.push(['mult', S.mult / PU.mult.dur]);
    if (S.boost > 0) items.push(['boost', S.boost / PU.boost.dur]);
    if (S.bonus > 0) items.push(['bonus', S.bonus / 6]);
    var key = items.map(function (i) { return i[0]; }).join(',');
    var el = $('chips');
    if (hudCache.chipKey !== key) {
      hudCache.chipKey = key;
      el.innerHTML = items.map(function (i) {
        var k = i[0], c = k === 'bonus' ? { icon: '🌀', name: 'Bonus' } : PU[k];
        return '<div class="chip" data-k="' + k + '"><span>' + c.icon + '</span><span>' + c.name + '</span><div class="bar"></div></div>';
      }).join('');
    }
    items.forEach(function (i) {
      var b = el.querySelector('[data-k="' + i[0] + '"] .bar');
      if (b) b.style.width = Math.round(clamp(i[1], 0, 1) * 100) + '%';
    });
  }
  function hudLevel() {
    var total = S.points + S.score, span = Math.max(1, S.lvNext - S.lvMin);
    var k = S.lvNext > S.lvMin ? clamp((total - S.lvMin) / span, 0, 1) : 1;
    var w = Math.round(k * 100) + '%';
    if (hudCache.lv !== w) { hudCache.lv = w; $('lvFill').style.width = w; }
    if (!S.lvUp && S.lvNext > S.lvMin && total >= S.lvNext) {
      S.lvUp = true; toast('¡Nuevo nivel desbloqueado!', 1800); sfx.combo();
      $('lvPill').classList.add('up');
    }
  }
  function hudFire() {
    var s = '';
    for (var i = 0; i < S.fireMax; i++) s += '<i class="' + (i < Math.floor(S.fire) ? 'on' : '') + '"></i>';
    if (hudCache.fire !== s) { hudCache.fire = s; $('firePips').innerHTML = s; }
    var ready = S.fire >= 1;
    if (hudCache.fireReady !== ready) { hudCache.fireReady = ready; $('fireBtn').classList.toggle('off', !ready); }
    var deg = S.fire >= S.fireMax ? 360 : Math.round((S.fire % 1) * 24) * 15;
    if (hudCache.ring !== deg) { hudCache.ring = deg; $('fireRing').style.background = 'conic-gradient(rgba(250,204,21,.95) ' + deg + 'deg, rgba(255,255,255,.12) 0deg)'; }
  }
  function hudWarn() {
    var w = false;
    for (var i = 0; i < shots.length; i++) if (shots[i].enemy && shots[i].g.position.z > -70) { w = true; break; }
    if (hudCache.warn !== w) { hudCache.warn = w; $('warn').classList.toggle('on', w); }
  }
  function hudSeason() {
    var se = SEASONS[S.season], t = se.icon + ' ' + se.name + ' · ' + todName(S.todFixed !== null ? S.todFixed : S.tod);
    setText('season', t);
  }
  var toastT = 0;
  function toast(msg, ms) {
    var t = $('toast'); t.textContent = msg; t.classList.add('show');
    clearTimeout(toastT); toastT = setTimeout(function () { t.classList.remove('show'); }, ms || 1400);
  }
  function floatText(txt, color) {
    var el = document.createElement('div'); el.className = 'float'; el.textContent = txt; el.style.color = color || '#fff';
    el.style.left = (45 + rnd(-8, 8)) + '%';
    $('hud').appendChild(el);
    setTimeout(function () { el.remove(); }, 900);
  }
  function hudAll() {
    hudHearts(); hudChips(); hudLevel(); hudFire(); hudWarn(); hudSeason();
    setText('score', String(Math.floor(S.score)));
    setText('coins', String(S.coins));
    var dm = Math.floor(S.dist);
    setText('dist', dm < 1000 ? dm + ' m' : (dm / 1000).toFixed(2).replace('.', ',') + ' km');
    var c = S.combo >= 5 ? 'Combo ×' + S.combo : '';
    if (hudCache.combo !== c) { hudCache.combo = c; var ce = $('combo'); ce.textContent = c; ce.classList.toggle('on', !!c); }
  }

  // ───────────────────────── reglas ─────────────────────────
  function scoreMul() { return (S.mult > 0 ? 2 : 1) * (S.bonus > 0 ? 1.5 : 1); }
  function addScore(n) { S.score += n * scoreMul(); }
  function flashRed() {
    var f = $('flash'); f.classList.add('on');
    setTimeout(function () { f.classList.remove('on'); }, 60);
  }
  function hurt() {
    if (S.invuln > 0 || S.boost > 0 || S.bonus > 0 || S.mode !== 'play') return;
    if (S.shield > 0) {
      S.shield = 0; S.invuln = 1.0; emit(P.x, P.y, 0, 0x38bdf8, 40, 6, 0.7); sfx.smash(); toast('¡Escudo roto!', 900); return;
    }
    if (S.god) return;
    S.combo = 0;
    S.hearts--; S.hits++; S.invuln = 1.7; S.shake = 1;
    emit(P.x, P.y, 0, 0xf43f5e, 36, 6, 0.8); flashRed(); sfx.hit();
    if (navigator.vibrate) { try { navigator.vibrate(120); } catch (e) { /* */ } }
    if (S.hearts <= 0) gameOver();
  }
  function givePower(kind) {
    var c = PU[kind];
    sfx.power();
    emit(P.x, P.y, 0, c.color, 30, 5, 0.7);
    boom(P.x, P.y, -0.5, 4, TX.halo, 0.4);
    if (kind === 'energy') {
      if (S.hearts < S.maxHearts) { S.hearts++; toast('+1 vida', 1000); } else { addScore(150); toast('¡Energía al máximo! +150', 1000); }
      S.fire = S.fireMax;
    } else {
      S[kind] = c.dur;
      toast(c.name, 1000);
    }
  }
  function gotCoin(x, y, z) {
    S.coins++; S.combo++; S.comboT = 1.3;
    addScore(10 + Math.min(S.combo, 30));
    sfx.coin(S.combo); emit(x, y, z, 0xfbbf24, 6, 3, 0.45);
    if (S.combo === 10 || S.combo === 25 || S.combo === 50 || S.combo === 100) {
      var b = S.combo * 10; addScore(b); toast('¡Combo ×' + S.combo + '! +' + Math.round(b * scoreMul()), 1100); sfx.combo();
    }
  }
  function gameOver() {
    if (S.mode !== 'play') return;
    S.mode = 'dying'; S.overT = 0; sfx.over();
  }
  function finishRun(quit) {
    S.mode = 'over';
    $('hud').classList.remove('on');
    post({
      t: 'over', score: Math.floor(S.score), coins: S.coins, distance: Math.floor(S.dist), enemies: S.enemies, kills: S.kills,
      hits: S.hits, duration: Math.max(1, Math.round(S.playT)), level: S.level, quit: !!quit
    });
  }

  // ───────────────────────── colisiones ─────────────────────────
  function hitsSolid(o, px, py, pz, pr) {
    var g = o.g.position;
    if (o.type === 'cone') {
      var h = (py - o.baseY) / o.H;
      if (h <= 0 || h > 1.02) return false;
      return Math.hypot(px - g.x, pz - g.z) < o.R * (1 - Math.min(h, 1)) + pr;
    }
    var cols = o.cols || [];
    for (var i = 0; i < cols.length; i++) {
      var c = cols[i];
      var ex = (px - g.x - c.x) / (c.rx + pr), ey = (py - g.y - c.y) / (c.ry + pr), ez = (pz - g.z - c.z) / (c.rz + pr * 0.7);
      if (ex * ex + ey * ey + ez * ez < 1) return true;
    }
    return false;
  }
  function collide(o, dt) {
    var g = o.g.position, z = g.z, x = g.x, y = g.y;
    switch (o.type) {
      case 'coin': {
        var mag = S.magnet > 0;
        if (mag && z > -28 && z < 6) {
          var dx = P.x - x, dy = P.y - y, dz = -z, d = Math.hypot(dx, dy, dz) || 1;
          if (d < 12) { var k = Math.min(1, 32 * dt / d); g.x += dx * k; g.y += dy * k; g.z += dz * k; x = g.x; y = g.y; z = g.z; }
        }
        if (Math.abs(z) < 1.4 && Math.hypot(x - P.x, y - P.y) < (mag ? 1.4 : 1.2) + DR * 0.4) { gotCoin(x, y, z); remove(o); return true; }
        break;
      }
      case 'gem':
        if (Math.abs(z) < 1.6 && Math.hypot(x - P.x, y - P.y) < 1.5 + DR * 0.4) {
          var gp = o.ruby ? 100 : 50; addScore(gp); sfx.gem(); emit(x, y, z, o.ruby ? 0xfb7185 : 0x67e8f9, 18, 4, 0.6);
          floatText('+' + Math.round(gp * scoreMul()), o.ruby ? '#fda4af' : '#a5f3fc'); remove(o); return true;
        }
        break;
      case 'chest':
        if (Math.abs(z) < 2 && Math.hypot(x - P.x, y - P.y) < 2 + DR * 0.4) {
          addScore(300); S.coins += 15; sfx.combo(); boom(x, y, z, 6, TX.halo, 0.6); emit(x, y, z, 0xfbbf24, 50, 8, 0.9);
          toast('¡Tesoro! +15 🪙', 1300); remove(o); return true;
        }
        break;
      case 'power':
        if (Math.abs(z) < 1.7 && Math.hypot(x - P.x, y - P.y) < 1.8 + DR * 0.4) { givePower(o.kind); remove(o); return true; }
        break;
      case 'ell':
      case 'cone':
        if (z < -40 || z > 12) break;
        if (S.boost > 0 || S.bonus > 0) {
          if (!o.smashed && hitsSolid(o, P.x, P.y, 0, DR)) { o.smashed = true; emit(x, y, z, 0xffffff, 24, 8, 0.7); boom(P.x, P.y, -1, 5, TX.halo, 0.4); addScore(30); sfx.smash(); remove(o); return true; }
          break;
        }
        if (hitsSolid(o, P.x, P.y, 0, DR)) hurt();
        break;
      case 'ring':
        if (Math.abs(z) < 0.9) {
          var d2 = Math.hypot(P.x - x, P.y - y);
          if (Math.abs(d2 - o.R) < o.tube + DR * 0.7) hurt();
          if (!o.done && z > -0.2 && d2 < o.R - o.tube) {
            o.done = true;
            var perfect = d2 < o.R * 0.35;
            addScore(o.kind === 'arch' ? 120 : 60);
            sfx.ring(); emit(x, y, 0, o.kind === 'arch' ? 0xa78bfa : 0x22d3ee, 24, 5, 0.6);
            if (o.mesh.material === M.ring) o.mesh.material = M.ringDone;
            if (perfect && o.kind === 'arch') toast('¡Arco perfecto!', 900);
            if (o.chain) { o.chain.got++; if (o.chain.got === o.chain.n) { addScore(200); toast('¡Cadena perfecta! +' + Math.round(200 * scoreMul()), 1100); sfx.combo(); } }
          }
        }
        break;
      case 'portal':
        if (!o.done && z > -0.3 && z < 1.5 && Math.hypot(P.x - x, P.y - y) < o.R) {
          o.done = true; S.bonus = 6; sfx.portal(); toast('¡Portal! Lluvia de monedas', 1600);
          emit(x, y, 0, 0xc084fc, 50, 8, 0.9);
        }
        break;
      case 'storm':
        if (o.boltT > 0 && Math.abs(z) < 2.4 && Math.abs(P.x - (x + o.bx)) < 1.3 && P.y < y) hurt();
        break;
      case 'enemy': {
        if (o.dead) break;
        if (!o.counted && z > 4) { o.counted = true; S.enemies++; }
        if (Math.hypot(P.x - x, P.y - y, z * 0.8) < o.r + DR * 0.75) {
          if (S.boost > 0 || S.bonus > 0) { killEnemy(o, false); return true; }
          hurt();
        }
        break;
      }
    }
    return false;
  }

  // ───────────────────────── bucle ─────────────────────────
  var lastT = 0, hudT = 0, dtS = 1 / 60, pausedDrawn = false;
  function updateWorld(dt, speed) {
    for (var i = world.length - 1; i >= 0; i--) {
      var o = world[i], g = o.g;
      if (!o) continue;
      if (o.type === 'enemy') updateEnemy(o, dt, speed);
      else g.position.z += speed * dt;
      switch (o.type) {
        case 'coin': g.rotation.y += dt * 4; break;
        case 'gem': case 'chest': o.spin.rotation.y += dt * 2.2; g.position.y += Math.sin(S.t * 3 + g.position.x) * dt * 0.4; break;
        case 'power': o.ring.rotation.x += dt * 2; o.ring.rotation.y += dt * 1.5; o.spin.rotation.y += dt * 2; g.position.y += Math.sin(S.t * 3 + g.position.x) * dt * 0.4; break;
        case 'portal': o.disc.rotation.z -= dt * 1.5; g.rotation.z += dt * 0.2; break;
        case 'ell':
          if (o.balloon) { g.position.y += o.vy * dt; g.rotation.z = Math.sin(S.t * 0.8 + o.bob) * 0.06; }
          else if (o.bob !== undefined) g.position.y += Math.sin(S.t * 1.2 + o.bob) * dt * 0.25;
          break;
        case 'storm': {
          var z = g.position.z;
          if (o.boltT > 0) { o.boltT -= dt; if (o.boltT <= 0) { o.bolt.visible = false; o.mat.emissive.setHex(0x000000); } }
          if (o.warn > 0) {
            o.warn -= dt;
            o.tele.material.opacity = 0.18 + Math.sin(S.t * 40) * 0.1;
            if (o.warn <= 0) {
              o.tele.material.opacity = 0; o.boltT = 0.22; o.bolt.visible = true; shapeBolt(o);
              o.mat.emissive.setHex(0xfff3b0); S.shake = Math.max(S.shake, 0.4); sfx.thunder();
              boom(g.position.x + o.bx, BY0 - 1, z, 5, TX.sting, 0.3);
            }
          } else if (z > -120 && z < 6) {
            o.next -= dt;
            if (o.next <= 0) {
              o.next = rnd(0.5, 1.0); o.warn = 0.55;
              o.bx = clamp((z > -45 ? P.x : rnd(-BX, BX)) - g.position.x, -6, 6);
              var hH = g.position.y - BY0 + 4;
              o.tele.scale.set(1, hH, 1); o.tele.position.set(o.bx, -hH / 2, 0);
            }
          }
          break;
        }
      }
      if (S.mode === 'play' && collide(o, dt)) continue;
      if (g.position.z > 16 || o.gone) {
        if (o.type === 'enemy' && !o.counted) S.enemies++;
        remove(o);
      }
    }
  }

  function seasonTick() {
    var idx = Math.floor(S.dist / SEASON_M) % SEASONS.length;
    if (idx !== S.season) {
      S.season = idx;
      if (S.mode === 'play') toast(SEASONS[idx].icon + ' ' + SEASONS[idx].name, 1800);
    }
    if (weatherSeason !== S.season) weatherColors(S.season);
  }

  var wingT = 0;
  function updateDragon(dt) {
    var kx = 1 - Math.exp(-9 * dt);
    var px = P.x, py = P.y;
    P.x = lerp(P.x, P.tx, kx);
    P.y = lerp(P.y, P.ty, kx);
    P.vx = (P.x - px) / Math.max(dt, 1e-3);
    P.vy = (P.y - py) / Math.max(dt, 1e-3);
    var piv = dragon.pivot, k8 = 1 - Math.exp(-7 * dt);
    var freq = S.boost > 0 ? 3.6 : S.mode === 'menu' ? 1.1 : 2.1;
    dragon.glide -= dt;
    if (dragon.glide < -4 && Math.random() < dt * 0.6 && S.boost <= 0) dragon.glide = rnd(0.8, 1.6);
    var gliding = dragon.glide > 0 && P.vy > -1;
    dragon.amt = lerp(dragon.amt, gliding ? 0.15 : 1, 1 - Math.exp(-4 * dt));
    dragon.ph += dt * freq * Math.PI * 2 * (0.4 + 0.6 * dragon.amt);
    var s = Math.sin(dragon.ph);
    setFlap(dragon.morphs, s, dragon.amt);
    wingT = s;
    piv.position.set(P.x, P.y - s * 0.12 * dragon.amt, 0);
    piv.rotation.z = lerp(piv.rotation.z, clamp(-P.vx * 0.06, -0.7, 0.7), k8);
    piv.rotation.x = lerp(piv.rotation.x, clamp(P.vy * 0.045, -0.45, 0.45), k8);
    piv.rotation.y = lerp(piv.rotation.y, clamp(-P.vx * 0.025, -0.3, 0.3), k8);
    dragon.shield.visible = S.shield > 0;
    if (S.shield > 0) dragon.shield.scale.setScalar(1 + Math.sin(S.t * 6) * 0.04);
    piv.visible = !(S.invuln > 0 && S.mode === 'play' && Math.floor(S.t * 14) % 2 === 0 && S.shield <= 0);
  }

  var camPos = new THREE.Vector3(), camLook = new THREE.Vector3(), mPos = new THREE.Vector3(), mLook = new THREE.Vector3(), look = new THREE.Vector3();
  var camBlend = 0;   // 0 = menú, 1 = juego
  function updateCamera(dt) {
    var tgt = (S.mode === 'menu' || S.mode === 'boot') ? 0 : 1;
    camBlend = lerp(camBlend, tgt, 1 - Math.exp(-2.6 * dt));
    var portrait = window.innerHeight > window.innerWidth;
    var fov = (portrait ? 68 : 55) + (S.boost > 0 ? 12 : 0) + (S.bonus > 0 ? 6 : 0);
    camera.fov = lerp(camera.fov, fov, 1 - Math.exp(-5 * dt)); camera.updateProjectionMatrix();
    camPos.set(P.x * 0.82, P.y * 0.6 + 2.4, 9.4);
    camLook.set(P.x * 0.82, P.y * 0.6 + 0.9, -24);
    var a = 0.22 + Math.sin(S.t * 0.22) * 0.3;
    mPos.set(P.x + Math.sin(a) * 5.4, P.y - 1.7, -Math.cos(a) * 5.4);
    mLook.set(P.x, P.y + 0.9, 0);
    scene.fog.near = lerp(30, 90, camBlend); scene.fog.far = lerp(185, 420, camBlend);
    var off = portrait ? (1 - camBlend) * 0.24 : 0;
    if (off > 0.002) camera.setViewOffset(window.innerWidth, window.innerHeight, 0, window.innerHeight * off, window.innerWidth, window.innerHeight);
    else if (camera.view && camera.view.enabled) camera.clearViewOffset();
    camera.position.lerpVectors(mPos, camPos, camBlend);
    look.lerpVectors(mLook, camLook, camBlend);
    if (S.shake > 0) { camera.position.x += rnd(-1, 1) * S.shake * 0.25; camera.position.y += rnd(-1, 1) * S.shake * 0.25; S.shake = Math.max(0, S.shake - dt * 2.2); }
    camera.lookAt(look);
    sky.position.copy(camera.position); stars.position.copy(camera.position);
  }

  function tick(now) {
    requestAnimationFrame(tick);
    var raw = Math.min(0.1, (now - lastT) / 1000 || 0.016);
    lastT = now;
    if (S.mode === 'paused') { if (!pausedDrawn) { renderer.render(scene, camera); pausedDrawn = true; } return; }
    pausedDrawn = false;
    qualityTick(raw);
    // Paso suavizado: los timestamps de rAF en WebView llegan con saltos y eso se nota como tirones.
    dtS += (Math.min(raw, 0.05) - dtS) * 0.3;
    var dt = dtS;
    S.t += dt;
    var menuLike = S.mode === 'menu' || S.mode === 'boot';
    var speed = 0;
    if (S.mode === 'play' || S.mode === 'dying') {
      var base = 19 + 27 * diff();
      if (S.boost > 0) base *= 1.75; else if (S.bonus > 0) base *= 1.3;
      speed = base * S.slow;
      if (S.mode === 'dying') {
        S.overT += dt; S.slow = Math.max(0.15, S.slow - dt * 1.4);
        P.ty -= dt * 3; dragon.pivot.rotation.z += dt * 4;
        if (S.overT > 1.6) finishRun(false);
      }
      var ddt = dt * (S.mode === 'dying' ? S.slow : 1);
      if (S.mode === 'play') {
        S.playT += dt;
        S.dist += speed * dt / 3.2;
        S.score += speed * dt / 3.2 * (S.mult > 0 ? 2 : 1);
        S.tod += dt / DAY_LEN;
        ['invuln', 'shield', 'magnet', 'mult', 'boost', 'bonus', 'fireCd'].forEach(function (k) { if (S[k] > 0) S[k] = Math.max(0, S[k] - dt); });
        S.fire = Math.min(S.fireMax, S.fire + dt * (0.45 + 0.04 * S.level));
        if (S.comboT > 0) { S.comboT -= dt; if (S.comboT <= 0) S.combo = 0; }
        S.puTimer -= dt; S.portalTimer -= dt;
        S.spawnCursor -= speed * dt;
        if (S.spawnCursor <= 0) {
          var len = nextPattern();
          var gap = lerp(66, 28, diff());
          if (S.bonus > 0) gap = 18;
          S.spawnCursor += len + gap;
        }
        if (S.bonus > 0 && ((S.t * 4) | 0) !== (((S.t - dt) * 4) | 0)) {
          spawnCoin(clamp(P.x + rnd(-2, 2), -BX, BX), clamp(P.y + rnd(-1.5, 1.5), BY0, BY1), SPAWN_Z * 0.45);
        }
        if (S.playT > 5 && $('hint').classList.contains('show')) $('hint').classList.remove('show');
      }
      updateWorld(ddt, speed);
      updateShots(ddt, speed);
      if (S.mode === 'play' && hudT < now - 90) { hudT = now; hudAll(); }
    } else {
      speed = 0;
      updateWorld(dt, 0);
    }
    W.v = menuLike ? 7 : Math.max(speed, 4);
    W.s += W.v * dt;
    updateTerrain();
    updateSkyClouds(dt, W.v);
    updateWeather(dt, W.v);
    var sp = sGeo.attributes.position.array;
    for (var j = 0; j < NS; j++) {
      sp[j * 3 + 2] += W.v * dt * 1.6;
      if (sp[j * 3 + 2] > 10) { sp[j * 3 + 2] = -120; sp[j * 3] = P.x + rnd(-16, 16); sp[j * 3 + 1] = P.y + rnd(-8, 10); }
    }
    sGeo.attributes.position.needsUpdate = true;
    speedLines.material.opacity = menuLike ? 0 : clamp((speed - 22) / 30, 0, 0.6) + (S.boost > 0 ? 0.3 : 0);

    if (S.mode === 'play') {
      if (Math.random() < 0.5) {
        var c = S.boost > 0 ? 0xfacc15 : S.level >= 5 ? 0x818cf8 : S.level >= 3 ? 0xc4b5fd : 0x7dd3fc;
        emit(P.x + rnd(-0.25, 0.25), P.y - 0.15, 1.6, c, 1, 0.4, 0.35);
      }
    }
    updateParticles(dt, W.v * (menuLike ? 0.4 : 1));
    updateBooms(dt, menuLike ? 0 : speed * 0.6);
    updateDragon(dt);
    seasonTick();
    applyTod(dt);
    updateCamera(dt);
    cullTerrain();
    renderer.render(scene, camera);
  }

  // ───────────────────────── entrada táctil / teclado ─────────────────────────
  var drag = null, keys = {};
  function tdx() { return BX * 2.7; }
  // Doble toque en cualquier parte de la pantalla = bola de fuego (el segundo toque dispara al instante).
  var lastTap = { t: 0, x: 0, y: 0 }, downAt = { t: 0, x: 0, y: 0 };
  canvas.addEventListener('pointerdown', function (e) {
    var t = performance.now();
    if (S.mode === 'play' && t - lastTap.t < 320 && Math.hypot(e.clientX - lastTap.x, e.clientY - lastTap.y) < 60) {
      lastTap.t = 0;
      playerFire();
    }
    downAt = { t: t, x: e.clientX, y: e.clientY };
    drag = { x: e.clientX, y: e.clientY, tx: P.tx, ty: P.ty };
    try { canvas.setPointerCapture(e.pointerId); } catch (er) { /* */ }
    audio();
  });
  canvas.addEventListener('pointerup', function (e) {
    var t = performance.now();
    if (t - downAt.t < 240 && Math.hypot(e.clientX - downAt.x, e.clientY - downAt.y) < 16) lastTap = { t: t, x: e.clientX, y: e.clientY };
    else lastTap.t = 0;
  });
  canvas.addEventListener('pointermove', function (e) {
    if (!drag || S.mode !== 'play') return;
    var w = window.innerWidth, h = window.innerHeight;
    P.tx = clamp(drag.tx + (e.clientX - drag.x) / w * tdx(), -BX, BX);
    P.ty = clamp(drag.ty - (e.clientY - drag.y) / h * (BY1 - BY0) * 2.1, BY0, BY1);
  });
  var endDrag = function () { drag = null; };
  canvas.addEventListener('pointerup', endDrag);
  canvas.addEventListener('pointercancel', endDrag);
  window.addEventListener('keydown', function (e) { keys[e.key.toLowerCase()] = true; if (e.key === ' ') playerFire(); });
  window.addEventListener('keyup', function (e) { keys[e.key.toLowerCase()] = false; });
  setInterval(function () {
    if (S.mode !== 'play') return;
    var dx = (keys.arrowright || keys.d ? 1 : 0) - (keys.arrowleft || keys.a ? 1 : 0);
    var dy = (keys.arrowup || keys.w ? 1 : 0) - (keys.arrowdown || keys.s ? 1 : 0);
    if (dx || dy) { P.tx = clamp(P.tx + dx * 0.25, -BX, BX); P.ty = clamp(P.ty + dy * 0.18, BY0, BY1); }
  }, 16);
  $('pauseBtn').addEventListener('click', function () { if (S.mode === 'play') post({ t: 'pause' }); });
  fireBtnEl = $('fireBtn');
  fireBtnEl.addEventListener('pointerdown', function (e) { e.preventDefault(); e.stopPropagation(); audio(); playerFire(); });

  // ───────────────────────── API para Flutter ─────────────────────────
  function clearWorld() {
    world.slice().forEach(remove);
    shots.forEach(function (s) { scene.remove(s.g); }); shots.length = 0;
  }
  function setLevelInfo(cfg) {
    S.points = cfg.points || 0; S.lvMin = cfg.levelMin || 0; S.lvNext = cfg.levelNext || 0; S.lvUp = false;
    $('lvPill').classList.remove('up');
    $('lvl').textContent = 'Nv. ' + S.level;
  }
  TG.start = function (cfg) {
    cfg = cfg || {};
    clearWorld();
    S.level = clamp(cfg.level || 1, 1, 6);
    bests.best = cfg.best || 0;
    muted = !!cfg.muted;
    applyLevel();
    setLevelInfo(cfg);
    S.mode = 'play'; S.playT = 0; S.dist = 0; S.score = 0; S.coins = 0; S.enemies = 0; S.kills = 0; S.hits = 0;
    S.hearts = S.maxHearts; S.invuln = 1.2; S.shield = 0; S.magnet = 0; S.mult = 0; S.boost = 0; S.bonus = 0;
    S.slow = 1; S.shake = 0; S.spawnCursor = 30; S.puTimer = 12; S.portalTimer = 55; S.overT = 0;
    S.fire = S.fireMax; S.fireCd = 0; S.combo = 0; S.comboT = 0;
    S.tod = 0.04; S.todFixed = null; S.season = 0;
    Q.warm = 2; Q.acc = 0; Q.n = 0;
    P.x = P.tx = 0; P.y = P.ty = 0.6; P.vx = P.vy = 0;
    dragon.pivot.rotation.set(0, 0, 0); dragon.pivot.visible = true;
    hudCache = {};
    $('hud').classList.add('on');
    $('hint').classList.add('show');
    hudAll();
    audio();
    toast(SEASONS[0].icon + ' ' + SEASONS[0].name, 1600);
  };
  TG.pause = function () { if (S.mode === 'play') S.mode = 'paused'; };
  TG.resume = function () { if (S.mode === 'paused') { S.mode = 'play'; lastT = performance.now(); } };
  TG.quit = function () {
    if (S.mode === 'paused' || S.mode === 'play' || S.mode === 'dying') { finishRun(true); return true; }
    return false;
  };
  TG.menu = function (level) {
    clearWorld();
    S.level = clamp(level || S.level, 1, 6);
    applyLevel();
    S.mode = 'menu'; S.slow = 1; S.hearts = S.maxHearts; S.todFixed = 0.44;
    P.x = P.tx = 0; P.y = P.ty = 0.6;
    dragon.pivot.rotation.set(0, 0, 0); dragon.pivot.visible = true;
    $('hud').classList.remove('on');
  };
  TG.setInsets = function (top, bottom) {
    document.documentElement.style.setProperty('--top', (12 + (top || 0)) + 'px');
    document.documentElement.style.setProperty('--bottom', (12 + (bottom || 0)) + 'px');
  };
  TG.mute = function (m) { muted = !!m; };
  TG.P = P;
  TG.world = function () { return world; };
  TG.fire = playerFire;
  TG.terrain = function () { return { s: W.s, h: terrainH, chunks: chunks.map(function (c) { return [c.s0, c.g.position.z, c.geo.boundingSphere && c.geo.boundingSphere.center.y]; }), cam: camera.position.toArray() }; };
  TG.perf = function () {
    var tris = {};
    Object.keys(models).forEach(function (k) { var n = 0; models[k].scene.traverse(function (o) { if (o.isMesh) n += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3; }); tris[k] = n; });
    return { calls: renderer.info.render.calls, triangles: renderer.info.render.triangles, geos: renderer.info.memory.geometries, programs: renderer.info.programs.length, pr: renderer.getPixelRatio(), trees: Q.trees, models: tris };
  };
  TG.setTime = function (t) { S.todFixed = t; };
  TG.setSeason = function (i) { S.dist = i * SEASON_M; S.season = i; weatherColors(i); chunks.forEach(function (c) { buildChunkNow(c, i); }); };
  TG.debug = {
    enemy: function (key, x, y, z) { var d = ENEMIES.filter(function (e) { return e.key === key; })[0]; return d.mode === 'thrower' ? spawnTitan(d, x < 0 ? -1 : 1, z) : spawnEnemy(d, x, y, z); },
    obstacle: function (kind, x, y, z) {
      if (kind === 'cloud') spawnCumulus(x, y, z, 2.8, false); else if (kind === 'dark') spawnCumulus(x, y, z, 2.6, true);
      else if (kind === 'island') spawnIsland(x, y, z, 2.4); else if (kind === 'mountain') spawnPeak(x, y, z, 56);
      else if (kind === 'arch') spawnRing(x, y, z, 4.6, 0.55, M.arch, 'arch'); else if (kind === 'ring') spawnRing(x, y, z, 2.5, 0.22, M.ring, 'ring');
      else if (kind === 'storm') spawnStorm(x, y, z); else if (kind === 'portal') spawnPortal(x, y, z);
      else if (kind === 'balloon') spawnBalloon(x, y, z); else if (kind === 'gem') spawnGem(x, y, z, false); else if (kind === 'chest') spawnChest(x, y, z);
      else if (kind === 'coin') spawnCoin(x, y, z); else spawnPower(kind, x, y, z);
    },
    shot: function (kind) { enemyShot(kind, P.x + 2, P.y + 2, -40); }
  };
  TG.snapshot = function () { return { mode: S.mode, score: S.score, dist: S.dist, coins: S.coins, hearts: S.hearts, enemies: S.enemies, kills: S.kills, objects: world.length, shots: shots.length, season: S.season, tod: S.tod }; };

  // Compila todos los shaders durante la carga: si no, el primer enemigo/objeto de cada tipo congela un fotograma.
  function warmShaders() {
    var g = new THREE.Group();
    FILES.forEach(function (k, i) { var m = fit(k, 1); m.position.set((i % 8) - 4, Math.floor(i / 8) - 2, -12); g.add(m); });
    Object.keys(M).forEach(function (k, i) { var m = new THREE.Mesh(G.puff, M[k]); m.position.set(i - 5, 4, -14); g.add(m); });
    var cm = new THREE.Mesh(G.coin, coinMats); cm.position.set(0, -4, -12); g.add(cm);
    [TX.fire, TX.fireBlue, TX.enemyFire, TX.sting, TX.halo, TX.warn].forEach(function (t, i) {
      var sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: t, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending }));
      sp.position.set(i - 3, 3, -12); g.add(sp);
    });
    scene.add(g);
    try { renderer.compile(scene, camera); renderer.render(scene, camera); } catch (e) { /* */ }
    scene.remove(g);
  }

  // ───────────────────────── arranque ─────────────────────────
  S.mode = 'boot';
  S.todFixed = 0.44;
  weatherColors(0);
  loadAll(function () {
    buildDragon();
    for (var i = 0; i < NCH; i++) buildChunkNow(makeChunk(i), 0);
    warmShaders();
    applyLevel();
    S.mode = 'menu';
    post({ t: 'ready' });
  });
  requestAnimationFrame(tick);
})();
