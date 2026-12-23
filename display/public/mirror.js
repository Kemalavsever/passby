import { receiveCamera } from './phone-camera.js';
// Canlı Ayna — kamera görüntüsü üzerinde gerçek zamanlı, çok açılı kıyafet giydirme.
//
// 1) Kıyafet hazırlama (her ürün, her açı): marka (Koton, Kiğılı) ürün fotoğraflarında (manken üzerinde; önden, yandan,
//    arkadan) MediaPipe PoseLandmarker mankenin vücut noktalarını ve silüet maskesini bulur. Maske ile arka
//    plan, vücut noktalarıyla baş/eller ayıklanır. Kalan kıyafet, iskelete göre parçalara bölünür:
//    gövde, üst kol, ön kol (sol/sağ), uyluk ve baldır (sol/sağ). Her açı için yönelim (ön/arka, dönüş) ölçülür.
// 2) Canlı takip: Kamerada kullanıcının iskeleti ve yönelimi her karede bulunur.
// 3) Giydirme: Kullanıcının yönelimine en yakın ürün açısı seçilir (arkasını dönünce arka fotoğraf);
//    her parça, kendi kemiğine üç nokta eşlemesiyle (afin) ayrı ayrı oturtulur → kollar ve bacaklar
//    kullanıcının hareketini izler. Ayna olduğu için görüntü yatay çevrilir.
//
// Telefon modunda son kare Pi üzerinden gelir. Diğer vitrinler yerel kamerayı kullanır.

const VISION = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.0.1';
const MODELS = 'https://storage.googleapis.com/mediapipe-models/pose_landmarker';
const VIDEO_MODEL = `${MODELS}/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task`;
const IMAGE_MODEL = `${MODELS}/pose_landmarker_full/float16/latest/pose_landmarker_full.task`;

// MediaPipe vücut noktası indeksleri
const P = {
  nose: 0, leye: 2, reye: 5, ls: 11, rs: 12, le: 13, re: 14, lw: 15, rw: 16,
  lh: 23, rh: 24, lk: 25, rk: 26, la: 27, ra: 28,
};
const HANDS = [15, 16, 17, 18, 19, 20, 21, 22];

const UPPER_SLOTS = new Set(['layer', 'jacket', 'sweat', 'shirt', 'tee', 'blouse']);
const LOWER_SLOTS = new Set(['trousers', 'denim', 'skirt']);
/** Hem üst hem alt gövdeyi kaplayan tek parça kıyafetler. */
const FULL_SLOTS = new Set(['suit', 'dress']);
/** Ürün fotoğrafları işlenmeden önce bu yüksekliğe küçültülür (hız). */
const WORK_HEIGHT = 960;

/** Kıyafet parçaları ve bağlı oldukları kemikler (gövde, omuz-kalça dörtgenine bağlıdır). */
const UPPER_PARTS = ['torso', 'lUpperArm', 'lForearm', 'rUpperArm', 'rForearm'];
const LOWER_PARTS = ['lThigh', 'lShin', 'rThigh', 'rShin'];
const BONES = {
  lUpperArm: ['ls', 'le'], lForearm: ['le', 'lw'], rUpperArm: ['rs', 're'], rForearm: ['re', 'rw'],
  lThigh: ['lh', 'lk'], lShin: ['lk', 'la'], rThigh: ['rh', 'rk'], rShin: ['rk', 'ra'],
};
/** Çizim sırası: bacaklar → gövde → üst kollar → ön kollar. */
const DRAW_ORDER = ['lThigh', 'rThigh', 'lShin', 'rShin', 'torso', 'lUpperArm', 'rUpperArm', 'lForearm', 'rForearm'];

/** Teşhis günlüğü (son 40 satır) — vitrin sunucusuna bildirilir, `/api/mirror-diag`. */
const diagLog = [];
export function diag(...args) {
  const line = args.map((a) => (a instanceof Error ? `${a.name}: ${a.message}` : typeof a === 'string' ? a : JSON.stringify(a))).join(' ');
  diagLog.push(`${new Date().toISOString().slice(11, 19)} ${line}`);
  if (diagLog.length > 40) diagLog.shift();
  console.warn('[ayna]', line);
}

