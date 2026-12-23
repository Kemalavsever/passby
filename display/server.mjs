// Passby vitrin sunucusu — sıfır bağımlılık (yalnızca Node çekirdek modülleri).
//
//   node display/server.mjs            → http://localhost:8787/?store=kavak
//
// Telefon (iOS uygulaması) HTTP POST ile bağlanır; vitrin ekranı (tarayıcı)
// Server-Sent Events ile anlık güncellenir. Sunucu kendini Bonjour ile
// `_passby._tcp` olarak yayınlar; aynı Wi‑Fi'daki telefonlar otomatik bulur.

import { spawn } from 'node:child_process';
import { createTryOn } from './tryon.mjs';
import { randomBytes, randomUUID, randomInt } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as brands from './brands/index.mjs';
import { createGarments } from './garments.mjs';
import { createLinkVerifier, loadSecret } from './link.mjs';
import { createCouponBook, createMetrics, FUNNEL, nfcToken, QR_WINDOW_MS, qrToken, startTunnel, verifyNfcToken, verifyQrToken } from './walkup.mjs';

const tvCode = String(randomInt(100000, 1000000));
const tvKey = randomUUID();
const tvAttempts = new Map();
const isTV = (req) => req.headers['x-passby-tv'] === tvKey;

const PORT = Number(process.env.PORT || 8787);
const HERE = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(HERE, 'public');
const CATALOG_PATH = path.join(HERE, '..', 'shared', 'catalog.json');
const SESSION_TIMEOUT_MS = 3 * 60 * 1000;
const MAX_BODY_BYTES = 64 * 1024;
const MAX_SNAPSHOT_BYTES = 3 * 1024 * 1024;
const MAX_GARMENT_BYTES = 40 * 1024 * 1024;
const LOOPBACK = ['127.0.0.1', '::1', '::ffff:127.0.0.1'];
const LOCAL_HOSTS = /^(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/i;
/**
 * İstek gerçekten bu bilgisayardan mı? Tünel (cloudflared) istekleri de 127.0.0.1'den gelir; bu yüzden vekil
 * başlıkları taşıyan ya da yerel olmayan bir Host'a gelen istek dışarıdan sayılır (panel, kasa, anahtar kapalı kalır).
 */
const isLocal = (req) =>
  LOOPBACK.includes(req.socket.remoteAddress ?? '') &&
  !req.headers['cf-connecting-ip'] && !req.headers['x-forwarded-for'] && !req.headers['cf-ray'] &&
  LOCAL_HOSTS.test(req.headers.host ?? '');

const catalog = JSON.parse(await readFile(CATALOG_PATH, 'utf8'));
// Vitrin ↔ sunucu ortak anahtarı (Bluetooth el sıkışma imzası). Yalnızca bu bilgisayardaki vitrin uygulaması okur.
const LINK_SECRET = await loadSecret(path.join(HERE, '.link-secret'));
const verifyLink = createLinkVerifier(LINK_SECRET);
// Uygulamasız müşteri: kupon defteri (kasa kodu) ve ölçüm sayaçları diskte tutulur.
const coupons = createCouponBook(path.join(HERE, '.coupons.json'));
const metrics = createMetrics(path.join(HERE, '.metrics.json'));
await Promise.all([coupons.load(), metrics.load()]);
/** cloudflared tüneli açıksa genel https adresi (mobil veriden erişim). */
let tunnelURL = null;
const publicBase = () => process.env.PUBLIC_URL || tunnelURL || `http://${lanAddress() ?? 'localhost'}:${PORT}`;
/** Ekrana dokunarak çarkı çeviren için ödülün ekranda kalma süresi. */
const WALKUP_HOLD_MS = 45 * 1000;
/** Bu bilgisayardaki vitrin uygulamasının Bluetooth yayın durumu (Passby Vitrin.app bildirir). */
let beacon = null;
/** Canlı Ayna teşhis kaydı (vitrin ekranı bildirir; yalnızca bu bilgisayardan okunur). */
let mirrorDiag = null;
const garments = createGarments({ dir: path.join(HERE, '.garments'), port: PORT, log: (m) => log(m) });
const storeById = new Map(catalog.stores.map((s) => [s.id, s]));

/** @type {Map<string, any>} oturum kimliği → oturum */
const sessions = new Map();
/** @type {Map<string, Set<http.ServerResponse>>} mağaza → bağlı vitrin ekranları */
const screens = new Map();

// ---------------------------------------------------------------------------
// Öneri motoru — ios/Passby/Services/Recommender.swift ile aynı puanlama.

function sizeKind(look) {
  const first = look.sizes[0];
  if (!first) return 'none';
  if (look.category === 'shoes') return 'shoe';
  if (catalog.sizes.top.includes(first)) return 'top';
  return 'bottom';
}

function scoreLook(look, profile) {
  let score = 0;
  const reasons = [];
  for (const style of look.styles) if (profile.styles.includes(style)) { score += 3; reasons.push(`style:${style}`); }
  for (const color of look.colors) if (profile.colors.includes(color)) { score += 2; reasons.push(`color:${color}`); }
  if (profile.categories.includes(look.category)) { score += 1.5; reasons.push(`category:${look.category}`); }
  if (['women', 'men'].includes(profile.fit) && look.fit !== 'unisex' && look.fit !== profile.fit) score -= 6;
  const kind = sizeKind(look);
  const size = kind === 'none' ? null : profile.sizes[kind];
  if (size) {
    if (look.sizes.includes(size)) { score += 1; reasons.push(`size:${size}`); } else score -= 2;
  }
  if (profile.purchasedLookIds?.includes(look.id)) score -= 100;
  if (profile.purchaseCategories?.includes(look.category)) { score += 1; reasons.push(`history:${look.category}`); }
  if (profile.loyaltyStores?.includes(look.store)) score += 0.5;
  return { id: look.id, score, reasons };
}

function recommend(storeId, profile) {
  const ranked = catalog.looks
    .filter((l) => l.store === storeId)
    .map((l) => scoreLook(l, profile))
    .filter((r) => r.score > -50)
    .sort((a, b) => b.score - a.score);
  return ranked.length ? ranked : catalog.looks.filter((l) => l.store === storeId).map((l) => ({ id: l.id, score: 0, reasons: [] }));
}

function drawPrize() {
  const total = catalog.prizes.reduce((sum, p) => sum + p.weight, 0);
  let roll = Math.random() * total;
  for (let i = 0; i < catalog.prizes.length; i++) {
    if (roll < catalog.prizes[i].weight) return i;
    roll -= catalog.prizes[i].weight;
  }
  return 0;
}

function couponCode(storeId) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const prefix = storeById.get(storeId).name.normalize('NFD').replace(/[^A-Za-z]/g, '').slice(0, 3).toUpperCase();
  const suffix = Array.from(randomBytes(4), (b) => alphabet[b % alphabet.length]).join('');
  return `PB-${prefix}-${suffix}`;
}

