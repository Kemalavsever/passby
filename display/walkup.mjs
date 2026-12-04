// Uygulamasız müşteri ("yoldan geçen") — Passby Web, kasa kodu ve ölçüm.
//
// Uygulaması olmayan biri vitrine üç yoldan katılır:
//   1) Ekrana dokunur → çark döner, kazandığı kupon ekranda 4 haneli kasa koduyla görünür (telefon gerekmez).
//   2) Ekrandaki QR'ı telefon kamerasıyla okutur → tarayıcıda Passby Web açılır (kurulum yok), vitrini yönetir.
//   3) Vitrindeki NFC etiketine telefonunu dokundurur → aynı sayfa.
//
// QR'daki imza 30 sn'de bir değişir (fotoğrafı çekilip evden bağlanılamaz; ~1 dk geçerli).
// NFC etiketi sabittir; etiketin imzası mağazaya özeldir ve yalnızca bu sunucu üretebilir.

import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { readFile, writeFile } from 'node:fs/promises';

export const QR_WINDOW_MS = 30_000;

const sign = (secret, text, length) =>
  createHmac('sha256', Buffer.from(secret, 'hex')).update(text).digest('base64url').slice(0, length);

function same(a, b) {
  const x = Buffer.from(String(a));
  const y = Buffer.from(String(b));
  return x.length === y.length && timingSafeEqual(x, y);
}

/** Ekrandaki QR'ın o anki imzası (30 sn'lik pencere). */
export function qrToken(secret, storeId, now = Date.now()) {
  return sign(secret, `passby-web/v1|qr|${storeId}|${Math.floor(now / QR_WINDOW_MS)}`, 10);
}

/** QR imzası geçerli mi? Şimdiki ve bir önceki pencere kabul edilir (en fazla ~60 sn). */
export function verifyQrToken(secret, storeId, token, now = Date.now()) {
  if (typeof token !== 'string' || token.length !== 10) return false;
  const window = Math.floor(now / QR_WINDOW_MS);
  return [window, window - 1].some((w) => same(token, sign(secret, `passby-web/v1|qr|${storeId}|${w}`, 10)));
}

/** Vitrindeki NFC etiketinin kalıcı imzası. */
export function nfcToken(secret, storeId) {
  return sign(secret, `passby-web/v1|nfc|${storeId}`, 12);
}

export function verifyNfcToken(secret, storeId, token) {
  return typeof token === 'string' && same(token, nfcToken(secret, storeId));
}

// ---------------------------------------------------------------------------
// Kupon defteri — kasada 4 haneli kodla ya da tam kodla kullanılır.

export function createCouponBook(file, { now = () => Date.now() } = {}) {
  /** @type {Map<string, any>} kupon kodu → kupon */
  const coupons = new Map();
  let saveTimer = null;

  async function load() {
    try {
      for (const c of JSON.parse(await readFile(file, 'utf8'))) coupons.set(c.code, c);
    } catch {}
  }

  function save() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => writeFile(file, JSON.stringify([...coupons.values()])).catch(() => {}), 300);
  }

  const active = (c) => !c.redeemedAt && c.expiresAtMs > now();

  /** Kullanılmamış, süresi dolmamış kuponlar arasında benzersiz 4 haneli kasa kodu. */
  function cashierCode() {
    const taken = new Set([...coupons.values()].filter(active).map((c) => c.cashier));
    for (let i = 0; i < 50; i++) {
      const code = String(1000 + (randomBytes(2).readUInt16BE() % 9000));
      if (!taken.has(code)) return code;
    }
    return String(1000 + (randomBytes(2).readUInt16BE() % 9000));
  }

  function issue(coupon) {
    const entry = { ...coupon, cashier: cashierCode(), issuedAt: now(), redeemedAt: null };
    coupons.set(entry.code, entry);
    save();
    return entry;
  }

  /** Kasa: 4 haneli kasa kodu ya da tam kupon kodu. */
  function find(input) {
    const text = String(input ?? '').trim().toUpperCase();
    if (/^\d{4}$/.test(text)) {
      const matches = [...coupons.values()].filter((c) => c.cashier === text);
      return matches.find(active) ?? matches.sort((a, b) => b.issuedAt - a.issuedAt)[0] ?? null;
    }
    return coupons.get(text) ?? null;
  }

  function redeem(input) {
    const coupon = find(input);
    if (!coupon) return { ok: false, error: 'not_found' };
    if (coupon.redeemedAt) return { ok: false, error: 'already_used', coupon };
    if (coupon.expiresAtMs <= now()) return { ok: false, error: 'expired', coupon };
    coupon.redeemedAt = now();
    save();
    return { ok: true, coupon };
  }

  return { load, issue, find, redeem, get: (code) => coupons.get(code) ?? null, all: () => [...coupons.values()] };
}

