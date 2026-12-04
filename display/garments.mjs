// Canlı Ayna kıyafet hazırlığı — ürün fotoğraflarından kıyafet parçalarını önceden keser ve diske kaydeder.
//
// Ürün fotoğrafındaki mankeni bulan büyük model (silüet maskeli) Mac'teki vitrin uygulamasının Safari motorunda
// çöküyor; ayrıca her açılışta yeniden hesaplamak sunumu bekletir. Bu yüzden hazırlık bir kez, arka planda görünmez
// bir Chrome sekmesinde (`prepare.html`) yapılır; sonuç `display/.garments/<ürün>.json` olarak saklanır ve
// ayna bunu anında yükler.
//
// Sıra: telefondan/aynadan istenen ürün → kombinlerin ilk ürünleri → markaların diğer ürünleri.

import { spawn, execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { mkdir, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';

const CHROME_CANDIDATES = [
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
];
const WORKER_MARK = 'passby-garment-worker';
const SAFE_ID = /^[a-z0-9-]{1,64}$/i;

export function createGarments({ dir, port, log = () => {} }) {
  /** id → { item, slot, priority, at } */
  const pending = new Map();
  const failed = new Map();
  let working = null;
  let worker = null;

  const file = (id) => path.join(dir, `${id}.json`);
  const has = (id) => SAFE_ID.test(id) && existsSync(file(id));

  function request(entries, priority) {
    let added = 0;
    for (const { item, slot } of entries) {
      if (!item?.id || !SAFE_ID.test(item.id) || has(item.id) || failed.has(item.id) || working === item.id) continue;
      const current = pending.get(item.id);
      if (current && current.priority >= priority) continue;
      pending.set(item.id, { item, slot, priority, at: current?.at ?? Date.now() });
      added++;
    }
    return added;
  }

  /** Hazırlayıcı sekmenin sıradaki işi (öncelik yüksek, sonra en eski). */
  function next() {
    let best = null;
    for (const job of pending.values()) {
      if (!best || job.priority > best.priority || (job.priority === best.priority && job.at < best.at)) best = job;
    }
    if (!best) return null;
    pending.delete(best.item.id);
    working = best.item.id;
    return { item: best.item, slot: best.slot };
  }

  async function save(id, body) {
    if (!SAFE_ID.test(id)) throw new Error('bad id');
    working = null;
    if (body.error) {
      failed.set(id, body.error);
      log(`✕ ayna kıyafeti hazırlanamadı  ${id}: ${body.error}`);
      return;
    }
    await mkdir(dir, { recursive: true });
    await writeFile(file(id), JSON.stringify({ id, views: body.views, at: Date.now() }));
    log(`👕 ayna kıyafeti hazır  ${id}  (${body.views.length} açı, sırada ${pending.size})`);
  }

  function status(ids) {
    return Object.fromEntries(ids.map((id) => [id, has(id) ? 'ready' : failed.has(id) ? 'failed' : 'pending']));
  }

  function startWorker() {
    const chrome = CHROME_CANDIDATES.find((p) => existsSync(p));
    if (!chrome) {
      log('✕ Chrome bulunamadı — ayna kıyafetleri hazırlanamıyor (Google Chrome kurulu olmalı)');
      return;
    }
    // Önceki çalışmadan kalan görünmez sekme varsa kapat.
    try { execFileSync('pkill', ['-f', WORKER_MARK]); } catch {}
    const profile = path.join(os.tmpdir(), WORKER_MARK);
    worker = spawn(chrome, [
      '--headless=new', `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check',
      '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--mute-audio',
      `http://localhost:${port}/prepare.html`,
    ], { stdio: 'ignore' });
    log('🧵 ayna kıyafet hazırlayıcısı başladı (görünmez Chrome sekmesi)');
    worker.on('exit', (code) => {
      worker = null;
      if (code !== null && !stopping) setTimeout(startWorker, 5000);
    });
  }

  let stopping = false;
  function stopWorker() {
    stopping = true;
    worker?.kill();
  }

  return { has, file, request, next, save, status, startWorker, stopWorker, get queued() { return pending.size; } };
}