// ---------------------------------------------------------------------------
// Girdi doğrulama — telefondan gelen veriye asla güvenme.

const str = (v, max = 40) => (typeof v === 'string' ? v.slice(0, max) : '');
const list = (v, allowed) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string' && (!allowed || allowed.has(x))).slice(0, 20) : []);
const STYLE_IDS = new Set(catalog.styles.map((s) => s.id));
const COLOR_IDS = new Set(catalog.colors.map((c) => c.id));
const CATEGORY_IDS = new Set(catalog.categories.map((c) => c.id));
const LOOK_IDS = new Set(catalog.looks.map((l) => l.id));

function sanitizeProfile(raw, level) {
  const p = raw && typeof raw === 'object' ? raw : {};
  const sizes = p.sizes && typeof p.sizes === 'object' ? p.sizes : {};
  const profile = {
    fit: ['women', 'men', 'unisex', 'unspecified'].includes(p.fit) ? p.fit : 'unspecified',
    sizes: { top: str(sizes.top, 4), bottom: str(sizes.bottom, 4), shoe: str(sizes.shoe, 4) },
    heightCm: Math.min(Math.max(Number(p.heightCm) || 172, 120), 220),
    styles: list(p.styles, STYLE_IDS),
    colors: list(p.colors, COLOR_IDS),
    categories: list(p.categories, CATEGORY_IDS),
  };
  // Kişisel alanlar yalnızca kullanıcı "kişisel" seviyeyi seçtiyse kabul edilir.
  if (level === 'personal') {
    profile.firstName = str(p.firstName, 24);
    profile.purchasedLookIds = list(p.purchasedLookIds, LOOK_IDS);
    profile.purchaseCategories = list(p.purchaseCategories, CATEGORY_IDS);
    profile.loyaltyStores = list(p.loyaltyStores, new Set(storeById.keys()));
  }
  return profile;
}

// ---------------------------------------------------------------------------
// Oturumlar ve vitrin ekranlarına yayın

function publicState(session) {
  if (!session) return { type: 'idle' };
  return {
    type: 'state',
    session: {
      id: session.id,
      level: session.level,
      locale: session.locale,
      device: session.device,
      profile: session.profile,
      looks: session.looks,
      index: session.index,
      tryOn: session.tryOn,
      game: session.game,
      coupon: session.coupon,
      verified: session.verified,
      channel: session.channel,
      mirror: mirrorView(session),
      fitState: session.fitState,
    },
  };
}

// ---------------------------------------------------------------------------
// Canlı Ayna (kamera + Kiğılı kombinleri). Kamera görüntüsü yalnızca vitrin ekranında işlenir;
// sunucuya yalnızca kullanıcının telefondan istediği fotoğraf gelir, o da bellekte durur ve oturumla silinir.

/** Katalogdaki gerçek marka ürünü (Koton/Kiğılı mağaza vitrini) → ayna parçası. */
function lookItem(id) {
  const look = catalog.looks.find((l) => l.id === id && l.image);
  if (!look) return null;
  return {
    id: look.id, slot: look.slot, title: look.name.tr, price: look.price, compareAt: null,
    image: look.image, images: look.images ?? [look.image], thumb: look.image, url: look.url,
    sleeve: look.sleeve, length: look.length,
  };
}