// ---------------------------------------------------------------------------
// Ölçüm — reklam platformunun hunisi. Kişisel veri yok, yalnızca sayaçlar.

export const FUNNEL = [
  ['walkupSpins', 'Ekrana dokunup çeviren'],
  ['qrScans', 'QR okutan'],
  ['nfcTaps', 'NFC dokunduran'],
  ['appSessions', 'Uygulamayla bağlanan'],
  ['spins', 'Çark çeviren (toplam)'],
  ['coupons', 'Kupon alan'],
  ['redeemed', 'Kasada kullanan'],
];

export function createMetrics(file) {
  /** { [storeId]: { [day]: { [key]: n } } } */
  let data = {};
  let saveTimer = null;
  const day = () => new Date().toISOString().slice(0, 10);

  return {
    async load() {
      try { data = JSON.parse(await readFile(file, 'utf8')); } catch {}
    },
    count(storeId, key, n = 1) {
      const today = ((data[storeId] ??= {})[day()] ??= {});
      today[key] = (today[key] ?? 0) + n;
      clearTimeout(saveTimer);
      saveTimer = setTimeout(() => writeFile(file, JSON.stringify(data)).catch(() => {}), 500);
    },
    /** Mağaza başına bugün ve tüm zamanlar. */
    summary(storeIds) {
      const sum = (days) => Object.fromEntries(FUNNEL.map(([key]) => [key, days.reduce((s, d) => s + (d[key] ?? 0), 0)]));
      return Object.fromEntries(storeIds.map((id) => {
        const days = data[id] ?? {};
        return [id, { today: sum([days[day()] ?? {}]), total: sum(Object.values(days)) }];
      }));
    },
  };
}

// ---------------------------------------------------------------------------
// Genel adres: müşterinin telefonu mağaza Wi‑Fi'ında değil (mobil veri). cloudflared kuruluysa ücretsiz
// "quick tunnel" açılır ve QR bu https adresini gösterir; yoksa aynı Wi‑Fi için yerel ağ adresi kullanılır.

const CLOUDFLARED = ['/opt/homebrew/bin/cloudflared', '/usr/local/bin/cloudflared'];

export function startTunnel(port, log, onURL) {
  if (process.env.PASSBY_TUNNEL === '0') return null;
  const bin = CLOUDFLARED.find((p) => existsSync(p));
  if (!bin) return null;
  const child = spawn(bin, ['tunnel', '--no-autoupdate', '--url', `http://localhost:${port}`], { stdio: ['ignore', 'pipe', 'pipe'] });
  const scan = (chunk) => {
    const match = /https:\/\/[a-z0-9-]+\.trycloudflare\.com/.exec(String(chunk));
    if (match) {
      log(`🌍 genel adres (mobil veriden erişim): ${match[0]}`);
      onURL(match[0]);
    }
  };
  child.stdout.on('data', scan);
  child.stderr.on('data', scan);
  child.on('error', () => {});
  log('🌍 cloudflared tüneli açılıyor…');
  return child;
}
