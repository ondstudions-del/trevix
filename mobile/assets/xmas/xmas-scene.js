/*
 * TREVIX · Regalos de Navidad 🎄 — escena 3D compartida (web y app).
 * Requiere THREE r147 global + THREE.GLTFLoader. Sin dependencias extra.
 *
 *   const scene = XmasScene.create(canvas, { modelsBase, gifts, onGiftTap, onReady, onProgress, quality });
 *   scene.setGifts(list) · scene.addGifts(list) · scene.openGift(id) → Promise · scene.focusGift(id) · scene.dispose()
 *
 * Cada regalo: { id, hex, color, scale, texture, bow, status: 'pending'|'opened', mine }.
 * Calidad adaptativa: arranca según el equipo y baja sola si los FPS caen (pixel ratio, nieve, sombras).
 */
(function (global) {
  'use strict';

  const TAU = Math.PI * 2;
  const DEFAULT_MODELS = {
    tree: 'tree.glb',
    snowman: 'snowman.glb',
    stack: 'gift_stack.glb',
    presents: 'gift_presents.glb',
    wrapped: 'gift_wrapped.glb',
    blue: 'gift_blue.glb',
    box: 'gift_box.glb',
  };

  function pickQuality() {
    const mem = navigator.deviceMemory || 4;
    const cores = navigator.hardwareConcurrency || 4;
    const dpr = global.devicePixelRatio || 1;
    if (mem <= 2 || cores <= 4) return 'low';
    if (mem >= 6 && cores >= 8 && dpr >= 2) return 'high';
    return 'medium';
  }

  const QUALITY = {
    // detail: cuántos regalos (los más nuevos) llevan moño completo; el resto usa la versión ligera (menos draw calls).
    low: { dpr: 1, snow: 260, lights: 70, shadows: false, antialias: false, stars: 160, detail: 30, fps: 30 },
    medium: { dpr: 1.5, snow: 650, lights: 110, shadows: false, antialias: true, stars: 320, detail: 70, fps: 60 },
    high: { dpr: 2, snow: 1100, lights: 150, shadows: true, antialias: true, stars: 520, detail: 140, fps: 60 },
  };

  // ───────────── texturas de papel (canvas, cacheadas) ─────────────

  const texCache = new Map();
  function paperTexture(kind, hex) {
    const key = kind + hex;
    if (texCache.has(key)) return texCache.get(key);
    const c = document.createElement('canvas');
    c.width = c.height = 128;
    const g = c.getContext('2d');
    const base = new THREE.Color(hex);
    const css = '#' + base.getHexString();
    if (kind === 'arcoiris') {
      const cols = ['#F43F5E', '#F59E0B', '#FACC15', '#10B981', '#22D3EE', '#2563EB', '#8B5CF6'];
      cols.forEach((col, i) => { g.fillStyle = col; g.fillRect(0, (i * 128) / cols.length, 128, 128 / cols.length + 1); });
    } else if (kind === 'aurora') {
      const gr = g.createLinearGradient(0, 0, 128, 128);
      gr.addColorStop(0, '#22D3EE'); gr.addColorStop(0.5, '#8B5CF6'); gr.addColorStop(1, '#10B981');
      g.fillStyle = gr; g.fillRect(0, 0, 128, 128);
    } else {
      g.fillStyle = css; g.fillRect(0, 0, 128, 128);
    }
    const light = base.getHSL({ h: 0, s: 0, l: 0 }).l < 0.5;
    const ink = light ? 'rgba(255,255,255,0.55)' : 'rgba(0,0,0,0.28)';
    if (kind === 'navideno') {
      g.strokeStyle = ink; g.lineWidth = 2;
      for (let y = 16; y < 128; y += 32) {
        for (let x = 16; x < 128; x += 32) {
          const ox = (y / 32) % 2 ? 16 : 0;
          snowflake(g, x + ox, y, 7);
        }
      }
    } else if (kind === 'especial') {
      g.fillStyle = light ? 'rgba(255,215,90,0.85)' : 'rgba(120,80,0,0.6)';
      for (let i = 0; i < 14; i++) star2d(g, (i * 37) % 128, (i * 53) % 128, 6 + (i % 3) * 2);
    } else if (kind === 'brillante' || kind === 'holografico') {
      const gr = g.createLinearGradient(0, 0, 128, 128);
      gr.addColorStop(0, 'rgba(255,255,255,0.0)'); gr.addColorStop(0.45, 'rgba(255,255,255,0.28)'); gr.addColorStop(0.55, 'rgba(255,255,255,0.0)');
      g.fillStyle = gr; g.fillRect(0, 0, 128, 128);
    }
    const t = new THREE.CanvasTexture(c);
    t.encoding = THREE.sRGBEncoding;
    t.anisotropy = 2;
    texCache.set(key, t);
    return t;
  }

  function snowflake(g, x, y, r) {
    for (let k = 0; k < 6; k++) {
      const a = (k * Math.PI) / 3;
      g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a) * r, y + Math.sin(a) * r); g.stroke();
    }
  }

  function star2d(g, x, y, r) {
    g.beginPath();
    for (let k = 0; k < 10; k++) {
      const a = -Math.PI / 2 + (k * Math.PI) / 5;
      const rr = k % 2 ? r * 0.45 : r;
      g.lineTo(x + Math.cos(a) * rr, y + Math.sin(a) * rr);
    }
    g.closePath(); g.fill();
  }

  // ───────────── geometrías compartidas ─────────────

  let GEO = null;
  function geos() {
    if (GEO) return GEO;
    GEO = {
      box: new THREE.BoxGeometry(1, 1, 1),
      lid: new THREE.BoxGeometry(1.08, 0.18, 1.08),
      ribbon: new THREE.BoxGeometry(1, 1, 1),
      loop: new THREE.TorusGeometry(0.075, 0.025, 8, 16),
      knot: new THREE.SphereGeometry(0.04, 12, 10),
      tail: new THREE.BoxGeometry(0.04, 0.18, 0.012),
      bulb: new THREE.SphereGeometry(0.028, 8, 6),
      ornament: new THREE.SphereGeometry(0.075, 14, 10),
    };
    return GEO;
  }

  const matCache = new Map();
  function paperMaterial(color, hex, texture) {
    const key = color + '|' + texture;
    if (matCache.has(key)) return matCache.get(key);
    const special = color === 'arcoiris' || color === 'aurora';
    const map = special ? paperTexture(color, hex) : (['navideno', 'especial', 'brillante', 'holografico'].includes(texture) ? paperTexture(texture, hex) : null);
    const p = { color: map ? 0xffffff : new THREE.Color(hex), map };
    let m;
    switch (texture) {
      case 'mate': m = new THREE.MeshStandardMaterial({ ...p, roughness: 0.92, metalness: 0 }); break;
      case 'metalizado': m = new THREE.MeshStandardMaterial({ ...p, roughness: 0.22, metalness: 0.85 }); break;
      case 'holografico': m = new THREE.MeshStandardMaterial({ ...p, roughness: 0.18, metalness: 0.55, emissive: new THREE.Color(0x221133) }); m.userData.holo = true; break;
      case 'brillante': m = new THREE.MeshStandardMaterial({ ...p, roughness: 0.2, metalness: 0.15 }); break;
      default: m = new THREE.MeshStandardMaterial({ ...p, roughness: 0.55, metalness: 0.05 });
    }
    if (special && map) m.color = new THREE.Color(0xffffff);
    matCache.set(key, m);
    return m;
  }

  function ribbonColor(color) {
    if (color === 'dorado' || color === 'arcoiris') return 0xffffff;
    if (color === 'blanco' || color === 'plateado') return 0xd62828;
    if (color === 'rojo' || color === 'verde' || color === 'negro') return 0xf2c14e;
    return 0xfafafa;
  }

  const ribbonMats = new Map();
  function ribbonMaterial(hex, shiny) {
    const key = hex + (shiny ? 's' : '');
    if (!ribbonMats.has(key)) {
      ribbonMats.set(key, new THREE.MeshStandardMaterial({
        color: hex, roughness: shiny ? 0.15 : 0.45, metalness: shiny ? 0.8 : 0.2,
        emissive: shiny ? new THREE.Color(hex).multiplyScalar(0.25) : new THREE.Color(0),
      }));
    }
    return ribbonMats.get(key);
  }

  /** Regalo procedural con color, tamaño, papel y moño. lite omite lazos y colas (para árboles con muchos regalos). */
  function buildGift(g, lite) {
    const G = geos();
    const s = 0.34 * (g.scale || 1);
    const group = new THREE.Group();
    group.userData.giftId = g.id;
    const body = new THREE.Mesh(G.box, paperMaterial(g.color, g.hex || '#D62828', g.texture));
    body.scale.set(s, s * 0.86, s);
    body.position.y = (s * 0.86) / 2;
    body.castShadow = !lite;
    group.add(body);

    const lid = new THREE.Group();
    const lidMesh = new THREE.Mesh(G.lid, body.material);
    lidMesh.scale.set(s, s, s);
    lid.add(lidMesh);
    lid.position.y = s * 0.86 + s * 0.06;
    group.add(lid);
    group.userData.lid = lid;

    const premium = g.bow === 'premium' || g.bow === 'brillante';
    const rib = ribbonMaterial(g.bow === 'premium' ? 0xf5c542 : g.bow === 'navideno' ? 0x1f8a4c : ribbonColor(g.color), premium);
    const w = s * 0.16;
    const r1 = new THREE.Mesh(G.ribbon, rib); r1.scale.set(s * 1.01, s * 0.87, w); r1.position.y = (s * 0.86) / 2; group.add(r1);
    const r2 = new THREE.Mesh(G.ribbon, rib); r2.scale.set(w, s * 0.87, s * 1.01); r2.position.y = (s * 0.86) / 2; group.add(r2);
    const lr1 = new THREE.Mesh(G.ribbon, rib); lr1.scale.set(s * 1.09, s * 0.2, w); lid.add(lr1);
    const lr2 = new THREE.Mesh(G.ribbon, rib); lr2.scale.set(w, s * 0.2, s * 1.09); lid.add(lr2);

    const bow = new THREE.Group();
    const loops = lite ? 0 : g.bow === 'doble' || g.bow === 'premium' ? 4 : 2;
    for (let i = 0; i < loops; i++) {
      const l = new THREE.Mesh(G.loop, g.bow === 'navideno' && i % 2 ? ribbonMaterial(0xd62828, false) : rib);
      const a = (i / loops) * TAU + (loops === 2 ? 0 : Math.PI / 4);
      l.position.set(Math.cos(a) * 0.07, 0.07, Math.sin(a) * 0.07);
      l.rotation.set(0, -a, 0.9);
      l.scale.set(1.15, 0.75, 1);
      bow.add(l);
    }
    const knotMat = g.bow === 'navideno' ? ribbonMaterial(0xd62828, true) : g.bow === 'premium'
      ? new THREE.MeshStandardMaterial({ color: 0xe0f2fe, emissive: 0x22d3ee, emissiveIntensity: 0.6, roughness: 0.05, metalness: 0.3 })
      : rib;
    const knot = new THREE.Mesh(G.knot, knotMat); knot.position.y = 0.05; bow.add(knot);
    if (!lite && (g.bow === 'elegante' || g.bow === 'premium')) {
      for (const side of [-1, 1]) {
        const t = new THREE.Mesh(G.tail, rib);
        t.position.set(side * 0.05, 0, 0.08);
        t.rotation.set(0.5, 0, side * 0.55);
        bow.add(t);
      }
    }
    bow.scale.setScalar((s / 0.34) * (g.bow === 'premium' ? 1.25 : 1));
    bow.position.y = s * 0.1;
    lid.add(bow);
    if (g.status === 'opened') {
      lid.position.y += s * 0.45;
      lid.rotation.z = 0.5;
    }
    // Las piezas no se mueven respecto al regalo: matrices fijas (solo la tapa se anima al abrir).
    group.traverse((n) => {
      if (n === group || n === lid) return;
      n.updateMatrix();
      n.matrixAutoUpdate = false;
    });
    group.userData.radius = s * 0.75;
    group.userData.height = s * 1.2;
    return group;
  }

  // ───────────── escena ─────────────

  function create(canvas, opts) {
    opts = opts || {};
    let qName = opts.quality || pickQuality();
    let Q = QUALITY[qName];
    const base = (opts.modelsBase || '').replace(/\/?$/, '/');
    const models = Object.assign({}, DEFAULT_MODELS, opts.models || {});

    const renderer = new THREE.WebGLRenderer({ canvas, antialias: Q.antialias, alpha: false, powerPreference: 'high-performance' });
    renderer.outputEncoding = THREE.sRGBEncoding;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.05;
    renderer.shadowMap.enabled = Q.shadows;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    const setDpr = () => renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, Q.dpr));
    setDpr();

    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x070b1a);
    scene.fog = new THREE.FogExp2(0x070b1a, 0.045);

    const camera = new THREE.PerspectiveCamera(42, 1, 0.1, 120);
    const view = { yaw: -0.35, pitch: 0.22, dist: 8.2, targetY: 1.5, minDist: 3.2, maxDist: 13 };

    // Luces
    scene.add(new THREE.HemisphereLight(0x9fb4ff, 0x1a1030, 0.55));
    const key = new THREE.DirectionalLight(0xfff1d6, 0.9);
    key.position.set(4, 8, 5);
    key.castShadow = Q.shadows;
    key.shadow.mapSize.set(1024, 1024);
    key.shadow.camera.left = -5; key.shadow.camera.right = 5; key.shadow.camera.top = 5; key.shadow.camera.bottom = -5;
    scene.add(key);
    const warm = new THREE.PointLight(0xffb347, 1.2, 9, 2);
    warm.position.set(0, 3.6, 0);
    scene.add(warm);
    const fill = new THREE.PointLight(0x7c3aed, 0.6, 12, 2);
    fill.position.set(-4, 2, -3);
    scene.add(fill);

    const world = new THREE.Group();
    scene.add(world);

    // Suelo nevado
    const ground = new THREE.Mesh(
      new THREE.CircleGeometry(9, 48),
      new THREE.MeshStandardMaterial({ color: 0xe8eefc, roughness: 0.95, metalness: 0 })
    );
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    world.add(ground);

    // Estrellas al fondo
    const starGeo = new THREE.BufferGeometry();
    const sp = new Float32Array(Q.stars * 3);
    for (let i = 0; i < Q.stars; i++) {
      const a = Math.random() * TAU, e = Math.random() * 0.9 + 0.1, r = 40 + Math.random() * 20;
      sp[i * 3] = Math.cos(a) * Math.cos(e) * r; sp[i * 3 + 1] = Math.sin(e) * r; sp[i * 3 + 2] = Math.sin(a) * Math.cos(e) * r;
    }
    starGeo.setAttribute('position', new THREE.BufferAttribute(sp, 3));
    const stars = new THREE.Points(starGeo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.18, sizeAttenuation: true, fog: false }));
    scene.add(stars);

    // Nieve
    let snow = null;
    function buildSnow(count) {
      if (snow) { scene.remove(snow); snow.geometry.dispose(); }
      const geo = new THREE.BufferGeometry();
      const pos = new Float32Array(count * 3);
      const speed = new Float32Array(count);
      for (let i = 0; i < count; i++) {
        pos[i * 3] = (Math.random() - 0.5) * 18; pos[i * 3 + 1] = Math.random() * 10; pos[i * 3 + 2] = (Math.random() - 0.5) * 18;
        speed[i] = 0.25 + Math.random() * 0.55;
      }
      geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
      geo.userData.speed = speed;
      snow = new THREE.Points(geo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.07, transparent: true, opacity: 0.9, depthWrite: false }));
      scene.add(snow);
    }
    buildSnow(Q.snow);

    // Árbol (GLB) + respaldo procedural mientras carga
    const treeGroup = new THREE.Group();
    world.add(treeGroup);
    const TREE_H = 3.4;
    const fallback = new THREE.Group();
    const leafMat = new THREE.MeshStandardMaterial({ color: 0x1f6f43, roughness: 0.8 });
    for (let i = 0; i < 4; i++) {
      const c = new THREE.Mesh(new THREE.ConeGeometry(1.35 - i * 0.28, 1.2, 18), leafMat);
      c.position.y = 0.75 + i * 0.68;
      fallback.add(c);
    }
    const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.2, 0.5, 10), new THREE.MeshStandardMaterial({ color: 0x5b3a1e }));
    trunk.position.y = 0.25;
    fallback.add(trunk);
    treeGroup.add(fallback);

    // Estrella
    const starShape = new THREE.Shape();
    for (let k = 0; k < 10; k++) {
      const a = Math.PI / 2 + (k * Math.PI) / 5;
      const rr = k % 2 ? 0.11 : 0.26;
      k === 0 ? starShape.moveTo(Math.cos(a) * rr, Math.sin(a) * rr) : starShape.lineTo(Math.cos(a) * rr, Math.sin(a) * rr);
    }
    const topStar = new THREE.Mesh(
      new THREE.ExtrudeGeometry(starShape, { depth: 0.07, bevelEnabled: true, bevelSize: 0.02, bevelThickness: 0.02, bevelSegments: 1 }),
      new THREE.MeshStandardMaterial({ color: 0xffd54a, emissive: 0xffb300, emissiveIntensity: 1.1, metalness: 0.6, roughness: 0.25 })
    );
    topStar.position.set(0, TREE_H + 0.18, -0.035);
    world.add(topStar);
    const starLight = new THREE.PointLight(0xffd54a, 1.4, 5, 2);
    starLight.position.copy(topStar.position);
    world.add(starLight);

    // Luces del árbol (instanciadas, en espiral) y bolas
    const G = geos();
    let bulbs = null;
    const bulbPalette = [0xff4d6d, 0xffd166, 0x06d6a0, 0x4cc9f0, 0xf72585, 0xffffff].map((h) => new THREE.Color(h));
    function buildLights(count) {
      if (bulbs) world.remove(bulbs);
      bulbs = new THREE.InstancedMesh(G.bulb, new THREE.MeshBasicMaterial({ toneMapped: false }), count);
      const m = new THREE.Matrix4();
      for (let i = 0; i < count; i++) {
        const t = i / count;
        const y = 0.55 + t * (TREE_H - 0.75);
        const r = (1 - t) * 1.08 + 0.1;
        const a = t * TAU * 7.5;
        m.setPosition(Math.cos(a) * r, y, Math.sin(a) * r);
        bulbs.setMatrixAt(i, m);
        bulbs.setColorAt(i, bulbPalette[i % bulbPalette.length]);
      }
      bulbs.instanceColor.needsUpdate = true;
      world.add(bulbs);
    }
    buildLights(Q.lights);

    const ornamentColors = [0xd62828, 0xf2c14e, 0x2563eb, 0xc0c7d0, 0x7c3aed];
    const ornaments = new THREE.InstancedMesh(G.ornament, new THREE.MeshStandardMaterial({ roughness: 0.15, metalness: 0.75 }), 34);
    {
      const m = new THREE.Matrix4();
      for (let i = 0; i < 34; i++) {
        const t = (i * 0.618) % 1;
        const y = 0.6 + t * (TREE_H - 1.0);
        const r = (1 - (y / TREE_H)) * 1.3 + 0.08;
        const a = i * 2.39996;
        m.setPosition(Math.cos(a) * r, y, Math.sin(a) * r);
        ornaments.setMatrixAt(i, m);
        ornaments.setColorAt(i, new THREE.Color(ornamentColors[i % ornamentColors.length]));
      }
      ornaments.instanceColor.needsUpdate = true;
    }
    world.add(ornaments);

    // Modelos GLB
    const loader = new THREE.GLTFLoader();
    const glbCache = {};
    let loaded = 0;
    const toLoad = ['tree', 'snowman', 'presents', 'stack', 'wrapped', 'blue', 'box'];
    function normalize(obj, height) {
      const box = new THREE.Box3().setFromObject(obj);
      const size = new THREE.Vector3(); box.getSize(size);
      const s = height / (size.y || 1);
      obj.scale.multiplyScalar(s);
      const b2 = new THREE.Box3().setFromObject(obj);
      obj.position.y -= b2.min.y;
      const cx = (b2.min.x + b2.max.x) / 2, cz = (b2.min.z + b2.max.z) / 2;
      obj.position.x -= cx; obj.position.z -= cz;
      obj.traverse((n) => { if (n.isMesh) { n.castShadow = Q.shadows; n.receiveShadow = true; } });
      const wrap = new THREE.Group(); wrap.add(obj);
      return wrap;
    }
    const DECOR = {
      snowman: { h: 1.5, pos: [3.1, 0, 1.3], rot: -0.6 },
      presents: { h: 0.75, pos: [-2.9, 0, 1.5], rot: 0.4 },
      stack: { h: 0.85, pos: [2.3, 0, -2.4], rot: 0.2 },
      wrapped: { h: 0.5, pos: [-3.1, 0, -0.8], rot: 1.1 },
      blue: { h: 0.4, pos: [0.7, 0, 3.1], rot: 0.3 },
      box: { h: 0.38, pos: [-1.3, 0, -3.0], rot: -0.4 },
    };
    function progress() {
      if (opts.onProgress) opts.onProgress(loaded / toLoad.length);
    }
    const ready = Promise.all(toLoad.map((k) => new Promise((resolve) => {
      loader.load(base + models[k], (gltf) => {
        const obj = gltf.scene;
        if (k === 'tree') {
          const t = normalize(obj, TREE_H);
          treeGroup.remove(fallback);
          treeGroup.add(t);
          // El modelo ya trae estrella y bolas: se dejan solo el brillo y las luces.
          topStar.visible = false;
          ornaments.visible = false;
          starLight.position.y = TREE_H - 0.15;
        } else if (DECOR[k]) {
          const d = DECOR[k];
          const t = normalize(obj, d.h);
          t.position.set(d.pos[0], d.pos[1], d.pos[2]);
          t.rotation.y = d.rot;
          world.add(t);
          glbCache[k] = t;
        }
        loaded++; progress(); resolve();
      }, undefined, () => { loaded++; progress(); resolve(); });
    })));

    // Regalos
    const giftsGroup = new THREE.Group();
    world.add(giftsGroup);
    const giftObjs = new Map();
    let giftList = [];

    function slot(i) {
      // Anillos alrededor del tronco; al llenarse, se apilan.
      const rings = [{ r: 1.0, n: 10 }, { r: 1.45, n: 14 }, { r: 1.9, n: 18 }, { r: 2.35, n: 22 }];
      const per = rings.reduce((a, b) => a + b.n, 0);
      const layer = Math.floor(i / per);
      let k = i % per, ring = 0;
      while (k >= rings[ring].n) { k -= rings[ring].n; ring++; }
      const R = rings[ring];
      const a = (k / R.n) * TAU + ring * 0.37 + layer * 0.21;
      const jitter = ((i * 9301 + 49297) % 233280) / 233280;
      return { x: Math.cos(a) * (R.r + (jitter - 0.5) * 0.12), z: Math.sin(a) * (R.r + (jitter - 0.5) * 0.12), layer, rot: jitter * TAU };
    }

    const layerHeights = [];
    function placeAll() {
      layerHeights.length = 0;
      giftList.forEach((g, i) => {
        const o = giftObjs.get(g.id);
        if (!o) return;
        const s = slot(i);
        const y = s.layer * 0.36;
        o.position.set(s.x, y, s.z);
        o.rotation.y = s.rot;
        o.userData.home = o.position.clone();
      });
    }

    function setGifts(list) {
      giftList = (list || []).slice().reverse();
      const keep = new Set(giftList.map((g) => g.id));
      for (const [id, o] of giftObjs) {
        if (!keep.has(id)) { giftsGroup.remove(o); giftObjs.delete(id); }
      }
      for (const g of giftList) {
        if (giftObjs.has(g.id)) continue;
        const o = buildGift(g, giftObjs.size >= Q.detail);
        o.userData.gift = g;
        giftObjs.set(g.id, o);
        giftsGroup.add(o);
      }
      placeAll();
    }

    const anims = [];
    function tween(dur, fn, ease) {
      return new Promise((resolve) => anims.push({ t: 0, dur, fn, ease: ease || ((x) => x), resolve }));
    }
    const easeOutBack = (x) => 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);
    const easeOutCubic = (x) => 1 - Math.pow(1 - x, 3);

    function addGifts(list) {
      const fresh = (list || []).filter((g) => !giftObjs.has(g.id));
      giftList = giftList.concat(fresh);
      fresh.forEach((g, i) => {
        const o = buildGift(g, giftObjs.size >= Q.detail);
        o.userData.gift = g;
        giftObjs.set(g.id, o);
        giftsGroup.add(o);
      });
      placeAll();
      fresh.forEach((g, i) => {
        const o = giftObjs.get(g.id);
        const home = o.userData.home.clone();
        o.position.y = home.y + 5 + i * 0.4;
        o.scale.setScalar(0.01);
        setTimeout(() => {
          tween(900, (t) => {
            o.position.y = home.y + (1 - easeOutCubic(t)) * (5 + i * 0.4);
            o.scale.setScalar(Math.max(0.01, easeOutBack(Math.min(1, t * 1.4))));
          });
          sparkle(home, 0xffd54a);
        }, i * 140);
      });
    }

    // Chispas / confeti
    const bursts = [];
    function sparkle(at, color, count) {
      count = count || (qName === 'low' ? 24 : 60);
      const geo = new THREE.BufferGeometry();
      const pos = new Float32Array(count * 3);
      const vel = [];
      for (let i = 0; i < count; i++) {
        pos[i * 3] = at.x; pos[i * 3 + 1] = at.y + 0.3; pos[i * 3 + 2] = at.z;
        const a = Math.random() * TAU, u = Math.random() * 0.9 + 0.3;
        vel.push(new THREE.Vector3(Math.cos(a) * u, 1.2 + Math.random() * 1.8, Math.sin(a) * u));
      }
      geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
      const mat = new THREE.PointsMaterial({ color, size: 0.09, transparent: true, opacity: 1, depthWrite: false, toneMapped: false });
      const pts = new THREE.Points(geo, mat);
      world.add(pts);
      bursts.push({ pts, vel, life: 0 });
    }

    function confetti(at) {
      [0xf43f5e, 0xffd54a, 0x22d3ee, 0x8b5cf6, 0x10b981].forEach((c) => sparkle(at, c, qName === 'low' ? 16 : 40));
    }

    /** Animación de apertura: el regalo viene al frente, tiembla, salta la tapa y explota confeti. */
    async function openGift(id) {
      const o = giftObjs.get(id);
      if (!o) return;
      const g = o.userData.gift;
      focusing = true;
      const from = o.position.clone();
      const front = new THREE.Vector3(Math.sin(view.yaw) * 2.6, 0.2, Math.cos(view.yaw) * 2.6);
      world.worldToLocal(front);
      const startScale = o.scale.x;
      await tween(700, (t) => {
        const e = easeOutCubic(t);
        o.position.lerpVectors(from, front, e);
        o.position.y = from.y + Math.sin(e * Math.PI) * 0.8 + e * 0.2;
        o.scale.setScalar(startScale * (1 + e * 0.9));
      });
      await tween(650, (t) => {
        o.rotation.z = Math.sin(t * 40) * 0.08 * (1 - t);
        o.rotation.x = Math.cos(t * 37) * 0.05 * (1 - t);
      });
      const lid = o.userData.lid;
      const lidY = lid.position.y;
      confetti(o.position);
      warm.intensity = 3.5;
      await tween(700, (t) => {
        const e = easeOutCubic(t);
        lid.position.y = lidY + e * 0.9;
        lid.rotation.z = e * 1.1;
        lid.rotation.x = e * 0.4;
        warm.intensity = 3.5 - e * 2.3;
      });
      g.status = 'opened';
      setTimeout(() => {
        tween(900, (t) => {
          const e = easeOutCubic(t);
          o.position.lerpVectors(front, o.userData.home, e);
          o.scale.setScalar(startScale * (1.9 - e * 0.9));
          lid.position.y = lidY + 0.9 - e * 0.75;
        }).then(() => { focusing = false; });
      }, 1400);
    }

    function focusGift(id) {
      const o = giftObjs.get(id);
      if (!o) return;
      sparkle(o.position, 0xffffff, 30);
    }

    // Controles táctiles: arrastrar gira, pellizcar acerca, tocar elige regalo.
    let focusing = false;
    const pointers = new Map();
    let pinchStart = 0, distStart = view.dist, moved = 0, lastTap = 0, idle = 0;
    function onDown(e) {
      canvas.setPointerCapture && canvas.setPointerCapture(e.pointerId);
      pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      moved = 0; idle = 0;
      if (pointers.size === 2) {
        const [a, b] = [...pointers.values()];
        pinchStart = Math.hypot(a.x - b.x, a.y - b.y);
        distStart = view.dist;
      }
    }
    function onMove(e) {
      const p = pointers.get(e.pointerId);
      if (!p) return;
      const dx = e.clientX - p.x, dy = e.clientY - p.y;
      p.x = e.clientX; p.y = e.clientY;
      moved += Math.abs(dx) + Math.abs(dy);
      if (pointers.size === 1) {
        view.yaw -= dx * 0.008;
        view.pitch = Math.max(-0.05, Math.min(0.75, view.pitch + dy * 0.004));
      } else if (pointers.size === 2) {
        const [a, b] = [...pointers.values()];
        const d = Math.hypot(a.x - b.x, a.y - b.y);
        if (pinchStart > 0) view.dist = Math.max(view.minDist, Math.min(view.maxDist, distStart * (pinchStart / d)));
      }
    }
    const ray = new THREE.Raycaster();
    function onUp(e) {
      pointers.delete(e.pointerId);
      if (moved < 8 && pointers.size === 0 && Date.now() - lastTap > 250) {
        lastTap = Date.now();
        const r = canvas.getBoundingClientRect();
        const ndc = new THREE.Vector2(((e.clientX - r.left) / r.width) * 2 - 1, -((e.clientY - r.top) / r.height) * 2 + 1);
        ray.setFromCamera(ndc, camera);
        const hit = ray.intersectObjects(giftsGroup.children, true)[0];
        if (hit) {
          let o = hit.object;
          while (o && o.userData.giftId === undefined) o = o.parent;
          if (o && opts.onGiftTap) opts.onGiftTap(o.userData.gift);
        } else if (opts.onTreeTap) {
          opts.onTreeTap();
        }
      }
    }
    function onWheel(e) {
      e.preventDefault();
      view.dist = Math.max(view.minDist, Math.min(view.maxDist, view.dist * (1 + Math.sign(e.deltaY) * 0.08)));
    }
    canvas.addEventListener('pointerdown', onDown);
    canvas.addEventListener('pointermove', onMove);
    canvas.addEventListener('pointerup', onUp);
    canvas.addEventListener('pointercancel', (e) => pointers.delete(e.pointerId));
    canvas.addEventListener('wheel', onWheel, { passive: false });
    canvas.style.touchAction = 'none';

    function resize() {
      const w = canvas.clientWidth || canvas.parentElement.clientWidth || 300;
      const h = canvas.clientHeight || canvas.parentElement.clientHeight || 300;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      view.dist = Math.max(view.dist, w < h ? 9 : 7.5);
      camera.updateProjectionMatrix();
    }
    const ro = global.ResizeObserver ? new ResizeObserver(resize) : null;
    ro ? ro.observe(canvas) : global.addEventListener('resize', resize);
    resize();

    // Bucle con calidad adaptativa y pausa en segundo plano
    const clock = new THREE.Clock();
    const tmpColor = new THREE.Color();
    let raf = 0, frames = 0, fpsT = 0, downgraded = false, running = true, tick = 0, lastT = 0;
    function degrade() {
      if (qName === 'low') return;
      qName = qName === 'high' ? 'medium' : 'low';
      Q = QUALITY[qName];
      setDpr();
      renderer.shadowMap.enabled = Q.shadows;
      buildSnow(Q.snow);
      resize();
    }
    function frame() {
      if (!running) return;
      raf = requestAnimationFrame(frame);
      if (Q.fps < 60) {
        const now = performance.now();
        if (now - lastT < 1000 / Q.fps - 2) return;
        lastT = now;
      }
      const dt = Math.min(0.05, clock.getDelta());
      const time = clock.elapsedTime;
      tick++;

      frames++; fpsT += dt;
      if (fpsT >= 2.5) {
        const fps = frames / fpsT;
        frames = 0; fpsT = 0;
        if (fps < 34 && !downgraded) { degrade(); downgraded = qName === 'low'; }
      }

      for (let i = anims.length - 1; i >= 0; i--) {
        const a = anims[i];
        a.t += dt * 1000;
        const k = Math.min(1, a.t / a.dur);
        a.fn(a.ease(k));
        if (k >= 1) { anims.splice(i, 1); a.resolve(); }
      }

      if (snow) {
        const p = snow.geometry.attributes.position.array, sp = snow.geometry.userData.speed;
        for (let i = 0; i < sp.length; i++) {
          p[i * 3 + 1] -= sp[i] * dt;
          p[i * 3] += Math.sin(time * 0.6 + i) * 0.002;
          if (p[i * 3 + 1] < 0) p[i * 3 + 1] = 10;
        }
        snow.geometry.attributes.position.needsUpdate = true;
      }

      if (bulbs && tick % 6 === 0) {
        const n = bulbs.count;
        for (let i = 0; i < n; i++) {
          const on = (Math.sin(time * 2.2 + i * 0.7) + 1) / 2;
          const c = bulbPalette[(i + Math.floor(time * 0.5)) % bulbPalette.length];
          tmpColor.setRGB(c.r * (0.35 + on * 0.9), c.g * (0.35 + on * 0.9), c.b * (0.35 + on * 0.9));
          bulbs.setColorAt(i, tmpColor);
        }
        bulbs.instanceColor.needsUpdate = true;
      }

      topStar.rotation.y = time * 0.8;
      starLight.intensity = 1.2 + Math.sin(time * 3) * 0.35;

      for (const m of matCache.values()) {
        if (m.userData.holo) m.emissive.setHSL((time * 0.12) % 1, 0.8, 0.22);
      }

      for (let i = bursts.length - 1; i >= 0; i--) {
        const b = bursts[i];
        b.life += dt;
        const p = b.pts.geometry.attributes.position.array;
        for (let j = 0; j < b.vel.length; j++) {
          b.vel[j].y -= 3.2 * dt;
          p[j * 3] += b.vel[j].x * dt; p[j * 3 + 1] += b.vel[j].y * dt; p[j * 3 + 2] += b.vel[j].z * dt;
        }
        b.pts.geometry.attributes.position.needsUpdate = true;
        b.pts.material.opacity = Math.max(0, 1 - b.life / 1.6);
        if (b.life > 1.6) { world.remove(b.pts); b.pts.geometry.dispose(); b.pts.material.dispose(); bursts.splice(i, 1); }
      }

      idle += dt;
      if (pointers.size === 0 && !focusing && idle > 4) view.yaw += dt * 0.08;

      camera.position.set(
        Math.sin(view.yaw) * Math.cos(view.pitch) * view.dist,
        view.targetY + Math.sin(view.pitch) * view.dist,
        Math.cos(view.yaw) * Math.cos(view.pitch) * view.dist
      );
      camera.lookAt(0, view.targetY - 0.3, 0);
      renderer.render(scene, camera);
    }
    function onVisibility() {
      if (document.hidden) { running = false; cancelAnimationFrame(raf); }
      else if (!running) { running = true; clock.getDelta(); frame(); }
    }
    document.addEventListener('visibilitychange', onVisibility);
    frame();

    if (opts.gifts) setGifts(opts.gifts);
    ready.then(() => opts.onReady && opts.onReady());

    return {
      setGifts,
      addGifts,
      openGift,
      focusGift,
      get quality() { return qName; },
      pause() { running = false; cancelAnimationFrame(raf); },
      resume() { if (!running) { running = true; clock.getDelta(); frame(); } },
      dispose() {
        running = false;
        cancelAnimationFrame(raf);
        document.removeEventListener('visibilitychange', onVisibility);
        ro && ro.disconnect();
        renderer.dispose();
      },
    };
  }

  // ───────────── vista previa de un regalo ─────────────

  function tagTexture(text) {
    const c = document.createElement('canvas');
    c.width = 256; c.height = 128;
    const g = c.getContext('2d');
    g.fillStyle = '#FFF8E7'; g.fillRect(0, 0, 256, 128);
    g.strokeStyle = '#C9A227'; g.lineWidth = 6; g.strokeRect(6, 6, 244, 116);
    g.fillStyle = '#7F1D1D';
    g.font = '700 30px system-ui, -apple-system, sans-serif';
    g.textAlign = 'center'; g.textBaseline = 'middle';
    let t = text || '';
    while (t.length > 3 && g.measureText(t).width > 220) t = t.slice(0, -2);
    if (t !== text) t = t.replace(/.$/, '…');
    g.fillText(t, 128, 66);
    const tex = new THREE.CanvasTexture(c);
    tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  /**
   * Un solo regalo girando sobre un pedestal nevado (hoja de «Dejar un regalo»).
   * preview.set({ hex, color, scale, texture, bow, note: bool, to: 'Nombre' }) lo rehace con un pequeño salto.
   */
  function preview(canvas, opts) {
    opts = opts || {};
    const qName = opts.quality || pickQuality();
    const Q = QUALITY[qName];
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
    renderer.outputEncoding = THREE.sRGBEncoding;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.1;
    renderer.setClearColor(0x000000, 0);
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, qName === 'low' ? 1.25 : 2));

    const scene = new THREE.Scene();
    const camera = new THREE.PerspectiveCamera(34, 1, 0.05, 50);
    scene.add(new THREE.HemisphereLight(0xfff4e0, 0x1b2a4a, 0.75));
    const key = new THREE.DirectionalLight(0xffffff, 1.1); key.position.set(2.5, 4, 3); scene.add(key);
    const rim = new THREE.PointLight(0xffc857, 1.2, 6, 2); rim.position.set(-1.6, 1.2, -1.2); scene.add(rim);
    const red = new THREE.PointLight(0xff4d6d, 0.6, 6, 2); red.position.set(1.8, 0.6, -1.5); scene.add(red);

    const pedestal = new THREE.Group();
    const snowDisc = new THREE.Mesh(
      new THREE.CylinderGeometry(0.5, 0.54, 0.06, 48),
      new THREE.MeshStandardMaterial({ color: 0xd9e2f2, roughness: 1 })
    );
    snowDisc.position.y = -0.03;
    pedestal.add(snowDisc);
    const rimRing = new THREE.Mesh(
      new THREE.TorusGeometry(0.52, 0.012, 8, 64),
      new THREE.MeshStandardMaterial({ color: 0xf5c542, metalness: 0.8, roughness: 0.25, emissive: 0x3a2a00 })
    );
    rimRing.rotation.x = Math.PI / 2;
    rimRing.position.y = -0.005;
    pedestal.add(rimRing);
    scene.add(pedestal);

    const sparkGeo = new THREE.BufferGeometry();
    const sn = 70, sp = new Float32Array(sn * 3), sv = new Float32Array(sn);
    for (let i = 0; i < sn; i++) {
      sp[i * 3] = (Math.random() - 0.5) * 2.4; sp[i * 3 + 1] = Math.random() * 1.6; sp[i * 3 + 2] = (Math.random() - 0.5) * 1.6 - 0.4;
      sv[i] = 0.08 + Math.random() * 0.18;
    }
    sparkGeo.setAttribute('position', new THREE.BufferAttribute(sp, 3));
    scene.add(new THREE.Points(sparkGeo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.025, transparent: true, opacity: 0.85, depthWrite: false })));

    const holder = new THREE.Group();
    scene.add(holder);
    let current = null, tag = null, pop = 1, yaw = 0.6, drag = null, idle = 0;

    function set(g) {
      if (current) { holder.remove(current); }
      if (tag) { holder.remove(tag); tag.material.map && tag.material.map.dispose(); tag.material.dispose(); tag = null; }
      current = buildGift(Object.assign({ id: 'preview', status: 'pending' }, g || {}));
      holder.add(current);
      const s = 0.34 * ((g && g.scale) || 1);
      if (g && g.to) {
        tag = new THREE.Mesh(new THREE.PlaneGeometry(0.26, 0.13), new THREE.MeshStandardMaterial({ map: tagTexture(g.to), roughness: 0.8, side: THREE.DoubleSide }));
        tag.position.set(s * 0.52, s * 0.55, s * 0.52);
        tag.rotation.set(-0.15, Math.PI / 4, 0.12);
        holder.add(tag);
      }
      pedestal.scale.set(s * 1.75, 1, s * 1.75);
      camera.userData.target = s * 0.72;
      camera.userData.dist = 0.35 + s * 3;
      pop = 0;
    }

    function resize() {
      const w = canvas.clientWidth || 300, h = canvas.clientHeight || 200;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }
    const ro = global.ResizeObserver ? new ResizeObserver(resize) : null;
    ro ? ro.observe(canvas) : global.addEventListener('resize', resize);
    resize();

    canvas.style.touchAction = 'none';
    canvas.addEventListener('pointerdown', (e) => { drag = e.clientX; idle = 0; });
    canvas.addEventListener('pointermove', (e) => { if (drag !== null) { yaw -= (e.clientX - drag) * 0.012; drag = e.clientX; } });
    const end = () => { drag = null; };
    canvas.addEventListener('pointerup', end);
    canvas.addEventListener('pointercancel', end);

    const clock = new THREE.Clock();
    let raf = 0, running = true;
    function frame() {
      if (!running) return;
      raf = requestAnimationFrame(frame);
      const dt = Math.min(0.05, clock.getDelta()), t = clock.elapsedTime;
      idle += dt;
      if (drag === null && idle > 1.2) yaw += dt * 0.55;
      if (pop < 1) {
        pop = Math.min(1, pop + dt * 2.6);
        const k = 1 + 2.70158 * Math.pow(pop - 1, 3) + 1.70158 * Math.pow(pop - 1, 2);
        holder.scale.setScalar(Math.max(0.01, k));
      }
      holder.rotation.y = yaw;
      holder.position.y = Math.sin(t * 1.6) * 0.012;
      for (const m of matCache.values()) {
        if (m.userData.holo) m.emissive.setHSL((t * 0.12) % 1, 0.8, 0.22);
      }
      const p = sparkGeo.attributes.position.array;
      for (let i = 0; i < sn; i++) { p[i * 3 + 1] -= sv[i] * dt; if (p[i * 3 + 1] < 0) p[i * 3 + 1] = 1.6; }
      sparkGeo.attributes.position.needsUpdate = true;
      const target = camera.userData.target || 0.2;
      const dist = (camera.userData.dist || 1.8) / Math.min(1, camera.aspect * 1.1);
      camera.position.set(0, target + dist * 0.3, dist);
      camera.lookAt(0, target, 0);
      renderer.render(scene, camera);
    }
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) { running = false; cancelAnimationFrame(raf); }
      else if (!running) { running = true; clock.getDelta(); frame(); }
    });
    if (opts.gift) set(opts.gift);
    frame();
    return {
      set,
      pause() { running = false; cancelAnimationFrame(raf); },
      resume() { if (!running) { running = true; clock.getDelta(); frame(); } },
      dispose() { running = false; cancelAnimationFrame(raf); ro && ro.disconnect(); renderer.dispose(); },
    };
  }

  global.XmasScene = { create, preview, pickQuality };
})(window);