/** Aynada giydirilebilecek ürün (marka akışı ya da katalogdaki marka ürünü). */
function findItem(id) {
  for (const b of brands.BRANDS) {
    const item = b.item(id);
    if (item) return item;
  }
  return lookItem(id);
}

/** Markaların tüm giydirilebilir ürünlerini hazırlık sırasına koy (kombinlerin ürünleri önce). */
function queueBrandGarments() {
  for (const b of brands.BRANDS) {
    const view = b.view();
    const renders = new Set(view.slots.filter((s) => s.render).map((s) => s.slot));
    const first = view.combos.flatMap((c) => c.pieces).filter((p) => renders.has(p.slot)).map((p) => view.items[p.itemId]);
    garments.request(first.filter(Boolean).map((item) => ({ item, slot: item.slot })), 1);
    const rest = Object.values(view.items).filter((item) => renders.has(item.slot));
    garments.request(rest.map((item) => ({ item, slot: item.slot })), 0);
  }
  garments.request(catalog.looks.filter((l) => l.image).map((l) => lookItem(l.id)).map((item) => ({ item, slot: item.slot })), 0);
}

function mirrorView(session) {
  const m = session.mirror;
  const b = brands.brand(m.brandId) ?? brands.defaultBrand();
  const pieces = m.pieces.map(({ slot, itemId }) => {
    const def = b.slotInfo(slot);
    return { slot, label: def?.label ?? { tr: slot, en: slot }, render: def?.render ?? false, item: b.item(itemId) ?? lookItem(itemId) };
  }).filter((p) => p.item);
  return {
    on: m.on,
    phone: m.phone === true,
    brandId: b.id,
    brand: b.name,
    gender: b.gender,
    comboId: m.comboId,
    title: b.combo(m.comboId)?.title ?? (pieces.length ? { tr: 'Üzerinde dene', en: 'Try it on' } : null),
    pieces,
    total: pieces.reduce((sum, p) => sum + p.item.price, 0),
    snapshotSeq: m.snapshotSeq,
    snapshotRev: m.snapshotRev,
  };
}

function setCombo(session, comboId, brandId = session.mirror.brandId) {
  const b = brands.brand(brandId) ?? brands.defaultBrand();
  const combo = b.combo(comboId) ?? b.firstCombo();
  if (!combo) return false;
  session.mirror.brandId = b.id;
  session.mirror.comboId = combo.id;
  session.mirror.pieces = combo.pieces.map((p) => ({ ...p }));
  return true;
}

function broadcast(storeId, event) {
  const payload = `data: ${JSON.stringify(event)}\n\n`;
  for (const res of screens.get(storeId) ?? []) res.write(payload);
}

function activeSession(storeId) {
  for (const s of sessions.values()) if (s.storeId === storeId) return s;
  return null;
}

function endSession(session, reason = 'end') {
  if (!sessions.has(session.id)) return;
  fit.cancel(session);
  sessions.delete(session.id);
  clearTimeout(session.timer);
  broadcast(session.storeId, { type: 'end', reason, channel: session.channel, firstName: session.profile.firstName ?? null, locale: session.locale });
  log(`◼ oturum bitti  ${session.storeId}  (${reason})`);
}

function touch(session) {
  clearTimeout(session.timer);
  session.timer = setTimeout(() => endSession(session, 'timeout'), session.fitState === 'processing' ? 330000 : SESSION_TIMEOUT_MS);
}

/**
 * @param channel 'app' (Passby uygulaması) · 'web' (QR/NFC ile tarayıcı, kurulumsuz) · 'walkup' (ekrana dokunan) · 'demo'
 */
function startSession({ storeId, level, locale, device, profile, channel = 'app' }, verified = null) {
  const previous = activeSession(storeId);
  if (previous) endSession(previous, 'replaced');
  const session = {
    id: randomUUID(),
    storeId,
    level: level === 'personal' ? 'personal' : 'anonymous',
    locale: locale === 'en' ? 'en' : 'tr',
    device: str(device, 24) || 'iPhone',
    profile: sanitizeProfile(profile, level),
    index: 0,
    tryOn: false,
    game: 'idle',
    coupon: null,
    verified,
    channel,
    mirror: { on: false, brandId: null, comboId: null, pieces: [], snapshotSeq: 0, snapshotRev: 0 },
    snapshot: null,
    cameraKey: randomUUID(),
    startedAt: Date.now(),
  };
  session.looks = recommend(storeId, session.profile);
  sessions.set(session.id, session);
  if (channel === 'app') metrics.count(storeId, 'appSessions');
  touch(session);
  broadcast(storeId, { type: 'takeover', session: publicState(session).session });
  log(`▶ vitrin ele geçirildi  ${storeId}  ${session.level}${session.profile.firstName ? ` (${session.profile.firstName})` : ''}  ${session.looks.length} öneri${verified ? '  · Bluetooth ile doğrulandı' : ''}`);
  return session;
}

