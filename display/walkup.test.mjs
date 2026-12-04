import assert from 'node:assert/strict';
import { mkdtempSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createCouponBook, nfcToken, qrToken, verifyNfcToken, verifyQrToken } from './walkup.mjs';

const SECRET = 'ab'.repeat(32);
const T = 1_800_000_000_000;

test('QR imzası 30 sn değişir, önceki pencere de kabul edilir, daha eskisi reddedilir', () => {
  const token = qrToken(SECRET, 'kigili', T);
  assert.equal(verifyQrToken(SECRET, 'kigili', token, T), true);
  assert.equal(verifyQrToken(SECRET, 'kigili', token, T + 30_000), true);
  assert.equal(verifyQrToken(SECRET, 'kigili', token, T + 61_000), false);
  assert.notEqual(qrToken(SECRET, 'kigili', T + 30_000), token);
});

test('QR imzası başka mağazada ve bozuk girdide geçmez', () => {
  const token = qrToken(SECRET, 'kigili', T);
  assert.equal(verifyQrToken(SECRET, 'koton', token, T), false);
  assert.equal(verifyQrToken(SECRET, 'kigili', 'kısa', T), false);
  assert.equal(verifyQrToken(SECRET, 'kigili', undefined, T), false);
});

test('NFC imzası mağazaya özel ve kalıcı', () => {
  assert.equal(verifyNfcToken(SECRET, 'koton', nfcToken(SECRET, 'koton')), true);
  assert.equal(verifyNfcToken(SECRET, 'kigili', nfcToken(SECRET, 'koton')), false);
});

test('kasa kodu benzersiz; kupon bir kez kullanılır; süresi dolan reddedilir', () => {
  let now = T;
  const book = createCouponBook(path.join(mkdtempSync(path.join(os.tmpdir(), 'pb-')), 'c.json'), { now: () => now });
  const a = book.issue({ code: 'PB-KIG-AAAA', expiresAtMs: T + 60_000 });
  const b = book.issue({ code: 'PB-KIG-BBBB', expiresAtMs: T + 60_000 });
  assert.match(a.cashier, /^\d{4}$/);
  assert.notEqual(a.cashier, b.cashier);
  assert.equal(book.redeem(a.cashier).ok, true);
  assert.equal(book.redeem(a.code).error, 'already_used');
  now = T + 61_000;
  assert.equal(book.redeem('pb-kig-bbbb').error, 'expired');
  assert.equal(book.redeem('0000').error, 'not_found');
});
