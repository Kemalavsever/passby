// Passby Link — vitrin ekranının Bluetooth üzerinden "şu an buradayım" kanıtı.
//
// Vitrin (Mac uygulaması / Android TV) Bluetooth ile yayın yapar. Telefon yakına gelince bağlanır,
// rastgele bir "nonce" yazar; vitrin bunu yalnızca kendisinin bildiği anahtarla imzalar:
//
//   proof = HMAC-SHA256(secret, "passby-link/v1|<storeId>|<nonce>")   (hex)
//
// nonce = 8 bayt zaman damgası (ms, big-endian) + 8 bayt rastgele → 32 hex karakter.
// Telefon nonce + proof'u vitrin sunucusuna iletir; sunucu imzayı, süreyi (±120 sn) ve tek
// kullanımlığı doğrular. Kaydedip sonra tekrar gönderme (replay) ya da başka ekranın kanıtı reddedilir.

import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { chmod, readFile, writeFile } from 'node:fs/promises';

export const LINK_VERSION = 'passby-link/v1';
export const MAX_AGE_MS = 120_000;

export function proofFor(secret, storeId, nonceHex) {
  return createHmac('sha256', Buffer.from(secret, 'hex')).update(`${LINK_VERSION}|${storeId}|${nonceHex}`).digest('hex');
}

export function nonceTime(nonceHex) {
  return Number(Buffer.from(nonceHex.slice(0, 16), 'hex').readBigUInt64BE());
}

/** Dosyadaki ortak anahtarı okur; yoksa üretip yalnızca sahibinin okuyabileceği şekilde kaydeder. */
export async function loadSecret(file) {
  try {
    const value = (await readFile(file, 'utf8')).trim();
    if (/^[0-9a-f]{64}$/.test(value)) return value;
  } catch {}
  const secret = randomBytes(32).toString('hex');
  await writeFile(file, `${secret}\n`, { mode: 0o600 });
  await chmod(file, 0o600);
  return secret;
}

export function createLinkVerifier(secret, { now = () => Date.now() } = {}) {
  /** @type {Map<string, number>} kullanılmış nonce → son geçerlilik zamanı */
  const used = new Map();

  return function verify(storeId, link) {
    if (!link || typeof link !== 'object') return { ok: false, reason: 'missing' };
    const { nonce, proof } = link;
    if (typeof nonce !== 'string' || !/^[0-9a-f]{32}$/.test(nonce)) return { ok: false, reason: 'format' };
    if (typeof proof !== 'string' || !/^[0-9a-f]{64}$/.test(proof)) return { ok: false, reason: 'format' };

    const current = now();
    for (const [key, expires] of used) if (expires < current) used.delete(key);

    if (Math.abs(current - nonceTime(nonce)) > MAX_AGE_MS) return { ok: false, reason: 'expired' };
    if (used.has(nonce)) return { ok: false, reason: 'replayed' };

    const expected = Buffer.from(proofFor(secret, storeId, nonce), 'hex');
    if (!timingSafeEqual(expected, Buffer.from(proof, 'hex'))) return { ok: false, reason: 'signature' };

    used.set(nonce, current + MAX_AGE_MS * 2);
    return { ok: true };
  };
}
