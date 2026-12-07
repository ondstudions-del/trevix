/* TREVIX DRAGON — vuelo infinito 3D con el dragón bebé de TREVIX.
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

  // ───────────────────────── constantes ─────────────────────────
  var BX = 6.0, BY0 = -2.7, BY1 = 4.3;        // límites de vuelo
  var DR = 0.72;                               // radio del dragón
  var SPAWN_Z = -235;
  var MODELS = ['dragon', 'Pterodactylus', 'Oviraptor', 'Plesiosaurus', 'Carnotaurus', 'Trex', 'Spinosaurus',
    'GolofaBeetle', 'AtlasBeetle', 'RainbowScarab', 'TitanBeetle', 'HarlequinBeetle', 'Manticora', 'Asianladybeetle', 'RoseChafer'];

  var BIOMES = [
    { name: 'Cielo del alba', top: 0x4c1d95, bot: 0xfda4c8, stars: 0.0 },
    { name: 'Islas flotantes', top: 0x1d4ed8, bot: 0x9be4ff, stars: 0.1 },
    { name: 'Zona de tormenta', top: 0x140a2e, bot: 0x6d5a99, stars: 0.35 },
    { name: 'Portal cósmico', top: 0x04030f, bot: 0x6d28d9, stars: 1.0 }
  ];

  var ENEMIES = [
    { key: 'Pterodactylus', tier: 1, h: 2.4, r: 1.0, mode: 'chase', homing: 0.9, vz: 8, name: 'Pterodáctilo' },
    { key: 'Oviraptor', tier: 1, h: 2.2, r: 1.0, mode: 'sweep', vx: 5, name: 'Oviraptor' },
    { key: 'Asianladybeetle', tier: 1, h: 1.7, r: 0.85, mode: 'hover', name: 'Mariquita gigante' },
    { key: 'RoseChafer', tier: 1, h: 1.7, r: 0.85, mode: 'hover', name: 'Escarabajo rosa' },
    { key: 'HarlequinBeetle', tier: 1, h: 1.8, r: 0.9, mode: 'hover', name: 'Escarabajo arlequín' },
    { key: 'GolofaBeetle', tier: 2, h: 2.6, r: 1.2, mode: 'chase', homing: 1.2, vz: 12, name: 'Golofa' },
    { key: 'AtlasBeetle', tier: 2, h: 2.7, r: 1.25, mode: 'chase', homing: 1.0, vz: 11, name: 'Escarabajo Atlas' },
    { key: 'RainbowScarab', tier: 2, h: 2.5, r: 1.15, mode: 'hover', name: 'Escarabajo arcoíris' },
    { key: 'Plesiosaurus', tier: 2, h: 4.0, r: 1.9, mode: 'sweep', vx: 4.5, name: 'Plesiosaurio' },
    { key: 'TitanBeetle', tier: 3, h: 5.0, r: 2.3, mode: 'chase', homing: 0.7, vz: 9, name: 'Escarabajo Titán' },
    { key: 'Manticora', tier: 3, h: 4.8, r: 2.2, mode: 'giant', name: 'Mantícora' },
    { key: 'Carnotaurus', tier: 3, h: 6.5, r: 3.0, mode: 'giant', name: 'Carnotauro' },
    { key: 'Trex', tier: 3, h: 7.0, r: 3.2, mode: 'giant', name: 'T-Rex' },
    { key: 'Spinosaurus', tier: 3, h: 7.0, r: 3.2, mode: 'giant', name: 'Espinosaurio' }
  ];

  var PU = {
    magnet: { color: 0xef4444, icon: '🧲', name: 'Imán', dur: 9 },
    shield: { color: 0x38bdf8, icon: '🛡️', name: 'Escudo', dur: 14 },
    boost: { color: 0xfacc15, icon: '⚡', name: 'Impulso', dur: 4.2 },
    mult: { color: 0xa855f7, icon: '×2', name: 'Multiplicador', dur: 10 },
    energy: { color: 0x22c55e, icon: '💚', name: 'Energía', dur: 0 }
  };

  // ───────────────────────── estado ─────────────────────────
  var S = TG.state = {
    mode: 'boot', t: 0, playT: 0, speed: 0, travel: 0, dist: 0, score: 0, coins: 0, enemies: 0,
    hearts: 3, maxHearts: 3, hits: 0, invuln: 0, shield: 0, magnet: 0, mult: 0, boost: 0, bonus: 0,
    level: 1, spawnCursor: 40, biome: 0, shake: 0, slow: 1, puTimer: 14, portalTimer: 55, overT: 0,
    nextHint: 0, god: false
  };
  var P = { x: 0, y: 0.6, tx: 0, ty: 0.6, vx: 0, vy: 0 };
  var bests = { best: 0 };
  var muted = false;

  // ───────────────────────── renderer / escena ─────────────────────────
  var canvas = $('c');
  var dpr = Math.min(window.devicePixelRatio || 1, 2);
  var renderer = new THREE.WebGLRenderer({ canvas: canvas, antialias: dpr < 2, alpha: false, powerPreference: 'high-performance' });
  renderer.setPixelRatio(dpr);
  renderer.outputEncoding = THREE.sRGBEncoding;
  var scene = new THREE.Scene();
  var camera = new THREE.PerspectiveCamera(62, 1, 0.1, 520);
  scene.fog = new THREE.Fog(0xfda4c8, 70, 235);
  scene.add(new THREE.HemisphereLight(0xdfe6ff, 0x5b3d8f, 0.95));
  var sun = new THREE.DirectionalLight(0xffffff, 1.15);
  sun.position.set(4, 9, 7);
  scene.add(sun);

  function resize() {
    var w = window.innerWidth, h = window.innerHeight;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.fov = h > w ? 66 : 54;
    camera.updateProjectionMatrix();
  }
  window.addEventListener('resize', resize);
  resize();

  // Cielo (degradado) + estrellas + suelo de bruma: siguen a la cámara.
  var skyU = { top: { value: new THREE.Color(BIOMES[0].top) }, bot: { value: new THREE.Color(BIOMES[0].bot) } };
  var sky = new THREE.Mesh(new THREE.SphereGeometry(420, 24, 16), new THREE.ShaderMaterial({
    uniforms: skyU, side: THREE.BackSide, depthWrite: false, fog: false,
    vertexShader: 'varying float h; void main(){ h = normalize(position).y; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'uniform vec3 top; uniform vec3 bot; varying float h; void main(){ float k = smoothstep(-0.05,0.65,h); gl_FragColor = vec4(mix(bot,top,k),1.0); }'
  }));
  sky.renderOrder = -10;
  scene.add(sky);
  var starsGeo = new THREE.BufferGeometry();
  (function () {
    var n = 260, a = new Float32Array(n * 3);
    for (var i = 0; i < n; i++) {
      var th = Math.random() * Math.PI * 2, ph = Math.acos(rnd(0.05, 1)), r = 380;
      a[i * 3] = Math.sin(ph) * Math.cos(th) * r; a[i * 3 + 1] = Math.cos(ph) * r; a[i * 3 + 2] = Math.sin(ph) * Math.sin(th) * r;
    }
    starsGeo.setAttribute('position', new THREE.BufferAttribute(a, 3));
  })();
  var starsMat = new THREE.PointsMaterial({ color: 0xffffff, size: 2.2, sizeAttenuation: false, transparent: true, opacity: 0, fog: false, depthWrite: false });
  var stars = new THREE.Points(starsGeo, starsMat);
  scene.add(stars);
  var mistMat = new THREE.MeshBasicMaterial({ color: BIOMES[0].bot, fog: false });
  var mist = new THREE.Mesh(new THREE.PlaneGeometry(900, 900), mistMat);
  mist.rotation.x = -Math.PI / 2;
  mist.position.y = -21;
  scene.add(mist);

  // ───────────────────────── materiales / geometrías ─────────────────────────
  var M = {
    cloud: new THREE.MeshLambertMaterial({ color: 0xf1ecff, flatShading: true }),
    cloudDark: new THREE.MeshLambertMaterial({ color: 0x4a4368, flatShading: true }),
    rock: new THREE.MeshLambertMaterial({ color: 0x7a6a9a, flatShading: true }),
    rockDark: new THREE.MeshLambertMaterial({ color: 0x3f3563, flatShading: true }),
    grass: new THREE.MeshLambertMaterial({ color: 0x34d399, flatShading: true }),
    snow: new THREE.MeshLambertMaterial({ color: 0xf5f3ff, flatShading: true }),
    arch: new THREE.MeshStandardMaterial({ color: 0xe9ddff, emissive: 0x7c3aed, emissiveIntensity: 0.55, roughness: 0.5, metalness: 0.25 }),
    ring: new THREE.MeshBasicMaterial({ color: 0x22d3ee }),
    ringDone: new THREE.MeshBasicMaterial({ color: 0x86efac }),
    portal: new THREE.MeshBasicMaterial({ color: 0xc084fc }),
    coin: new THREE.MeshStandardMaterial({ color: 0xfbbf24, emissive: 0xf59e0b, emissiveIntensity: 0.55, metalness: 0.7, roughness: 0.3 }),
    bolt: new THREE.MeshBasicMaterial({ color: 0xfef9c3, fog: false })
  };
  var G = {
    ico: new THREE.IcosahedronGeometry(1, 1),
    ico0: new THREE.IcosahedronGeometry(1, 0),
    coin: (function () { var g = new THREE.CylinderGeometry(0.46, 0.46, 0.12, 18); g.rotateX(Math.PI / 2); return g; })()
  };

  function iconTexture(txt, color) {
    var c = document.createElement('canvas'); c.width = c.height = 128;
    var x = c.getContext('2d');
    var hex = '#' + ('000000' + color.toString(16)).slice(-6);
    var g = x.createRadialGradient(64, 64, 8, 64, 64, 62);
    g.addColorStop(0, '#ffffff'); g.addColorStop(0.35, hex); g.addColorStop(1, 'rgba(0,0,0,0)');
    x.fillStyle = g; x.beginPath(); x.arc(64, 64, 62, 0, 7); x.fill();
    x.font = (txt.length > 2 ? 54 : 62) + 'px "Segoe UI Emoji","Noto Color Emoji","Apple Color Emoji",sans-serif';
    x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillStyle = '#111'; x.fillText(txt, 64, 70);
    var t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; return t;
  }
  var puTex = {};
  Object.keys(PU).forEach(function (k) { puTex[k] = iconTexture(PU[k].icon, PU[k].color); });

  function softTexture(inner, outer) {
    var c = document.createElement('canvas'); c.width = c.height = 128;
    var x = c.getContext('2d');
    var g = x.createRadialGradient(64, 64, 4, 64, 64, 62);
    g.addColorStop(0, inner); g.addColorStop(1, outer);
    x.fillStyle = g; x.fillRect(0, 0, 128, 128);
    return new THREE.CanvasTexture(c);
  }
  var cloudTex = softTexture('rgba(255,255,255,.95)', 'rgba(255,255,255,0)');
  var portalTex = (function () {
    var c = document.createElement('canvas'); c.width = c.height = 256;
    var x = c.getContext('2d'); x.translate(128, 128);
    for (var i = 0; i < 64; i++) {
      var a = i / 64 * Math.PI * 2;
      var g = x.createLinearGradient(0, 0, Math.cos(a) * 126, Math.sin(a) * 126);
      g.addColorStop(0, 'rgba(255,255,255,0.95)'); g.addColorStop(0.5, i % 2 ? 'rgba(168,85,247,.7)' : 'rgba(34,211,238,.7)'); g.addColorStop(1, 'rgba(37,99,235,0)');
      x.strokeStyle = g; x.lineWidth = 7; x.beginPath(); x.moveTo(0, 0);
      x.quadraticCurveTo(Math.cos(a + 0.8) * 70, Math.sin(a + 0.8) * 70, Math.cos(a + 1.6) * 126, Math.sin(a + 1.6) * 126); x.stroke();
    }
    return new THREE.CanvasTexture(c);
  })();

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
  var sfx = {
    coin: function () { beep(880, 0.09, 'triangle', 0.05, 1.5); setTimeout(function () { beep(1320, 0.1, 'triangle', 0.04); }, 55); },
    hit: function () { beep(160, 0.35, 'sawtooth', 0.12, 0.4); },
    power: function () { beep(520, 0.12, 'square', 0.04, 2); setTimeout(function () { beep(780, 0.18, 'square', 0.04, 1.5); }, 90); },
    smash: function () { beep(300, 0.2, 'square', 0.07, 0.3); },
    portal: function () { beep(300, 0.6, 'sine', 0.08, 3); },
    over: function () { beep(330, 0.7, 'sawtooth', 0.1, 0.25); },
    ring: function () { beep(660, 0.12, 'sine', 0.06, 1.6); }
  };

  // ───────────────────────── partículas ─────────────────────────
  var NP = 360;
  var pPos = new Float32Array(NP * 3), pCol = new Float32Array(NP * 3), pVel = new Float32Array(NP * 3), pLife = new Float32Array(NP);
  var pGeo = new THREE.BufferGeometry();
  pGeo.setAttribute('position', new THREE.BufferAttribute(pPos, 3));
  pGeo.setAttribute('color', new THREE.BufferAttribute(pCol, 3));
  var pMat = new THREE.PointsMaterial({ size: 0.17, map: softTexture('rgba(255,255,255,1)', 'rgba(255,255,255,0)'), vertexColors: true, transparent: true, opacity: 0.95, depthWrite: false, blending: THREE.AdditiveBlending });
  var pPts = new THREE.Points(pGeo, pMat);
  pPts.frustumCulled = false;
  scene.add(pPts);
  var pHead = 0;
  var tmpC = new THREE.Color();
  function emit(x, y, z, color, n, spd, life) {
    tmpC.setHex(color);
    for (var i = 0; i < n; i++) {
      var k = pHead; pHead = (pHead + 1) % NP;
      pPos[k * 3] = x; pPos[k * 3 + 1] = y; pPos[k * 3 + 2] = z;
      pVel[k * 3] = rnd(-1, 1) * spd; pVel[k * 3 + 1] = rnd(-1, 1) * spd; pVel[k * 3 + 2] = rnd(-1, 1) * spd;
      pCol[k * 3] = tmpC.r; pCol[k * 3 + 1] = tmpC.g; pCol[k * 3 + 2] = tmpC.b;
      pLife[k] = life || 0.6;
    }
  }
  function updateParticles(dt, worldV) {
    for (var i = 0; i < NP; i++) {
      if (pLife[i] <= 0) { pPos[i * 3 + 1] = -999; continue; }
      pLife[i] -= dt;
      pPos[i * 3] += pVel[i * 3] * dt;
      pPos[i * 3 + 1] += pVel[i * 3 + 1] * dt;
      pPos[i * 3 + 2] += (pVel[i * 3 + 2] + worldV) * dt;
      var f = Math.max(0, Math.min(1, pLife[i] * 2));
      pCol[i * 3] *= 1 - dt * 1.2 * (1 - f); pCol[i * 3 + 1] *= 1 - dt * 1.2 * (1 - f); pCol[i * 3 + 2] *= 1 - dt * 1.2 * (1 - f);
    }
    pGeo.attributes.position.needsUpdate = true;
    pGeo.attributes.color.needsUpdate = true;
  }
  for (var q = 0; q < NP; q++) pPos[q * 3 + 1] = -999;

  // Polvo / estelas de velocidad
  var NS = 160, sPos = new Float32Array(NS * 3);
  var sGeo = new THREE.BufferGeometry();
  for (var si = 0; si < NS; si++) { sPos[si * 3] = rnd(-30, 30); sPos[si * 3 + 1] = rnd(-12, 14); sPos[si * 3 + 2] = rnd(-170, 10); }
  sGeo.setAttribute('position', new THREE.BufferAttribute(sPos, 3));
  var dust = new THREE.Points(sGeo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.12, transparent: true, opacity: 0.55, depthWrite: false }));
  dust.frustumCulled = false;
  scene.add(dust);

  // Nubes decorativas de fondo
  var deco = [];
  for (var di = 0; di < 26; di++) {
    var sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: cloudTex, transparent: true, opacity: rnd(0.3, 0.6), depthWrite: false }));
    var sc = rnd(30, 70);
    sp.scale.set(sc, sc * 0.45, 1);
    var up = Math.random() < 0.3;
    sp.position.set(rnd(-90, 90), up ? rnd(14, 32) : rnd(-18, -8), rnd(-300, 0));
    if (Math.abs(sp.position.x) < 18 && !up) sp.position.x += 36 * Math.sign(sp.position.x || 1);
    scene.add(sp); deco.push(sp);
  }

  // ───────────────────────── modelos ─────────────────────────
  var models = {};      // key → { scene, animations, size }
  var flapU = { value: 0 };
  var loader = new THREE.GLTFLoader();

  function loadAll(done) {
    var n = 0, total = MODELS.length;
    MODELS.forEach(function (k) {
      loader.load('models/' + k + '.glb', function (g) {
        g.scene.updateMatrixWorld(true);
        var box = new THREE.Box3().setFromObject(g.scene);
        var size = new THREE.Vector3(); box.getSize(size);
        var ctr = new THREE.Vector3(); box.getCenter(ctr);
        models[k] = { scene: g.scene, animations: g.animations || [], size: size, center: ctr };
        step();
      }, undefined, function () { step(); });
    });
    function step() {
      n++;
      post({ t: 'loading', p: n / total });
      if (n === total) done();
    }
  }

  function prepModel(key, targetH, mode) {
    var m = models[key];
    var root = new THREE.Group();
    if (!m) {   // sin modelo: forma simple de reserva
      var f = new THREE.Mesh(G.ico, new THREE.MeshLambertMaterial({ color: key === 'dragon' ? 0xf97316 : 0xdc2626, flatShading: true }));
      f.scale.setScalar(targetH * 0.5); root.add(f);
      return { root: root, mixer: null };
    }
    var inst = THREE.SkeletonUtils.clone(m.scene);
    var maxDim = Math.max(m.size.x, m.size.y, m.size.z) || 1;
    var s = targetH / maxDim;
    inst.scale.multiplyScalar(s);
    inst.position.set(-m.center.x * s, -m.center.y * s, -m.center.z * s);
    root.add(inst);
    var mixer = null;
    if (m.animations.length && mode !== 'dragon') {
      mixer = new THREE.AnimationMixer(inst);
      var names = ['fly', 'buzz', 'walk', 'idle'];
      var clip = null;
      for (var i = 0; i < names.length && !clip; i++) clip = m.animations.filter(function (a) { return a.name === names[i]; })[0];
      clip = clip || m.animations[0];
      var act = mixer.clipAction(clip); act.play(); act.time = Math.random() * clip.duration;
      mixer.timeScale = 1.6;
    }
    return { root: root, mixer: mixer };
  }

  // ───────────────────────── dragón ─────────────────────────
  var dragon = { pivot: new THREE.Group(), orient: new THREE.Group(), flip: new THREE.Group(), aura: null, shield: null, mixerless: true };
  dragon.pivot.add(dragon.orient); dragon.orient.add(dragon.flip);
  dragon.orient.rotation.x = -0.95;
  dragon.flip.rotation.y = Math.PI;
  scene.add(dragon.pivot);
  dragon.shield = new THREE.Mesh(new THREE.SphereGeometry(1.35, 20, 14), new THREE.MeshBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.22, depthWrite: false, blending: THREE.AdditiveBlending }));
  dragon.shield.visible = false; dragon.pivot.add(dragon.shield);
  dragon.aura = new THREE.Sprite(new THREE.SpriteMaterial({ map: softTexture('rgba(167,139,250,.9)', 'rgba(167,139,250,0)'), transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending }));
  dragon.aura.scale.set(5, 5, 1); dragon.aura.position.z = 0.4; dragon.pivot.add(dragon.aura);

  function buildDragon() {
    var d = prepModel('dragon', 2.2, 'dragon');
    dragon.flip.add(d.root);
    d.root.traverse(function (o) {
      if (!o.isMesh || !o.material) return;
      o.material.onBeforeCompile = function (sh) {
        sh.uniforms.uFlap = flapU;
        var NL = String.fromCharCode(10);
        sh.vertexShader = sh.vertexShader.replace('void main() {', 'uniform float uFlap;' + NL + 'void main() {')
          .replace('#include <begin_vertex>',
            'vec3 transformed = vec3(position);' + NL +
            'float wingK = smoothstep(0.12, 0.27, abs(position.x)) * smoothstep(0.08, 0.2, position.y);' + NL +
            'transformed.y += uFlap * wingK * 0.2;' + NL +
            'transformed.x -= sign(position.x) * abs(uFlap) * wingK * 0.035;');
      };
      o.material.needsUpdate = true;
    });
  }

  function applyLevel() {
    var s = 0.9 + 0.055 * (S.level - 1);
    dragon.pivot.scale.setScalar(s);
    dragon.aura.material.opacity = S.level >= 4 ? 0.25 + 0.05 * (S.level - 4) : 0;
    S.maxHearts = 3 + (S.level >= 3 ? 1 : 0) + (S.level >= 5 ? 1 : 0);
  }

  // ───────────────────────── objetos del mundo ─────────────────────────
  var world = [];
  function add(o) { scene.add(o.g); world.push(o); return o; }
  function remove(o) {
    scene.remove(o.g);
    var i = world.indexOf(o); if (i >= 0) world.splice(i, 1);
  }

  function spawnCoin(x, y, z) {
    var m = new THREE.Mesh(G.coin, M.coin);
    m.position.set(x, y, z);
    return add({ g: m, type: 'coin', ph: Math.random() * 6 });
  }

  function mkCloud(sc, dark) {
    var g = new THREE.Group();
    for (var i = 0; i < 7; i++) {
      var m = new THREE.Mesh(G.ico, dark ? M.cloudDark : M.cloud);
      m.position.set(rnd(-1, 1) * sc * 1.0, rnd(-0.3, 0.45) * sc * 0.55, rnd(-0.6, 0.6) * sc * 0.7);
      m.scale.setScalar(sc * rnd(0.5, 0.85));
      g.add(m);
    }
    return g;
  }
  function spawnCloud(x, y, z, sc, dark) {
    var g = mkCloud(sc, dark); g.position.set(x, y, z);
    return add({ g: g, type: 'ell', rx: sc * 1.45, ry: sc * 0.75, rz: sc * 1.0 });
  }
  function spawnIsland(x, y, z, R) {
    var g = new THREE.Group();
    var rock = new THREE.Mesh(new THREE.CylinderGeometry(R, R * 0.28, R * 1.1, 7, 1), M.rock);
    rock.position.y = 0; g.add(rock);
    var top = new THREE.Mesh(new THREE.CylinderGeometry(R * 1.03, R * 1.0, R * 0.16, 7, 1), M.grass);
    top.position.y = R * 0.6; g.add(top);
    for (var i = 0; i < 2; i++) {
      var tr = new THREE.Mesh(new THREE.ConeGeometry(R * 0.2, R * 0.7, 5), M.grass);
      tr.position.set(rnd(-0.5, 0.5) * R, R * 1.0, rnd(-0.5, 0.5) * R); g.add(tr);
    }
    g.rotation.y = rnd(0, 6);
    g.position.set(x, y, z);
    return add({ g: g, type: 'ell', rx: R * 0.98, ry: R * 0.62, rz: R * 0.98, bob: Math.random() * 6 });
  }
  function spawnMountain(x, tipY, z, H) {
    var R = H * 0.36;
    var g = new THREE.Group();
    var body = new THREE.Mesh(new THREE.ConeGeometry(R, H, 6, 1), M.rockDark);
    g.add(body);
    var cap = new THREE.Mesh(new THREE.ConeGeometry(R * 0.3, H * 0.3, 6, 1), M.snow);
    cap.position.y = H * 0.35; g.add(cap);
    g.position.set(x, tipY - H / 2, z);
    return add({ g: g, type: 'cone', R: R, H: H, baseY: tipY - H });
  }
  function spawnRing(x, y, z, R, tube, mat, kind) {
    var m = new THREE.Mesh(new THREE.TorusGeometry(R, tube, 10, 40), mat);
    m.position.set(x, y, z);
    return add({ g: m, type: 'ring', R: R, tube: tube, kind: kind, done: false });
  }
  function spawnStorm(x, y, z) {
    var g = new THREE.Group();
    var mat = M.cloudDark.clone();
    for (var i = 0; i < 9; i++) {
      var m = new THREE.Mesh(G.ico, mat);
      m.position.set(rnd(-1, 1) * 4, rnd(-0.5, 0.7) * 1.6, rnd(-1, 1) * 3.2);
      m.scale.setScalar(rnd(1.6, 2.6)); g.add(m);
    }
    var bolt = new THREE.Mesh(new THREE.BoxGeometry(0.16, 7, 0.16), M.bolt);
    bolt.visible = false; bolt.position.set(rnd(-2, 2), -2.5, 1.5); bolt.rotation.z = rnd(-0.4, 0.4); g.add(bolt);
    g.position.set(x, y, z);
    return add({ g: g, type: 'ell', storm: true, mat: mat, bolt: bolt, rx: 5.3, ry: 2.6, rz: 4.6, flash: rnd(0.4, 1.6), boltT: 0 });
  }
  function spawnPortal(x, y, z) {
    var g = new THREE.Group();
    var ring = new THREE.Mesh(new THREE.TorusGeometry(2.7, 0.3, 12, 44), M.portal); g.add(ring);
    var disc = new THREE.Mesh(new THREE.CircleGeometry(2.45, 40), new THREE.MeshBasicMaterial({ map: portalTex, transparent: true, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending }));
    disc.position.z = 0.02; g.add(disc);
    g.position.set(x, y, z);
    return add({ g: g, type: 'portal', R: 2.45, disc: disc, done: false });
  }
  function spawnPower(kind, x, y, z) {
    var cfg = PU[kind];
    var g = new THREE.Group();
    var core = new THREE.Mesh(G.ico, new THREE.MeshBasicMaterial({ color: cfg.color, transparent: true, opacity: 0.45, depthWrite: false }));
    core.scale.setScalar(1.0); g.add(core);
    var sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: puTex[kind], transparent: true, depthWrite: false }));
    sp.scale.set(2.6, 2.6, 1); g.add(sp);
    var ring = new THREE.Mesh(new THREE.TorusGeometry(1.15, 0.06, 6, 24), new THREE.MeshBasicMaterial({ color: cfg.color })); g.add(ring);
    g.position.set(x, y, z);
    return add({ g: g, type: 'power', kind: kind, ring: ring });
  }

  function spawnEnemy(def, x, y, z) {
    var pm = prepModel(def.key, def.h * 1.25, 'enemy');
    var g = pm.root;
    g.position.set(x, y, z);
    var o = add({
      g: g, type: 'enemy', def: def, mixer: pm.mixer, r: def.r, bx: x, by: y, t: Math.random() * 6,
      vx: def.mode === 'sweep' ? (x < 0 ? 1 : -1) * def.vx : 0, committed: false, counted: false
    });
    return o;
  }

  // ───────────────────────── generador de patrones ─────────────────────────
  function diff() { return clamp(S.dist / 3200, 0, 1); }
  function tierAvail() { return S.dist > 1400 ? 3 : S.dist > 520 ? 2 : 1; }

  function coinTrail(x0, y0, z0, n, dz, wave) {
    for (var i = 0; i < n; i++) {
      var w = wave ? Math.sin(i * 0.55) * wave : 0;
      spawnCoin(clamp(x0 + w, -BX, BX), clamp(y0 + (wave ? Math.cos(i * 0.4) * wave * 0.4 : 0), BY0, BY1), z0 - i * dz);
    }
    return n * dz;
  }

  function patCoins() {
    var x = rnd(-BX * 0.8, BX * 0.8), y = rnd(BY0 + 0.4, BY1 - 0.4), n = (rnd(9, 15)) | 0;
    return coinTrail(x, y, SPAWN_Z, n, 3.2, Math.random() < 0.6 ? rnd(1.5, 3.5) : 0);
  }

  function placeAround(gx, gy, count, z0, zspan, gapR) {
    var tries = 0, placed = 0;
    while (placed < count && tries++ < 40) {
      var x = rnd(-BX - 1, BX + 1), y = rnd(BY0 - 0.5, BY1 + 0.5), z = z0 - rnd(0, zspan);
      var kind = Math.random();
      var rad = kind < 0.4 ? rnd(1.6, 2.4) : kind < 0.75 ? rnd(2.0, 3.0) : rnd(1.3, 1.9);
      if (Math.hypot(x - gx, y - gy) < rad * 1.4 + gapR) continue;
      if (kind < 0.4) spawnCloud(x, y, z, rad, false);
      else if (kind < 0.75) spawnIsland(x, y, z, rad);
      else spawnCloud(x, y, z, rad, true);
      placed++;
    }
  }

  function patWall() {
    var gx = rnd(-BX * 0.7, BX * 0.7), gy = rnd(BY0 + 0.3, BY1 - 0.3);
    placeAround(gx, gy, (3 + diff() * 4 + Math.random() * 2) | 0, SPAWN_Z, 36, 2.6 - diff() * 0.6);
    coinTrail(gx, gy, SPAWN_Z + 8, 8, 4.5, 0);
    return 40;
  }

  function patRings() {
    var n = (2 + Math.random() * 3) | 0, x = rnd(-3, 3), y = rnd(-0.5, 2.6);
    for (var i = 0; i < n; i++) {
      x = clamp(x + rnd(-2.4, 2.4), -4.5, 4.5); y = clamp(y + rnd(-1.4, 1.4), BY0 + 0.4, BY1 - 0.4);
      spawnRing(x, y, SPAWN_Z - i * 18, 2.5, 0.22, M.ring, 'ring');
      coinTrail(x, y, SPAWN_Z - i * 18 + 6, 3, 3, 0);
    }
    return n * 18;
  }

  function patArch() {
    var x = rnd(-2.4, 2.4), y = rnd(-0.3, 2.0);
    spawnRing(x, y, SPAWN_Z, 4.6, 0.55, M.arch, 'arch');
    coinTrail(x, y, SPAWN_Z + 10, 5, 3.6, 0);
    return 30;
  }

  function patMountains() {
    var gap = rnd(-3, 3), n = 4;
    for (var i = 0; i < n; i++) {
      var side = i % 2 ? 1 : -1;
      var x = gap + side * rnd(4.2, 7.5);
      if (Math.abs(x - gap) < 4) x = gap + side * 4.2;
      spawnMountain(x, rnd(-1.5, 3.8), SPAWN_Z - i * 14, rnd(14, 24));
    }
    if (Math.random() < 0.6) spawnMountain(clamp(gap + rnd(-9, 9), -14, 14), rnd(-4, 1), SPAWN_Z - 60, rnd(14, 20));
    coinTrail(gap, rnd(0.5, 2.5), SPAWN_Z + 4, 10, 4, 1.6);
    return 62;
  }

  function patStorm() {
    var side = Math.random() < 0.5 ? -1 : 1;
    spawnStorm(side * rnd(1.2, 3.2), rnd(0.3, 2.2), SPAWN_Z);
    if (S.biome === 2 || Math.random() < 0.4) spawnStorm(-side * rnd(5.2, 7.5), rnd(-1.8, 3), SPAWN_Z - 22);
    coinTrail(-side * 4.2, rnd(0.5, 2), SPAWN_Z + 6, 9, 4, 0);
    return 44;
  }

  function patEnemies() {
    var tier = tierAvail();
    var count = 1 + ((diff() * 2.2 + Math.random()) | 0);
    var pool = ENEMIES.filter(function (e) { return e.tier <= tier && (tier === 1 || e.tier >= tier - 1); });
    var len = 30;
    for (var i = 0; i < count; i++) {
      var def = pick(pool);
      var x = rnd(-4.8, 4.8), y = rnd(BY0 + 0.8, BY1 - 0.6);
      var z = SPAWN_Z - i * 20;
      if (def.mode === 'giant') { x = rnd(-3.5, 3.5); y = rnd(-0.8, 2.6); z = SPAWN_Z; len = 70; }
      if (def.mode === 'sweep') x = (Math.random() < 0.5 ? -1 : 1) * (BX + 3);
      spawnEnemy(def, x, y, z);
    }
    coinTrail(rnd(-4, 4), rnd(0, 3), SPAWN_Z - 20, 6, 3.5, 2);
    return len + count * 12;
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
    if (S.bonus > 0) return patCoins();    // durante el bonus solo monedas
    if (S.portalTimer <= 0 && S.dist > 300) { S.portalTimer = rnd(60, 85); return patPortal(); }
    if (S.puTimer <= 0) { S.puTimer = rnd(13, 21); return patPower(); }
    var d = diff();
    var list = [[patCoins, 2.5], [patWall, 3], [patRings, 1.8]];
    if (S.dist > 160) list.push([patEnemies, 2.4 + d * 2]);
    if (S.dist > 220) list.push([patArch, 1.2]);
    if (S.dist > 120) list.push([patMountains, 1.5]);
    if (S.dist > 480) list.push([patStorm, S.biome === 2 ? 3.5 : 1.4]);
    var sum = 0; list.forEach(function (p) { sum += p[1]; });
    var r = Math.random() * sum;
    for (var i = 0; i < list.length; i++) { r -= list[i][1]; if (r <= 0) return list[i][0](); }
    return patCoins();
  }

  // ───────────────────────── HUD ─────────────────────────
  var hudCache = {};
  function setText(id, v) { if (hudCache[id] !== v) { hudCache[id] = v; $(id).textContent = v; } }
  function hudHearts() {
    var s = '';
    for (var i = 0; i < S.maxHearts; i++) s += i < S.hearts ? '❤️' : '<span class="off">❤️</span>';
    if (hudCache.hearts !== s + S.shield) { hudCache.hearts = s + S.shield; $('hearts').innerHTML = s; }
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
  var toastT = 0;
  function toast(msg, ms) {
    var t = $('toast'); t.textContent = msg; t.classList.add('show');
    clearTimeout(toastT); toastT = setTimeout(function () { t.classList.remove('show'); }, ms || 1400);
  }
  function hudAll() {
    hudHearts(); hudChips();
    setText('score', String(Math.floor(S.score)));
    setText('coins', String(S.coins));
    setText('dist', String(Math.floor(S.dist)));
  }

  // ───────────────────────── reglas ─────────────────────────
  function addScore(n) { S.score += n * (S.mult > 0 ? 2 : 1) * (S.bonus > 0 ? 1.5 : 1); }

  function flashRed() {
    var f = $('flash'); f.classList.add('on');
    setTimeout(function () { f.classList.remove('on'); }, 60);
  }

  function hurt() {
    if (S.invuln > 0 || S.boost > 0 || S.bonus > 0 || S.mode !== 'play') return;
    if (S.shield > 0) {
      S.shield = 0; S.invuln = 1.0; emit(P.x, P.y, 0, 0x38bdf8, 40, 6, 0.7); sfx.smash(); toast('¡Escudo roto!', 900); return;
    }
    if (S.god) { S.invuln = 1.0; return; }
    S.hearts--; S.hits++; S.invuln = 1.7; S.shake = 1;
    emit(P.x, P.y, 0, 0xf43f5e, 36, 6, 0.8); flashRed(); sfx.hit();
    if (navigator.vibrate) { try { navigator.vibrate(120); } catch (e) { /* */ } }
    if (S.hearts <= 0) gameOver();
  }

  function givePower(kind) {
    var c = PU[kind];
    sfx.power();
    emit(P.x, P.y, 0, c.color, 30, 5, 0.7);
    if (kind === 'energy') {
      if (S.hearts < S.maxHearts) { S.hearts++; toast('+1 vida', 1000); } else { addScore(150); toast('¡Energía al máximo! +150', 1000); }
    } else {
      S[kind] = c.dur;
      if (kind === 'shield') S.shield = c.dur;
      toast(c.name, 1000);
    }
  }

  function gameOver() {
    if (S.mode !== 'play') return;
    S.mode = 'dying'; S.overT = 0; sfx.over();
  }

  function finishRun() {
    S.mode = 'over';
    $('hud').classList.remove('on');
    var res = {
      t: 'over', score: Math.floor(S.score), coins: S.coins, distance: Math.floor(S.dist), enemies: S.enemies,
      hits: S.hits, duration: Math.max(1, Math.round(S.playT)), level: S.level
    };
    post(res);
  }

  // ───────────────────────── colisiones ─────────────────────────
  var up = new THREE.Vector3();
  function collide(o, dt, speed) {
    var z = o.g.position.z, x = o.g.position.x, y = o.g.position.y;
    switch (o.type) {
      case 'coin': {
        var mag = S.magnet > 0;
        if (mag && z > -26 && z < 6) {
          var dx = P.x - x, dy = P.y - y, dz = -z, d = Math.hypot(dx, dy, dz) || 1;
          if (d < 11) { var k = Math.min(1, 30 * dt / d); o.g.position.x += dx * k; o.g.position.y += dy * k; o.g.position.z += dz * k; x = o.g.position.x; y = o.g.position.y; z = o.g.position.z; }
        }
        var rr = (mag ? 1.3 : 1.15) + DR * 0.4;
        if (Math.abs(z) < 1.3 && Math.hypot(x - P.x, y - P.y) < rr) {
          S.coins++; addScore(10); sfx.coin(); emit(x, y, z, 0xfbbf24, 6, 3, 0.45);
          remove(o); return true;
        }
        break;
      }
      case 'power':
        if (Math.abs(z) < 1.6 && Math.hypot(x - P.x, y - P.y) < 1.7 + DR * 0.4) { givePower(o.kind); remove(o); return true; }
        break;
      case 'ell': {
        if (S.boost > 0 || S.bonus > 0) { if (Math.abs(z) < 3 && Math.hypot(x - P.x, y - P.y) < Math.max(o.rx, o.ry) + 1 && !o.smashed) { o.smashed = true; emit(x, y, z, 0xffffff, 24, 8, 0.7); addScore(30); sfx.smash(); remove(o); return true; } break; }
        var ex = (P.x - x) / (o.rx + DR), ey = (P.y - y) / (o.ry + DR), ez = (0 - z) / (o.rz + DR * 0.7);
        if (ex * ex + ey * ey + ez * ez < 1) { hurt(); }
        break;
      }
      case 'cone': {
        var h = (P.y - o.baseY) / o.H;
        if (h > 0 && h < 1.02) {
          var rad = o.R * (1 - Math.min(h, 1));
          if (Math.hypot(P.x - x, 0 - z) < rad + DR * 0.6) hurt();
        }
        break;
      }
      case 'ring': {
        if (Math.abs(z) < 0.9) {
          var d2 = Math.hypot(P.x - x, P.y - y);
          if (Math.abs(d2 - o.R) < o.tube + DR * 0.75) hurt();
          if (!o.done && z > -0.2 && d2 < o.R - o.tube) {
            o.done = true;
            var perfect = d2 < o.R * 0.35;
            addScore(o.kind === 'arch' ? 120 : 60);
            sfx.ring(); emit(x, y, 0, o.kind === 'arch' ? 0xa78bfa : 0x22d3ee, 24, 5, 0.6);
            if (o.g.material === M.ring) o.g.material = M.ringDone;
            if (perfect && o.kind === 'arch') toast('¡Arco perfecto!', 900);
          }
        }
        break;
      }
      case 'portal': {
        if (!o.done && z > -0.3 && z < 1.5 && Math.hypot(P.x - x, P.y - y) < o.R) {
          o.done = true; S.bonus = 6; sfx.portal(); toast('¡Portal! Lluvia de monedas', 1600);
          emit(x, y, 0, 0xc084fc, 50, 8, 0.9);
        }
        break;
      }
      case 'enemy': {
        var def = o.def;
        if (!o.counted && z > 4) { o.counted = true; S.enemies++; }
        var d3 = Math.hypot(P.x - x, P.y - y, 0 - z * 0.8);
        if (d3 < o.r + DR * 0.8) {
          if (S.boost > 0 || S.bonus > 0) {
            if (!o.counted) { o.counted = true; S.enemies++; }
            addScore(100); sfx.smash(); emit(x, y, z, 0xfacc15, 40, 9, 0.8); remove(o); return true;
          }
          hurt();
        }
        break;
      }
    }
    return false;
  }

  // ───────────────────────── bucle ─────────────────────────
  var lastT = 0, hudT = 0;
  var worldV = 0;

  function updateEnemy(o, dt, speed) {
    var def = o.def, p = o.g.position;
    o.t += dt;
    if (o.mixer) o.mixer.update(dt);
    switch (def.mode) {
      case 'chase':
        p.z += (speed + def.vz) * dt;
        if (!o.committed) {
          if (p.z > -34) o.committed = true;
          p.x = lerp(p.x, P.x, 1 - Math.exp(-def.homing * dt));
          p.y = lerp(p.y, P.y + 0.4, 1 - Math.exp(-def.homing * dt));
        }
        o.g.rotation.z = clamp((P.x - p.x) * -0.06, -0.5, 0.5);
        break;
      case 'sweep':
        p.z += speed * dt * 0.85;
        p.x += o.vx * dt;
        p.y = o.by + Math.sin(o.t * 2) * 0.6;
        o.g.rotation.y = o.vx > 0 ? -1.1 : 1.1;
        if (Math.abs(p.x) > BX + 5 && ((p.x > 0) === (o.vx > 0))) o.vx = -o.vx;
        break;
      case 'hover':
        p.z += speed * dt * 0.9;
        p.x = o.bx + Math.sin(o.t * 1.7) * 3.0;
        p.y = o.by + Math.cos(o.t * 2.3) * 1.2;
        o.g.rotation.z = Math.cos(o.t * 1.7) * 0.35;
        break;
      case 'giant':
        p.z += speed * dt * 0.55;
        p.x += Math.sin(o.t * 0.6) * 1.4 * dt;
        o.g.rotation.y = Math.sin(o.t * 0.7) * 0.25;
        break;
    }
  }

  function updateWorld(dt, speed) {
    for (var i = world.length - 1; i >= 0; i--) {
      var o = world[i], g = o.g;
      if (o.type === 'enemy') updateEnemy(o, dt, speed);
      else g.position.z += speed * dt;
      switch (o.type) {
        case 'coin': g.rotation.y += dt * 4; break;
        case 'power': o.ring.rotation.x += dt * 2; o.ring.rotation.y += dt * 1.5; g.position.y += Math.sin(S.t * 3 + g.position.x) * dt * 0.4; break;
        case 'portal': o.disc.rotation.z -= dt * 1.5; g.rotation.z += dt * 0.2; break;
        case 'ell':
          if (o.bob !== undefined) g.position.y += Math.sin(S.t * 1.2 + o.bob) * dt * 0.25;
          if (o.storm) {
            o.flash -= dt;
            if (o.flash <= 0 && g.position.z < -20) { o.flash = rnd(0.7, 2.0); o.boltT = 0.12; o.mat.emissive.setHex(0xfff3b0); }
            if (o.boltT > 0) { o.boltT -= dt; o.bolt.visible = true; if (o.boltT <= 0) { o.bolt.visible = false; o.mat.emissive.setHex(0x000000); } }
          }
          break;
      }
      if (S.mode === 'play' || S.mode === 'dying') { if (S.mode === 'play' && collide(o, dt, speed)) continue; }
      if (g.position.z > 14) {
        if (o.type === 'enemy' && !o.counted) { S.enemies++; }
        remove(o);
      }
    }
  }

  function biomeTick(dt) {
    var idx = Math.floor(S.dist / 900) % BIOMES.length;
    if (idx !== S.biome) {
      S.biome = idx;
      if (S.mode === 'play') toast(BIOMES[idx].name, 1800);
    }
    var b = BIOMES[S.biome], k = 1 - Math.exp(-0.7 * dt);
    skyU.top.value.lerp(tmpC.setHex(b.top), k);
    skyU.bot.value.lerp(tmpC.setHex(b.bot), k);
    scene.fog.color.copy(skyU.bot.value);
    mistMat.color.copy(skyU.bot.value).lerp(skyU.top.value, 0.28);
    starsMat.opacity = lerp(starsMat.opacity, b.stars, k);
    var dark = S.biome >= 2;
    sun.intensity = lerp(sun.intensity, dark ? 0.8 : 1.15, k);
  }

  function updateDragon(dt) {
    var kx = 1 - Math.exp(-9 * dt);
    var px = P.x, py = P.y;
    P.x = lerp(P.x, P.tx, kx);
    P.y = lerp(P.y, P.ty, kx);
    P.vx = (P.x - px) / Math.max(dt, 1e-3);
    P.vy = (P.y - py) / Math.max(dt, 1e-3);
    var piv = dragon.pivot;
    piv.position.set(P.x, P.y + Math.sin(S.t * 3) * 0.06, 0);
    piv.rotation.z = lerp(piv.rotation.z, clamp(-P.vx * 0.07, -0.8, 0.8), 1 - Math.exp(-8 * dt));
    piv.rotation.x = lerp(piv.rotation.x, clamp(-P.vy * 0.05, -0.5, 0.5), 1 - Math.exp(-8 * dt));
    flapU.value = Math.sin(S.t * (S.boost > 0 ? 17 : 11)) * 1.0;
    dragon.shield.visible = S.shield > 0;
    if (S.shield > 0) dragon.shield.scale.setScalar(1 + Math.sin(S.t * 6) * 0.04);
    piv.visible = !(S.invuln > 0 && S.mode === 'play' && Math.floor(S.t * 14) % 2 === 0 && S.shield <= 0);
  }

  var camBase = new THREE.Vector3(), camLook = new THREE.Vector3(), menuCam = new THREE.Vector3(2.0, 0.9, -3.0);
  var camBlend = 0;   // 0 = menú, 1 = juego
  function updateCamera(dt) {
    var tgt = (S.mode === 'menu' || S.mode === 'boot') ? 0 : 1;
    camBlend = lerp(camBlend, tgt, 1 - Math.exp(-3.2 * dt));
    var fov = (window.innerHeight > window.innerWidth ? 66 : 54) + (S.boost > 0 ? 12 : 0) + (S.bonus > 0 ? 6 : 0);
    camera.fov = lerp(camera.fov, fov, 1 - Math.exp(-5 * dt)); camera.updateProjectionMatrix();
    camBase.set(P.x * 0.55, P.y * 0.45 + 2.5, 8.6);
    camLook.set(P.x * 0.35, P.y * 0.35 + 0.4, -14);
    var a = Math.sin(S.t * 0.5) * 0.6;
    var mp = new THREE.Vector3(menuCam.x + a, menuCam.y, menuCam.z);
    var mlook = new THREE.Vector3(P.x, P.y - 0.55, 0);
    camera.position.lerpVectors(mp, camBase, camBlend);
    var look = new THREE.Vector3().lerpVectors(mlook, camLook, camBlend);
    if (S.shake > 0) { camera.position.x += rnd(-1, 1) * S.shake * 0.25; camera.position.y += rnd(-1, 1) * S.shake * 0.25; S.shake = Math.max(0, S.shake - dt * 2.2); }
    camera.lookAt(look);
    sky.position.copy(camera.position); stars.position.copy(camera.position);
    mist.position.x = camera.position.x; mist.position.z = camera.position.z;
  }

  function tick(now) {
    requestAnimationFrame(tick);
    var dt = Math.min(0.05, (now - lastT) / 1000 || 0.016);
    lastT = now;
    if (S.mode === 'paused') { renderer.render(scene, camera); return; }
    S.t += dt;

    var menuLike = S.mode === 'menu' || S.mode === 'boot';
    var speed = 0;
    if (S.mode === 'play' || S.mode === 'dying') {
      var base = 18 + 26 * diff();
      if (S.boost > 0) base *= 1.75; else if (S.bonus > 0) base *= 1.3;
      speed = base * S.slow;
      if (S.mode === 'dying') {
        S.overT += dt; S.slow = Math.max(0.15, S.slow - dt * 1.4);
        P.ty -= dt * 3; piv(dt);
        if (S.overT > 1.6) finishRun();
      }
      var ddt = dt * (S.mode === 'dying' ? S.slow : 1);
      if (S.mode === 'play') {
        S.playT += dt;
        S.travel += speed * dt; S.dist = S.travel / 3.2;
        S.score += speed * dt / 3.2 * (S.mult > 0 ? 2 : 1);
        ['invuln', 'shield', 'magnet', 'mult', 'boost', 'bonus'].forEach(function (k) { if (S[k] > 0) S[k] = Math.max(0, S[k] - dt); });
        S.puTimer -= dt; S.portalTimer -= dt;
        S.spawnCursor -= speed * dt;
        if (S.spawnCursor <= 0) {
          var len = nextPattern();
          var gap = lerp(70, 30, diff());
          if (S.bonus > 0) gap = 18;
          S.spawnCursor += len + gap;
        }
        if (S.bonus > 0 && ((S.t * 4) | 0) !== (((S.t - dt) * 4) | 0)) {
          spawnCoin(clamp(P.x + rnd(-2, 2), -BX, BX), clamp(P.y + rnd(-1.5, 1.5), BY0, BY1), SPAWN_Z * 0.45);
        }
        if (S.playT > 4 && S.playT < 4.1) $('hint').classList.remove('show');
        // fuerza que impulsa el desvío del Impulso
      }
      updateWorld(ddt, speed);
      worldV = speed;
      if (S.mode === 'play' && hudT < now - 90) { hudT = now; hudAll(); }
    } else {
      speed = 4;
      worldV = 4;
      updateWorld(dt, 0);
    }

    // Decoración y polvo
    var sv = menuLike ? 4 : speed;
    for (var i = 0; i < deco.length; i++) {
      var d = deco[i]; d.position.z += sv * dt * 0.5;
      if (d.position.z > 40) { d.position.z = -320; }
    }
    var sp = sGeo.attributes.position.array;
    for (var j = 0; j < NS; j++) {
      sp[j * 3 + 2] += sv * dt * 1.0;
      if (sp[j * 3 + 2] > 10) { sp[j * 3 + 2] = -170; sp[j * 3] = rnd(-30, 30); sp[j * 3 + 1] = rnd(-12, 14); }
    }
    sGeo.attributes.position.needsUpdate = true;
    dust.material.opacity = menuLike ? 0.25 : 0.55;

    // Estela del dragón
    if (S.mode === 'play' || menuLike) {
      var c = S.boost > 0 ? 0xfacc15 : S.level >= 4 ? 0xa78bfa : 0x7dd3fc;
      if (Math.random() < 0.7) emit(P.x + rnd(-0.3, 0.3), P.y - 0.1 + rnd(-0.2, 0.2), 0.8, c, 1, 0.5, 0.28);
    }
    updateParticles(dt, worldV);

    updateDragon(dt);
    biomeTick(dt);
    updateCamera(dt);
    renderer.render(scene, camera);
  }
  function piv(dt) { dragon.pivot.rotation.z += dt * 4; dragon.pivot.rotation.x += dt * 2; }

  // ───────────────────────── entrada táctil / teclado ─────────────────────────
  var drag = null, keys = {};
  function tdx() { return BX * 2.7; }
  canvas.addEventListener('pointerdown', function (e) {
    drag = { x: e.clientX, y: e.clientY, tx: P.tx, ty: P.ty };
    try { canvas.setPointerCapture(e.pointerId); } catch (er) { /* */ }
    audio();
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
  window.addEventListener('keydown', function (e) { keys[e.key.toLowerCase()] = true; });
  window.addEventListener('keyup', function (e) { keys[e.key.toLowerCase()] = false; });
  setInterval(function () {
    if (S.mode !== 'play') return;
    var dx = (keys.arrowright || keys.d ? 1 : 0) - (keys.arrowleft || keys.a ? 1 : 0);
    var dy = (keys.arrowup || keys.w ? 1 : 0) - (keys.arrowdown || keys.s ? 1 : 0);
    if (dx || dy) { P.tx = clamp(P.tx + dx * 0.25, -BX, BX); P.ty = clamp(P.ty + dy * 0.18, BY0, BY1); }
  }, 16);
  $('pauseBtn').addEventListener('click', function () { if (S.mode === 'play') post({ t: 'pause' }); });

  // ───────────────────────── API para Flutter ─────────────────────────
  function clearWorld() { world.slice().forEach(remove); }

  TG.start = function (cfg) {
    cfg = cfg || {};
    clearWorld();
    S.level = clamp(cfg.level || 1, 1, 6);
    bests.best = cfg.best || 0;
    muted = !!cfg.muted;
    applyLevel();
    S.mode = 'play'; S.playT = 0; S.travel = 0; S.dist = 0; S.score = 0; S.coins = 0; S.enemies = 0; S.hits = 0;
    S.hearts = S.maxHearts; S.invuln = 1.2; S.shield = 0; S.magnet = 0; S.mult = 0; S.boost = 0; S.bonus = 0;
    S.slow = 1; S.shake = 0; S.spawnCursor = 30; S.puTimer = 12; S.portalTimer = 55; S.biome = 0; S.overT = 0;
    P.x = P.tx = 0; P.y = P.ty = 0.6; P.vx = P.vy = 0;
    dragon.pivot.rotation.set(0, 0, 0);
    hudCache = {};
    $('lvl').textContent = '🐉 Nv. ' + S.level;
    $('hud').classList.add('on');
    $('hint').classList.add('show');
    hudAll();
    audio();
    toast(BIOMES[0].name, 1600);
  };
  TG.pause = function () { if (S.mode === 'play') { S.prevMode = 'play'; S.mode = 'paused'; } };
  TG.resume = function () { if (S.mode === 'paused') { S.mode = 'play'; lastT = performance.now(); } };
  TG.menu = function (level) {
    clearWorld();
    S.level = clamp(level || S.level, 1, 6);
    applyLevel();
    S.mode = 'menu'; S.slow = 1; S.hearts = S.maxHearts;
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
  TG.debug = {
    enemy: function (key, x, y, z) { var d = ENEMIES.filter(function (e) { return e.key === key; })[0]; return spawnEnemy(d, x, y, z); },
    obstacle: function (kind, x, y, z) {
      if (kind === 'cloud') spawnCloud(x, y, z, 2.2, false); else if (kind === 'dark') spawnCloud(x, y, z, 2.2, true);
      else if (kind === 'island') spawnIsland(x, y, z, 2.4); else if (kind === 'mountain') spawnMountain(x, y, z, 18);
      else if (kind === 'arch') spawnRing(x, y, z, 4.6, 0.55, M.arch, 'arch'); else if (kind === 'ring') spawnRing(x, y, z, 2.5, 0.22, M.ring, 'ring');
      else if (kind === 'storm') spawnStorm(x, y, z); else if (kind === 'portal') spawnPortal(x, y, z);
      else if (kind === 'coin') spawnCoin(x, y, z); else spawnPower(kind, x, y, z);
    }
  };
  TG.snapshot = function () { return { mode: S.mode, score: S.score, dist: S.dist, coins: S.coins, hearts: S.hearts, enemies: S.enemies, objects: world.length }; };

  // ───────────────────────── arranque ─────────────────────────
  S.mode = 'boot';
  loadAll(function () {
    buildDragon();
    applyLevel();
    S.mode = 'menu';
    post({ t: 'ready' });
  });
  requestAnimationFrame(tick);
})();