/** Mac'teki vitrin uygulaması (WKWebView / Safari motoru): MediaPipe GPU yolu orada donabiliyor → CPU. */
const WEBKIT = /AppleWebKit/.test(navigator.userAgent) && !/Chrome|Chromium|Edg\//.test(navigator.userAgent);

let filesetPromise = null;
let videoPosePromise = null;
let imagePosePromise = null;

async function fileset() {
  filesetPromise ??= (async () => {
    diag('model kütüphanesi yükleniyor', WEBKIT ? '(webkit, cpu)' : '(gpu)');
    const vision = await import(`${VISION}/vision_bundle.mjs`);
    const files = await vision.FilesetResolver.forVisionTasks(`${VISION}/wasm`);
    return { PoseLandmarker: vision.PoseLandmarker, files };
  })();
  return filesetPromise;
}

async function createPose(model, runningMode, delegate) {
  const { PoseLandmarker, files } = await fileset();
  const t0 = performance.now();
  const pose = await PoseLandmarker.createFromOptions(files, {
    baseOptions: { modelAssetPath: model, delegate },
    runningMode,
    numPoses: 1,
    outputSegmentationMasks: runningMode === 'IMAGE',
  });
  diag(`${runningMode} modeli hazır (${delegate}, ${Math.round(performance.now() - t0)} ms)`);
  return pose;
}

/** Canlı takip modeli (hafif). Chrome'da GPU, Safari motorunda CPU. */
function loadVideoPose() {
  videoPosePromise ??= (async () => {
    if (WEBKIT) return createPose(VIDEO_MODEL, 'VIDEO', 'CPU');
    try {
      return await createPose(VIDEO_MODEL, 'VIDEO', 'GPU');
    } catch (e) {
      diag('GPU kullanılamadı, CPU', e);
      return createPose(VIDEO_MODEL, 'VIDEO', 'CPU');
    }
  })();
  return videoPosePromise;
}

/** Ürün fotoğrafı modeli (tam, silüet maskeli; maske CPU'da okunur). Canlı takipten sonra, sırayla yüklenir. */
export function loadImagePose() {
  imagePosePromise ??= loadVideoPose().then(() => createPose(IMAGE_MODEL, 'IMAGE', 'CPU'));
  return imagePosePromise;
}

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error(`görsel yüklenemedi: ${src}`));
    img.src = src;
  });
}