function handleAction(session, action, args = {}) {
  touch(session);
  const n = session.looks.length;
  if (['mirror.off', 'mirror.on', 'mirror.brand', 'mirror.swap', 'mirror.combo', 'next', 'prev', 'spin', 'tryon'].includes(action) && session.fitState) {
    fit.cancel(session);
    broadcast(session.storeId, { type: 'fit', state: null });
  }
  const mirrorResult = () => {
    broadcast(session.storeId, { type: 'mirror', mirror: mirrorView(session) });
    return { ok: true, mirror: mirrorView(session) };
  };
  switch (action) {
    case 'mirror.on':
      const fallbackBrand = brands.brand(session.storeId) ? session.storeId : undefined;
      if (args.brand ? !setCombo(session, null, String(args.brand)) : !session.mirror.comboId && !setCombo(session, null, fallbackBrand)) {
        return { ok: false, error: 'feed_unavailable' };
      }
      session.mirror.phone = args.camera === 'phone';
      session.frame = null;
      session.mirror.on = true;
      session.tryOn = false;
      log(`🪞 canlı ayna açıldı  ${session.storeId}  (${session.mirror.comboId})`);
      return mirrorResult();
    case 'mirror.off':
      session.mirror.on = false;
      session.frame = null;
      return mirrorResult();
    case 'mirror.brand':
      if (!setCombo(session, null, String(args.brand ?? ''))) return { ok: false, error: 'unknown brand' };
      return mirrorResult();
    case 'mirror.combo':
      if (!setCombo(session, String(args.comboId ?? ''), args.brand ? String(args.brand) : undefined)) return { ok: false, error: 'unknown combo' };
      return mirrorResult();
    case 'mirror.swap': {
      const piece = session.mirror.pieces.find((p) => p.slot === args.slot);
      if (!piece) return { ok: false, error: 'unknown slot' };
      const b = brands.brand(session.mirror.brandId) ?? brands.defaultBrand();
      piece.itemId = b.nextItem(piece.slot, piece.itemId, args.step === -1 ? -1 : 1) ?? piece.itemId;
      return mirrorResult();
    }
    case 'mirror.snapshot':
      if (!session.mirror.on) return { ok: false, error: 'mirror off' };
      session.mirror.snapshotSeq += 1;
      return mirrorResult();
    case 'next':
    case 'prev':
      session.index = (session.index + (action === 'next' ? 1 : -1) + n) % n;
      session.tryOn = false;
      // Ürünü "üzerinde dene" ile açılan ayna, ürün değişince kapanır (kombin aynası açık kalır).
      if (session.mirror.on && !session.mirror.comboId) session.mirror.on = false;
      broadcast(session.storeId, { type: 'look', index: session.index });
      return { ok: true, index: session.index };
    case 'tryon': {
      // Gerçek marka ürünü (fotoğraflı): manken yerine vitrin kamerasında, kullanıcının üzerinde dene.
      const look = catalog.looks.find((l) => l.id === session.looks[session.index]?.id);
      if (look?.image) {
        session.tryOn = !session.tryOn;
        session.mirror.phone = args.camera === 'phone';
        session.frame = null;
        session.mirror.on = session.tryOn;
        if (session.tryOn) {
          session.mirror.brandId = look.store;
          session.mirror.comboId = null;
          session.mirror.pieces = [{ slot: look.slot, itemId: look.id }];
        }
        broadcast(session.storeId, { type: 'mirror', mirror: mirrorView(session) });
        return { ok: true, tryOn: session.tryOn, mirror: mirrorView(session) };
      }
    }
      session.tryOn = !session.tryOn;
      broadcast(session.storeId, { type: 'tryon', on: session.tryOn });
      return { ok: true, tryOn: session.tryOn };
    case 'spin':
      if (session.game === 'spinning') return { ok: true };
      metrics.count(session.storeId, 'spins');
      session.mirror.on = false;
      session.frame = null;
      session.game = 'spinning';
      session.tryOn = false;
      broadcast(session.storeId, { type: 'spin' });
      return { ok: true };
    case 'stop': {
      if (session.coupon) return { ok: true, prizeIndex: session.coupon.prizeIndex, coupon: session.coupon };
      const prizeIndex = drawPrize();
      const prize = catalog.prizes[prizeIndex];
      const minutes = catalog.couponMinutes?.game ?? 180;
      const code = couponCode(session.storeId);
      session.coupon = coupons.issue({
        code,
        storeId: session.storeId,
        kind: prize.kind,
        value: prize.value,
        prizeId: prize.id,
        prizeIndex,
        expiresAtMs: Date.now() + minutes * 60 * 1000,
        channel: session.channel,
        url: `${publicBase()}/c/${code}`,
      });
      metrics.count(session.storeId, 'coupons');
      session.game = 'done';
      // Ekrana dokunan misafir: ödül ekranda bir süre kalır, sonra vitrin bekleme ekranına döner.
      if (session.channel === 'walkup') {
        clearTimeout(session.timer);
        session.timer = setTimeout(() => endSession(session, 'walkup'), WALKUP_HOLD_MS);
      }
      broadcast(session.storeId, { type: 'stop', prizeIndex, coupon: session.coupon });
      log(`★ çark  ${session.storeId}  → ${prize.id}  ${session.coupon.code}`);
      return { ok: true, prizeIndex, coupon: session.coupon };
    }
    case 'end':
      endSession(session);
      return { ok: true };
    default:
      return null;
  }
}

// ---------------------------------------------------------------------------
// HTTP

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
};

