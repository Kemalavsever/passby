// node --test display/
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createLinkVerifier, nonceTime, proofFor } from './link.mjs';

const vector = JSON.parse(readFileSync(new URL('../shared/link-test-vector.json', import.meta.url), 'utf8'));
const secret = vector.secret;

function nonceAt(ms) {
  const buf = Buffer.alloc(16);
  buf.writeBigUInt64BE(BigInt(ms));
  buf.fill(7, 8);
  return buf.toString('hex');
}

test('ortak test vektörü (Mac uygulaması ve openssl ile aynı)', () => {
  assert.equal(proofFor(vector.secret, vector.storeId, vector.nonce), vector.proof);
});

test('geçerli kanıt bir kez kabul edilir, tekrar gönderilirse reddedilir', () => {
  const now = 1_800_000_000_000;
  const verify = createLinkVerifier(secret, { now: () => now });
  const nonce = nonceAt(now - 5_000);
  const link = { nonce, proof: proofFor(secret, 'kavak', nonce) };
  assert.deepEqual(verify('kavak', link), { ok: true });
  assert.deepEqual(verify('kavak', link), { ok: false, reason: 'replayed' });
});

test('başka vitrinin kanıtı, eski kanıt ve bozuk imza reddedilir', () => {
  const now = 1_800_000_000_000;
  const verify = createLinkVerifier(secret, { now: () => now });
  const fresh = nonceAt(now);
  assert.equal(verify('mono', { nonce: fresh, proof: proofFor(secret, 'kavak', fresh) }).reason, 'signature');

  const old = nonceAt(now - 3 * 60_000);
  assert.equal(verify('kavak', { nonce: old, proof: proofFor(secret, 'kavak', old) }).reason, 'expired');

  const wrongKey = 'ff'.repeat(32);
  assert.equal(verify('kavak', { nonce: fresh, proof: proofFor(wrongKey, 'kavak', fresh) }).reason, 'signature');
  assert.equal(verify('kavak', { nonce: 'xyz', proof: 'abc' }).reason, 'format');
  assert.equal(verify('kavak', undefined).reason, 'missing');
});

test('nonce zaman damgası çözülür', () => {
  assert.equal(nonceTime(nonceAt(1_234_567)), 1_234_567);
});