const mid = (a, b) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const cross = (o, a, b) => (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

function distToSegment(px, py, a, b) {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const len2 = dx * dx + dy * dy || 1;
  const t = Math.max(0, Math.min(1, ((px - a.x) * dx + (py - a.y) * dy) / len2));
  return Math.hypot(px - (a.x + t * dx), py - (a.y + t * dy));
}

/** Nokta dörtgenin içindeyse 0, değilse kenarlara en kısa uzaklık. */
function distToQuad(px, py, q) {
  const p = { x: px, y: py };
  const s = q.map((a, i) => Math.sign(cross(a, q[(i + 1) % 4], p)));
  if (s.every((v) => v >= 0) || s.every((v) => v <= 0)) return 0;
  return Math.min(...q.map((a, i) => distToSegment(px, py, a, q[(i + 1) % 4])));
}

/** src üçgenini dst üçgenine taşıyan afin matris (canvas setTransform sırası: a, b, c, d, e, f). */
export function affineFromTriangles([s1, s2, s3], [d1, d2, d3]) {
  const det = s1.x * (s2.y - s3.y) + s2.x * (s3.y - s1.y) + s3.x * (s1.y - s2.y);
  if (Math.abs(det) < 1e-6) return null;
  const solve = (v1, v2, v3) => [
    (v1 * (s2.y - s3.y) + v2 * (s3.y - s1.y) + v3 * (s1.y - s2.y)) / det,
    (v1 * (s3.x - s2.x) + v2 * (s1.x - s3.x) + v3 * (s2.x - s1.x)) / det,
    (v1 * (s2.x * s3.y - s3.x * s2.y) + v2 * (s3.x * s1.y - s1.x * s3.y) + v3 * (s1.x * s2.y - s2.x * s1.y)) / det,
  ];
  const [a, c, e] = solve(d1.x, d2.x, d3.x);
  const [b, d, f] = solve(d1.y, d2.y, d3.y);
  return [a, b, c, d, e, f];
}

/** Kemiğe dik üçüncü nokta; işaret, yansımanın (ayna) gövdeyle tutarlı olmasını sağlar. */
function boneTriangle(a, b, sign) {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  return [a, b, { x: a.x - dy * 0.5 * sign, y: a.y + dx * 0.5 * sign }];
}

// ---------------------------------------------------------------------------
// Yönelim: ön/arka ve dönüş (0 = tam karşı, π/2 = tam yan)

function faceVisibility(lm) {
  return Math.max(lm.nose.v ?? 0, lm.leye.v ?? 0, lm.reye.v ?? 0);
}

/** Omuz genişliği / gövde boyu; tam karşıdan bakınca en büyük, yana döndükçe küçülür. */
function widthRatio(lm) {
  const torso = dist(mid(lm.ls, lm.rs), mid(lm.lh, lm.rh)) || 1;
  return dist(lm.ls, lm.rs) / torso;
}

// ---------------------------------------------------------------------------
// Kıyafet hazırlama

/** Bir ürün fotoğrafından (bir açı) kıyafet parçalarını keser. Gerekli vücut noktaları yoksa null. */
function prepareView(img, item, slot, pose) {
  let landmarks = null;
  let mask = null;
  pose.detect(img, (result) => {
    landmarks = result.landmarks?.[0] ?? null;
    const m = result.segmentationMasks?.[0];
    if (m) mask = { data: m.getAsFloat32Array().slice(), width: m.width, height: m.height };
  });
  if (!landmarks || !mask) return null;

  const W = img.width;
  const H = img.height;
  const pt = (i) => ({ x: landmarks[i].x * W, y: landmarks[i].y * H, v: landmarks[i].visibility ?? 1 });
  const lm = Object.fromEntries(Object.entries(P).map(([k, i]) => [k, pt(i)]));
  const wantUpper = UPPER_SLOTS.has(slot) || FULL_SLOTS.has(slot);
  const wantLower = LOWER_SLOTS.has(slot) || FULL_SLOTS.has(slot);
  // Kıyafet için gereken noktalar karede değilse bu açı kullanılmaz (ör. yaka ya da kumaş detayı).
  const needed = ['ls', 'rs', 'lh', 'rh', ...(wantLower ? ['lk', 'rk', 'la', 'ra'] : [])];
  if (needed.some((k) => lm[k].x < 0 || lm[k].x > W || lm[k].y < 0 || lm[k].y > H)) return null;

  const shoulderY = (lm.ls.y + lm.rs.y) / 2;
  const hipY = (lm.lh.y + lm.rh.y) / 2;
  const ankleY = (lm.la.y + lm.ra.y) / 2;
  const torsoH = hipY - shoulderY;
  if (torsoH < H * 0.08) return null;
  const neckY = shoulderY - torsoH * 0.16;
  const hands = HANDS.map(pt);
  const handR = torsoH * 0.13;

  const kneeY = (lm.lk.y + lm.rk.y) / 2;
  const upperTo = hipY + torsoH * (FULL_SLOTS.has(slot) ? 0.04 : 0.14);
  const lowerFrom = hipY - torsoH * 0.1;
  // Etek/elbise ucu ürünün boyuna göre; pantolon bileğe kadar (ayakkabı dışarıda).
  const hem = {
    mini: hipY + (kneeY - hipY) * 0.6,
    knee: kneeY + (ankleY - kneeY) * 0.12,
    midi: kneeY + (ankleY - kneeY) * 0.55,
    maxi: ankleY + torsoH * 0.04,
  };
  const lowerTo = ['skirt', 'dress'].includes(slot) ? hem[item.length] ?? hem.midi : ankleY + torsoH * 0.06;
  const fade = torsoH * 0.06;
  // Kısa kolda ön kol, kolsuzda tüm kol parçası alınmaz (mankenin çıplak kolu kullanıcıya yapışmasın).
  const sleeve = item.sleeve ?? 'long';
  const armParts = sleeve === 'none' ? [] : sleeve === 'short' ? ['lUpperArm', 'rUpperArm'] : UPPER_PARTS.slice(1);
  const upperParts = ['torso', ...armParts];
  const partNames = [...(wantUpper ? upperParts : []), ...(wantLower ? LOWER_PARTS : [])];

  const ctx0 = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
  ctx0.canvas.width = W;
  ctx0.canvas.height = H;
  ctx0.drawImage(img, 0, 0);
  const src = ctx0.getImageData(0, 0, W, H).data;

  const torsoQuad = [lm.ls, lm.rs, lm.rh, lm.lh];
  const overlap = torsoH * 0.05; // parçalar arasında dikiş boşluğu kalmasın
  const outputs = Object.fromEntries(partNames.map((n) => [n, new ImageData(W, H)]));
  const sx = mask.width / W;
  const sy = mask.height / H;

  for (let y = 0; y < H; y++) {
    const upperA = wantUpper ? Math.min(1, (y - (neckY - fade)) / fade, (upperTo + fade - y) / fade) : 0;
    const lowerA = wantLower ? Math.min(1, (y - (lowerFrom - fade)) / fade, (lowerTo + fade - y) / fade) : 0;
    if (upperA <= 0 && lowerA <= 0) continue;
    const my = Math.min(mask.height - 1, Math.floor(y * sy));
    for (let x = 0; x < W; x++) {
      let a = mask.data[my * mask.width + Math.min(mask.width - 1, Math.floor(x * sx))];
      a = Math.min(1, Math.max(0, (a - 0.35) / 0.4));
      if (a <= 0) continue;
      for (const h of hands) {
        const d = Math.hypot(x - h.x, y - h.y);
        if (d < handR) a *= Math.min(1, Math.max(0, (d - handR * 0.75) / (handR * 0.25)));
      }
      if (a <= 0) continue;

      // Tüm kemiklere uzaklık; en yakın parça kullanılmayan bir kolsa piksel atılır (çıplak kol).
      const d = {};
      if (upperA > 0) {
        d.torso = distToQuad(x, y, torsoQuad);
        for (const n of UPPER_PARTS.slice(1)) d[n] = distToSegment(x, y, lm[BONES[n][0]], lm[BONES[n][1]]);
      }
      if (lowerA > 0) for (const n of LOWER_PARTS) d[n] = distToSegment(x, y, lm[BONES[n][0]], lm[BONES[n][1]]);
      let best = Infinity;
      for (const n in d) best = Math.min(best, d[n]);
      const i = (y * W + x) * 4;
      for (const n in d) {
        if (d[n] > best + overlap || !outputs[n]) continue;
        const region = LOWER_PARTS.includes(n) ? lowerA : upperA;
        const out = outputs[n].data;
        out[i] = src[i];
        out[i + 1] = src[i + 1];
        out[i + 2] = src[i + 2];
        out[i + 3] = Math.round(255 * a * Math.min(1, region));
      }
    }
  }

  const parts = {};
  for (const n of partNames) {
    const c = document.createElement('canvas');
    c.width = W;
    c.height = H;
    c.getContext('2d').putImageData(outputs[n], 0, 0);
    parts[n] = c;
  }
  return { lm, parts, face: faceVisibility(lm), ratio: widthRatio(lm) };
}

/**
 * Fotoğrafı çalışma boyutuna küçültür. Genişlik ve yükseklik 4'ün katı olmalı: MediaPipe tek sayılı genişlikte
 * silüet maskesini çıkarırken WASM içinde çöküyor ("Check failed: 1 == ChannelSize()").
 */
function downscale(img) {
  const scale = Math.min(1, WORK_HEIGHT / img.naturalHeight);
  const c = document.createElement('canvas');
  c.width = Math.max(4, Math.round((img.naturalWidth * scale) / 4) * 4);
  c.height = Math.max(4, Math.round((img.naturalHeight * scale) / 4) * 4);
  c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
  return c;
}

/** Bir ürünün tüm açılarını hazırlar; ön (yüz görünür) ve arka açılar ayrılır, dönüş ölçülür. */
export async function prepareGarment(item, slot, pose) {
  const urls = item.images?.length ? item.images : [item.image];
  const views = [];
  for (const url of urls) {
    try {
      const view = prepareView(downscale(await loadImage(url)), item, slot, pose);
      if (view) views.push(view);
    } catch (e) {
      diag('açı hazırlanamadı', item.id, e);
    }
    await new Promise((r) => setTimeout(r)); // arayüz donmasın
  }
  if (!views.length) throw new Error(`hiçbir açıda manken bulunamadı: ${item.title}`);
  const maxRatio = Math.max(...views.map((v) => v.ratio));
  for (const v of views) {
    v.back = v.face < 0.35;
    v.yaw = Math.acos(Math.min(1, v.ratio / maxRatio));
  }
  return { views };
}

/** Parçayı dolu alanına kırpar (dosya küçük kalsın); boş parça null. */
function cropPart(canvas) {
  const { width: W, height: H } = canvas;
  const data = canvas.getContext('2d').getImageData(0, 0, W, H).data;
  let x0 = W, y0 = H, x1 = -1, y1 = -1;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (data[(y * W + x) * 4 + 3] > 4) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
  }
  if (x1 < 0) return null;
  const c = document.createElement('canvas');
  c.width = x1 - x0 + 1;
  c.height = y1 - y0 + 1;
  c.getContext('2d').drawImage(canvas, x0, y0, c.width, c.height, 0, 0, c.width, c.height);
  return { x: x0, y: y0, src: c.toDataURL('image/webp', 0.9) };
}