function sendJSON(res, status, body) {
  res.writeHead(status, { 'Content-Type': MIME['.json'], 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(body));
}

async function readBody(req, limit = MAX_BODY_BYTES) {
  let size = 0;
  const chunks = [];
  for await (const chunk of req) {
    size += chunk.length;
    if (size > limit) throw new Error('too large');
    chunks.push(chunk);
  }
  return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
}

async function serveStatic(res, pathname) {
  const file = pathname === '/' ? 'index.html' : pathname.slice(1);
  const resolved = path.normalize(path.join(PUBLIC_DIR, file));
  if (!resolved.startsWith(PUBLIC_DIR)) return sendJSON(res, 403, { error: 'forbidden' });
  try {
    const data = await readFile(resolved);
    res.writeHead(200, { 'Content-Type': MIME[path.extname(resolved)] ?? 'application/octet-stream', 'Cache-Control': 'no-cache' });
    res.end(data);
  } catch {
    sendJSON(res, 404, { error: 'not found' });
  }
}

/** QR/NFC ya da ekrana dokunarak gelen misafir: tercih bilinmiyor, vitrin mağazanın öne çıkanlarını gösterir. */
const GUEST_PROFILE = { fit: 'unspecified', sizes: {}, styles: [], colors: [], categories: [] };

/** Kuponun herkese açık görünümü (kupon sayfası, kasa). */
function couponView(c) {
  return {
    code: c.code, cashier: c.cashier, kind: c.kind, value: c.value, storeId: c.storeId,
    storeName: storeById.get(c.storeId)?.name ?? c.storeId, expiresAtMs: c.expiresAtMs,
    redeemed: Boolean(c.redeemedAt), redeemedAt: c.redeemedAt, url: c.url,
  };
}

/** Telefon tarayıcısındaki Passby Web'e yalnızca kendi oturumunun durumu gider. */
function webState(session) {
  return {
    active: true,
    storeId: session.storeId,
    index: session.index,
    looks: session.looks.map((l) => l.id),
    game: session.game,
    tryOn: session.tryOn,
    coupon: session.coupon ? couponView(session.coupon) : null,
  };
}

const PAGES = { '/w': 'web.html', '/kasa': 'kasa.html', '/panel': 'panel.html' };

const DEMO_PROFILE = {
  fit: 'unspecified',
  sizes: { top: 'M', bottom: '32', shoe: '42' },
  heightCm: 176,
  styles: ['minimal', 'classic', 'smart'],
  colors: ['camel', 'black', 'sand'],
  categories: ['outerwear', 'tops'],
};

const fit = createTryOn({ sessions, mirrorView, broadcast, touch, readBody, sendJSON, isLocal, isTV });
const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host ?? 'localhost'}`);
  const { pathname } = url;
  try {
    if (pathname === '/api/fit' || pathname === '/api/fit-worker') return await fit.route(req, res, url);
    if (req.method === 'GET' && pathname === '/api/health') {
      return sendJSON(res, 200, { ok: true, name: os.hostname().replace(/\.local$/, '') + ' · Passby Vitrin', stores: catalog.stores.map((s) => s.id), activeSessions: sessions.size, beacon });
    }
    if (req.method === 'GET' && pathname === '/api/link-secret') {
      // Yalnızca aynı bilgisayardaki vitrin uygulaması (Passby Vitrin.app) alabilir.
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      return sendJSON(res, 200, { secret: LINK_SECRET, port: PORT, lan: lanAddress() });
    }
    if (req.method === 'POST' && pathname === '/api/beacon') {
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const body = await readBody(req);
      const next = { state: str(body.state, 40), name: str(body.name, 24), store: str(body.store, 24), handshakes: Number(body.handshakes) || 0, at: Date.now() };
      if (beacon?.state !== next.state) log(`📡 Bluetooth yayını: ${next.state}${next.name ? `  (${next.name})` : ''}`);
      if (next.handshakes > (beacon?.handshakes ?? 0)) log(`🤝 telefon el sıkıştı  ${next.store}  (toplam ${next.handshakes})`);
      beacon = next;
      return sendJSON(res, 200, { ok: true });
    }
    if (pathname === '/api/mirror-diag') {
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      if (req.method === 'POST') {
        mirrorDiag = { ...(await readBody(req)), at: new Date().toISOString() };
        return sendJSON(res, 200, { ok: true });
      }
      return sendJSON(res, 200, mirrorDiag ?? { empty: true });
    }
    if (req.method === 'GET' && pathname.startsWith('/garments/') && pathname.endsWith('.json')) {
      const id = pathname.slice('/garments/'.length, -'.json'.length);
      if (!garments.has(id)) return sendJSON(res, 404, { error: 'not ready' });
      res.writeHead(200, { 'Content-Type': MIME['.json'], 'Cache-Control': 'no-cache' });
      return res.end(await readFile(garments.file(id)));
    }
    if (pathname.startsWith('/api/garments/')) {
      // Yalnızca bu bilgisayardaki vitrin ekranı ve hazırlayıcı sekme.
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      if (req.method === 'POST' && pathname === '/api/garments/status') {
        const ids = (await readBody(req)).ids;
        if (!Array.isArray(ids)) return sendJSON(res, 400, { error: 'bad ids' });
        const list = ids.slice(0, 20).map(String);
        garments.request(list.map(findItem).filter(Boolean).map((item) => ({ item, slot: item.slot })), 2);
        return sendJSON(res, 200, { status: garments.status(list), queued: garments.queued });
      }
      if (req.method === 'GET' && pathname === '/api/garments/next') {
        const job = garments.next();
        return job ? sendJSON(res, 200, job) : sendJSON(res, 200, { idle: true });
      }
      if (req.method === 'POST' && pathname === '/api/garments/save') {
        await garments.save(url.searchParams.get('id') ?? '', await readBody(req, MAX_GARMENT_BYTES));
        return sendJSON(res, 200, { ok: true });
      }
    }
    if (req.method === 'GET' && pathname === '/api/brands') {
      return sendJSON(res, 200, { brands: brands.BRANDS.map((b) => b.summary()) });
    }
    if (req.method === 'GET' && pathname.startsWith('/api/brands/')) {
      const b = brands.brand(pathname.slice('/api/brands/'.length));
      return b ? sendJSON(res, 200, b.view()) : sendJSON(res, 404, { error: 'unknown brand' });
    }
    if (req.method === 'POST' && pathname === '/api/tv-pair') {
      const { code } = await readBody(req, 128);
      const address = req.socket.remoteAddress;
      const now = Date.now();
      for (const [ip, attempt] of tvAttempts) if (attempt.until <= now) tvAttempts.delete(ip);
      const attempt = tvAttempts.get(address) ?? { count: 0, until: now + 60000 };
      if (attempt.count >= 5) return sendJSON(res, 429, {});
      if (code !== tvCode) {
        attempt.count++;
        tvAttempts.set(address, attempt);
        return sendJSON(res, 403, {});
      }
      tvAttempts.delete(address);
      return sendJSON(res, 200, { key: tvKey });
    }
    if (pathname === '/api/camera') {
      const id = url.searchParams.get('sessionId');
      const session = sessions.get(id);
      if (!session?.mirror.on || !session.mirror.phone) return sendJSON(res, 410, {});
      if (req.method === 'POST') {
        if (req.headers['x-passby-camera'] !== session.cameraKey) return sendJSON(res, 403, {});
        const chunks = [];
        let size = 0;
        for await (const chunk of req) {
          size += chunk.length;
          if (size > 300000) return sendJSON(res, 413, {});
          chunks.push(chunk);
        }
        const jpeg = Buffer.concat(chunks);
        if (jpeg[0] !== 255 || jpeg[1] !== 216) return sendJSON(res, 400, {});
        if (!session.mirror.on || !session.mirror.phone || !sessions.has(id)) return sendJSON(res, 410, {});
        const frame = { jpeg, stamp: String(Date.now()) };
        session.frame = frame;
        clearTimeout(session.frameExpiry);
        session.frameExpiry = setTimeout(() => { session.frame = null; }, 2000);
        res.writeHead(204).end();
        return;
      }
      if (req.method === 'GET') {
        if (!isTV(req)) return sendJSON(res, 403, {});
        const frame = session.frame;
        if (!frame || frame.stamp === url.searchParams.get('after')) return res.writeHead(204).end();
        res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'no-store', 'X-Frame': frame.stamp });
        return res.end(frame.jpeg);
      }
    }
    if (req.method === 'POST' && pathname === '/api/snapshot') {
      if (!isLocal(req) && !isTV(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const body = await readBody(req, MAX_SNAPSHOT_BYTES);
      const session = sessions.get(body.sessionId);
      const match = /^data:image\/jpeg;base64,([A-Za-z0-9+/=]+)$/.exec(body.image ?? '');
      if (!session || !match) return sendJSON(res, 400, { error: 'bad snapshot' });
      session.phoneSnapshot = session.mirror.phone;
      session.snapshot = Buffer.from(match[1], 'base64');
      session.mirror.snapshotRev += 1;
      broadcast(session.storeId, { type: 'mirror', mirror: mirrorView(session) });
      log(`📸 ayna fotoğrafı  ${session.storeId}  (${Math.round(session.snapshot.length / 1024)} KB, yalnızca bellekte)`);
      return sendJSON(res, 200, { ok: true, rev: session.mirror.snapshotRev });
    }
    if (req.method === 'GET' && pathname === '/api/snapshot') {
      const session = sessions.get(url.searchParams.get('sessionId'));
      const after = Number(url.searchParams.get('after') ?? 0);
      if (session?.phoneSnapshot && req.headers['x-passby-camera'] !== session.cameraKey) return sendJSON(res, 403, {});
      if (!session?.snapshot || session.mirror.snapshotRev <= after) return sendJSON(res, 404, { error: 'not ready' });
      res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'no-store', 'X-Snapshot-Rev': String(session.mirror.snapshotRev) });
      return res.end(session.snapshot);
    }
    if (req.method === 'GET' && pathname === '/catalog.json') {
      return sendJSON(res, 200, catalog);
    }
    if (req.method === 'GET' && pathname === '/events') {
      const storeId = url.searchParams.get('store');
      if (!storeById.has(storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' });
      res.write(`data: ${JSON.stringify(publicState(activeSession(storeId)))}\n\n`);
      if (!screens.has(storeId)) screens.set(storeId, new Set());
      screens.get(storeId).add(res);
      const heartbeat = setInterval(() => res.write(': ping\n\n'), 15000);
      req.on('close', () => {
        clearInterval(heartbeat);
        screens.get(storeId)?.delete(res);
      });
      return;
    }
    if (req.method === 'POST' && pathname === '/api/takeover') {
      const body = await readBody(req);
      if (!storeById.has(body.storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      // Bluetooth kanıtı geldiyse doğrula; sahte ya da tekrar oynatılmış kanıtla ekran ele geçirilemez.
      let verified = null;
      if (body.link) {
        const check = verifyLink(body.storeId, body.link);
        if (!check.ok) {
          log(`✕ Bluetooth kanıtı reddedildi  ${body.storeId}  (${check.reason})`);
          return sendJSON(res, 403, { error: 'link_invalid', reason: check.reason });
        }
        verified = 'bluetooth';
      }
      const session = startSession({ ...body, channel: 'app' }, verified);
      return sendJSON(res, 200, { sessionId: session.id, looks: session.looks, verified, cameraKey: session.cameraKey });
    }
    if (req.method === 'POST' && pathname === '/api/action') {
      const body = await readBody(req);
      const session = sessions.get(body.sessionId);
      if (!session) return sendJSON(res, 404, { error: 'session not found' });
      const result = handleAction(session, body.action, body.args ?? {});
      return result ? sendJSON(res, 200, result) : sendJSON(res, 400, { error: 'unknown action' });
    }
    if (req.method === 'POST' && pathname === '/api/demo') {
      // Telefonsuz sunum için: vitrin ekranında "D" tuşu örnek bir anonim oturum başlatır.
      const body = await readBody(req);
      if (!storeById.has(body.storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      const session = startSession({ storeId: body.storeId, level: 'anonymous', locale: body.locale, device: 'Demo', profile: DEMO_PROFILE, channel: 'demo' });
      return sendJSON(res, 200, { sessionId: session.id });
    }
    // --- Uygulamasız müşteri: Passby Web (QR / NFC), ekrana dokunma, kupon sayfası, kasa, panel ---
    if (req.method === 'GET' && PAGES[pathname]) return serveStatic(res, `/${PAGES[pathname]}`);
    if (req.method === 'GET' && /^\/c\/[A-Z0-9-]{6,20}$/i.test(pathname)) return serveStatic(res, '/coupon.html');
    if (req.method === 'GET' && pathname === '/api/screen/qr') {
      // Vitrin ekranı (aynı bilgisayar) 30 sn'de bir yeni QR adresi alır.
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const storeId = url.searchParams.get('store');
      if (!storeById.has(storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      const now = Date.now();
      return sendJSON(res, 200, {
        url: `${publicBase()}/w?s=${storeId}&t=${qrToken(LINK_SECRET, storeId, now)}`,
        refreshInMs: QR_WINDOW_MS - (now % QR_WINDOW_MS) + 200,
        public: Boolean(tunnelURL || process.env.PUBLIC_URL),
      });
    }
    if (req.method === 'POST' && pathname === '/api/walkup') {
      // Ekrana dokunan misafir (telefonsuz): çark hemen döner, birkaç saniye sonra durur.
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const body = await readBody(req);
      if (!storeById.has(body.storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      const current = activeSession(body.storeId);
      if (current && current.channel !== 'walkup') return sendJSON(res, 409, { error: 'busy' });
      if (current && current.game === 'spinning') return sendJSON(res, 200, { ok: true, spinning: true });
      const session = startSession({ storeId: body.storeId, level: 'anonymous', locale: body.locale, device: 'Vitrin', profile: GUEST_PROFILE, channel: 'walkup' });
      metrics.count(body.storeId, 'walkupSpins');
      handleAction(session, 'spin');
      setTimeout(() => sessions.has(session.id) && handleAction(session, 'stop'), 3200);
      return sendJSON(res, 200, { ok: true });
    }
    if (req.method === 'POST' && pathname === '/api/web/claim') {
      // Telefon tarayıcısı: QR (dönen imza) ya da NFC (etiket imzası) ile vitrine bağlanır.
      const body = await readBody(req);
      const storeId = str(body.s, 24);
      if (!storeById.has(storeId)) return sendJSON(res, 404, { error: 'unknown store' });
      const current = activeSession(storeId);
      // Sayfa yenilendi: kendi oturumu hâlâ açıksa (oturum kimliği gizli) yeniden imza istenmez.
      if (current && body.sessionId && current.id === body.sessionId) return sendJSON(res, 200, { sessionId: current.id, state: webState(current) });
      const via = body.n ? 'nfc' : 'qr';
      const valid = via === 'nfc' ? verifyNfcToken(LINK_SECRET, storeId, body.n) : verifyQrToken(LINK_SECRET, storeId, body.t);
      if (!valid) {
        log(`✕ web bağlantısı reddedildi  ${storeId}  (${via} imzası geçersiz ya da süresi dolmuş)`);
        return sendJSON(res, 403, { error: 'expired' });
      }
      if (current && !['walkup', 'demo'].includes(current.channel)) return sendJSON(res, 409, { error: 'busy' });
      metrics.count(storeId, via === 'nfc' ? 'nfcTaps' : 'qrScans');
      const session = startSession({ storeId, level: 'anonymous', locale: body.locale, device: 'Telefon · web', profile: GUEST_PROFILE, channel: 'web' });
      log(`📱 uygulamasız bağlantı  ${storeId}  (${via === 'nfc' ? 'NFC etiketi' : 'QR'})`);
      return sendJSON(res, 200, { sessionId: session.id, state: webState(session) });
    }
    if (req.method === 'GET' && pathname === '/api/web/state') {
      const session = sessions.get(url.searchParams.get('sessionId'));
      return sendJSON(res, 200, session ? webState(session) : { active: false });
    }
    if (req.method === 'GET' && pathname.startsWith('/api/coupon/')) {
      const coupon = coupons.get(decodeURIComponent(pathname.slice('/api/coupon/'.length)).toUpperCase());
      return coupon ? sendJSON(res, 200, couponView(coupon)) : sendJSON(res, 404, { error: 'not found' });
    }
    if (req.method === 'POST' && pathname === '/api/coupons/redeem') {
      // Kasa (bu bilgisayar): 4 haneli kasa kodu ya da tam kupon kodu.
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const result = coupons.redeem((await readBody(req)).code);
      if (result.ok) {
        metrics.count(result.coupon.storeId, 'redeemed');
        log(`🧾 kupon kasada kullanıldı  ${result.coupon.storeId}  ${result.coupon.code}`);
      }
      return sendJSON(res, result.ok ? 200 : 400, { ...result, coupon: result.coupon ? couponView(result.coupon) : null });
    }
    if (req.method === 'GET' && pathname === '/api/panel') {
      if (!isLocal(req)) return sendJSON(res, 403, { error: 'forbidden' });
      const base = publicBase();
      return sendJSON(res, 200, {
        publicBase: base,
        tunnel: Boolean(tunnelURL),
        funnel: FUNNEL,
        metrics: metrics.summary(catalog.stores.map((st) => st.id)),
        stores: catalog.stores.map((st) => ({ id: st.id, name: st.name, nfcURL: `${base}/w?s=${st.id}&n=${nfcToken(LINK_SECRET, st.id)}`, live: activeSession(st.id)?.channel ?? null })),
        recentCoupons: coupons.all().sort((a, b) => b.issuedAt - a.issuedAt).slice(0, 12).map(couponView),
      });
    }
    if (req.method === 'GET') return serveStatic(res, pathname);
    sendJSON(res, 405, { error: 'method not allowed' });
  } catch (error) {
    sendJSON(res, 400, { error: 'bad request' });
  }
});

// ---------------------------------------------------------------------------
// Başlatma + Bonjour

function lanAddress() {
  for (const addresses of Object.values(os.networkInterfaces())) {
    for (const a of addresses ?? []) {
      if (a.family === 'IPv4' && !a.internal) return a.address;
    }
  }
  return null;
}

function log(message) {
  const time = new Date().toLocaleTimeString('tr-TR');
  console.log(`\x1b[2m${time}\x1b[0m  ${message}`);
}

let bonjour = null;
let tunnel = null;

brands.startAll(log);
// Marka akışları geldikçe aynada giyilecek ürünleri arka planda hazırla.
setInterval(queueBrandGarments, 20 * 1000).unref();
setTimeout(queueBrandGarments, 4000).unref();

server.listen(PORT, '0.0.0.0', () => {
  const lan = lanAddress();
  const publicURL = `http://${lan ?? 'localhost'}:${PORT}`;
  console.log('\n\x1b[38;5;202m  passby\x1b[0m vitrin sunucusu çalışıyor\n');
  console.log(`  Telefon kamerası için TV kodu: ${tvCode}`);
  console.log(`  Vitrin ekranları:`);
  for (const store of catalog.stores) console.log(`    ${store.name.padEnd(14)} http://localhost:${PORT}/?store=${store.id}`);
  console.log(`\n  Telefon bu adrese bağlanır: ${publicURL}`);
  if (process.platform === 'darwin') {
    bonjour = spawn('dns-sd', ['-R', 'Passby Vitrin', '_passby._tcp', 'local', String(PORT), `url=${publicURL}`], { stdio: 'ignore' });
    bonjour.on('error', () => { bonjour = null; });
    garments.startWorker();
    tunnel = startTunnel(PORT, log, (u) => { tunnelURL = u; });
    console.log(`  Bonjour: _passby._tcp olarak yayınlanıyor (aynı Wi‑Fi'daki telefonlar otomatik bulur)`);
  }
  console.log(`\n  İpucu: vitrin ekranında "D" tuşu telefonsuz demo oturumu başlatır, "F" tam ekran yapar.\n`);
});

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => {
    bonjour?.kill();
    tunnel?.kill();
    garments.stopWorker();
    process.exit(0);
  });
}
process.on('exit', () => {
  garments.stopWorker();
  tunnel?.kill();
});