/** Hazırlanan kıyafet → sunucuda saklanacak JSON (prepare.html kullanır). */
export function serializeGarment(garment) {
  return {
    views: garment.views.map((v) => ({
      lm: v.lm, face: v.face, ratio: v.ratio, back: v.back, yaw: v.yaw,
      parts: Object.fromEntries(Object.entries(v.parts).map(([n, c]) => [n, cropPart(c)]).filter(([, p]) => p)),
    })),
  };
}

/** Sunucudaki hazır kıyafet → çizilebilir parçalar. */
async function loadPrepared(json) {
  const views = await Promise.all(json.views.map(async (v) => ({
    ...v,
    parts: Object.fromEntries(await Promise.all(Object.entries(v.parts).map(async ([n, p]) => [n, { img: await loadImage(p.src), x: p.x, y: p.y }]))),
  })));
  if (!views.length) throw new Error('boş kıyafet');
  return { views };
}

// ---------------------------------------------------------------------------
// Ayna

/**
 * @param canvas çizim tuvali
 * @param testImage (isteğe bağlı) kamera yerine sabit bir fotoğraf — kamerasız geliştirme/test için
 */
export function createMirror({ canvas, phoneSession = null, onStatus = () => {}, testImage = null }) {
  const ctx = canvas.getContext('2d');
  const video = document.createElement('video');
  video.muted = true;
  video.playsInline = true;

  let pose = null;
  let stream = null;
  let raf = 0;
  let running = false;
  let pieces = [];
  const ready = new Map(); // itemId → { views }
  const failed = new Map(); // itemId → hata
  const loading = new Set();
  const chosen = new Map(); // itemId → seçili açı
  let smooth = null;
  let lastSeen = 0;
  let maxUserRatio = 0;
  let facingBack = false;
  let still = null;
  let stopPhone;
  let stillLandmarks = null;

  async function start() {
    running = true;
    onStatus('loading');
    if (phoneSession) {
      stopPhone = receiveCamera(phoneSession, canvas, (image) => {
        still = image;
        loop();
      }, onStatus);
    }
    try {
      pose = { video: await loadVideoPose() };
    } catch (e) {
      diag('model yüklenemedi', e);
      if (!phoneSession) onStatus('modelError');
      return;
    }
    if (!running) return;
    if (phoneSession) return;
    if (testImage) {
      still = await loadImage(testImage);
      pose.video.detectForVideo(still, performance.now(), (result) => { stillLandmarks = result.landmarks?.[0] ?? null; });
      onStatus('live');
      loop();
      return;
    }
    try {
      stream = await navigator.mediaDevices.getUserMedia({ video: { width: { ideal: 1280 }, height: { ideal: 720 }, facingMode: 'user' }, audio: false });
    } catch (e) {
      diag('kamera açılamadı', e);
      onStatus('noCamera');
      return;
    }
    if (!running) return stop();
    video.srcObject = stream;
    await video.play();
    onStatus('live');
    loop();
  }

  function stop() {
    running = false;
    stopPhone?.();
    cancelAnimationFrame(raf);
    stream?.getTracks().forEach((t) => t.stop());
    stream = null;
    video.srcObject = null;
  }

  /**
   * Kıyafetler sunucuda önceden hazırlanır (prepare.html); ayna yalnızca hazır parçaları yükler.
   * Hazır değilse sunucu onu sıranın başına alır, ayna birkaç saniyede bir yeniden sorar.
   */
  async function fetchPrepared() {
    const waiting = pieces.filter((p) => !ready.has(p.item.id) && !failed.has(p.item.id) && !loading.has(p.item.id));
    if (!waiting.length) return;
    let status = {};
    try {
      const res = await fetch('/api/garments/status', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ ids: waiting.map((p) => p.item.id) }) });
      status = (await res.json()).status ?? {};
    } catch (e) {
      diag('kıyafet durumu alınamadı', e);
    }
    for (const p of waiting) {
      const id = p.item.id;
      if (status[id] === 'failed') {
        failed.set(id, 'hazırlanamadı');
        continue;
      }
      if (status[id] !== 'ready') continue;
      loading.add(id);
      fetch(`/garments/${encodeURIComponent(id)}.json`)
        .then((r) => (r.ok ? r.json() : Promise.reject(new Error(`HTTP ${r.status}`))))
        .then(loadPrepared)
        .then((g) => {
          ready.set(id, g);
          diag('hazır', id, `${g.views.length} açı`);
        }, (e) => {
          failed.set(id, e.message);
          diag('kıyafet yüklenemedi', id, e);
        })
        .finally(() => loading.delete(id));
    }
  }

  function setPieces(next) {
    pieces = next.filter((p) => p.render && p.item);
    fetchPrepared();
  }
  const poll = setInterval(() => (running ? fetchPrepared() : clearInterval(poll)), 2500);

  function coverRect() {
    const vw = still ? still.naturalWidth : video.videoWidth;
    const vh = still ? still.naturalHeight : video.videoHeight;
    const scale = phoneSession ? Math.min(canvas.width / vw, canvas.height / vh) : Math.max(canvas.width / vw, canvas.height / vh);
    return { scale, ox: (canvas.width - vw * scale) / 2, oy: (canvas.height - vh * scale) / 2, vw, vh };
  }

  function toCanvas(l, r) {
    // Ayna: x yatay çevrilir
    return { x: canvas.width - (r.ox + l.x * r.vw * r.scale), y: r.oy + l.y * r.vh * r.scale, v: l.visibility ?? 1 };
  }

  /** Kullanıcının o anki yönelimine en yakın ürün açısı (küçük farklarda açı değiştirmez). */
  function pickView(itemId, garment, user) {
    const yaw = Math.acos(Math.min(1, widthRatio(user) / (maxUserRatio || 1)));
    const pool = garment.views.filter((v) => v.back === facingBack);
    const candidates = pool.length ? pool : garment.views;
    const score = (v) => Math.abs(v.yaw - yaw);
    let best = candidates.reduce((a, b) => (score(b) < score(a) ? b : a));
    const current = chosen.get(itemId);
    if (current && candidates.includes(current) && score(current) - score(best) < 0.12) best = current;
    chosen.set(itemId, best);
    return best;
  }

  function drawGarment(view, user) {
    const src = view.lm;
    const srcSign = Math.sign(cross(src.ls, src.rs, mid(src.lh, src.rh))) || 1;
    const dstSign = Math.sign(cross(user.ls, user.rs, mid(user.lh, user.rh))) || 1;
    for (const name of DRAW_ORDER) {
      const part = view.parts[name];
      if (!part) continue;
      const m = name === 'torso'
        ? affineFromTriangles([src.ls, src.rs, mid(src.lh, src.rh)], [user.ls, user.rs, mid(user.lh, user.rh)])
        : affineFromTriangles(boneTriangle(src[BONES[name][0]], src[BONES[name][1]], srcSign),
                              boneTriangle(user[BONES[name][0]], user[BONES[name][1]], dstSign));
      if (!m) continue;
      ctx.save();
      ctx.setTransform(...m);
      ctx.drawImage(part.img, part.x, part.y);
      ctx.restore();
    }
  }

  function loop() {
    if (!running) return;
    if (!phoneSession) raf = requestAnimationFrame(loop);
    if (!still && video.readyState < 2) return;
    const r = coverRect();
    ctx.save();
    ctx.translate(canvas.width, 0);
    ctx.scale(-1, 1);
    ctx.drawImage(still ?? video, r.ox, r.oy, r.vw * r.scale, r.vh * r.scale);
    ctx.restore();

    let found = still ? stillLandmarks : null;
    if (phoneSession && !pose) return onStatus('live');
    if (!still || phoneSession) {
      try {
        pose.video.detectForVideo(still ?? video, performance.now(), (result) => {
          found = result.landmarks?.[0] ?? null;
        });
      } catch (error) {
        if (!phoneSession) throw error;
        pose = null;
        return onStatus('live');
      }
    }
    if (!found) {
      if (performance.now() - lastSeen > 800) {
        smooth = null;
        onStatus('searching');
      }
      return;
    }
    const user = Object.fromEntries(Object.entries(P).map(([k, i]) => [k, toCanvas(found[i], r)]));
    if (smooth) for (const k of Object.keys(user)) {
      user[k].x = smooth[k].x * 0.45 + user[k].x * 0.55;
      user[k].y = smooth[k].y * 0.45 + user[k].y * 0.55;
    }
    smooth = user;
    lastSeen = performance.now();

    // Yönelim: yüz görünmüyorsa arkasını dönmüştür (iki eşik titremeyi önler).
    const face = faceVisibility(user);
    if (face < 0.25) facingBack = true;
    else if (face > 0.6) facingBack = false;
    maxUserRatio = Math.max(maxUserRatio * 0.999, widthRatio(user));

    for (const p of pieces) {
      const garment = ready.get(p.item.id);
      if (garment) drawGarment(pickView(p.item.id, garment, user), user);
    }
    onStatus(user.ls.v > 0.5 || user.rs.v > 0.5 ? 'live' : 'closer');
  }

  /** Telefonun istediği fotoğraf: aynanın o anki karesi + küçük marka imzası. */
  function snapshot(label) {
    const out = document.createElement('canvas');
    out.width = canvas.width;
    out.height = canvas.height;
    const o = out.getContext('2d');
    o.drawImage(canvas, 0, 0);
    o.fillStyle = 'rgba(14,14,18,.72)';
    o.fillRect(0, out.height - 64, out.width, 64);
    o.fillStyle = '#fff';
    o.font = '700 26px -apple-system, Helvetica, Arial';
    o.fillText(label, 28, out.height - 22);
    return out.toDataURL('image/jpeg', 0.85);
  }

  /** Geliştirici teşhisi (konsoldan: __passbyMirror.debug()) */
  const debug = () => ({
    running,
    video: still ? 'test' : `${video.videoWidth}x${video.videoHeight} rs${video.readyState}`,
    pieces: pieces.map((p) => `${p.slot}:${p.item.id}`),
    failed: Object.fromEntries(failed),
    ready: [...ready].map(([id, g]) => ({ id, views: g.views.map((v) => ({ back: v.back, yaw: +v.yaw.toFixed(2), parts: Object.keys(v.parts).length })) })),
    tracking: Boolean(smooth),
    facingBack,
    shoulders: smooth ? { l: [Math.round(smooth.ls.x), Math.round(smooth.ls.y)], r: [Math.round(smooth.rs.x), Math.round(smooth.rs.y)] } : null,
    log: diagLog.slice(-25),
  });
  globalThis.__passbyMirror = { debug };
  const report = setInterval(() => {
    if (!running) return clearInterval(report);
    fetch('/api/mirror-diag', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(debug()) }).catch(() => {});
  }, 2000);

  /** Tüm parçalar hazır mı? (ekranda "kıyafetler hazırlanıyor" göstergesi için) */
  const isReady = () => pieces.every((p) => ready.has(p.item.id) || failed.has(p.item.id));
  const hasFailures = () => pieces.some((p) => failed.has(p.item.id));

  return { start, stop, setPieces, snapshot, isReady, hasFailures };
}
