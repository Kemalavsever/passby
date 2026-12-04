// Canlı Ayna kıyafet hazırlayıcısı — sunucunun başlattığı görünmez Chrome sekmesinde çalışır.
// Sunucudan sıradaki ürünü alır, ürün fotoğraflarından kıyafet parçalarını keser ve sonucu sunucuya kaydeder.

import { loadImagePose, prepareGarment, serializeGarment } from './mirror.js';

const out = document.getElementById('log');
const say = (line) => {
  out.textContent = `${new Date().toLocaleTimeString('tr-TR')}  ${line}\n${out.textContent}`.slice(0, 20000);
};
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function save(id, body) {
  await fetch(`/api/garments/save?id=${encodeURIComponent(id)}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
}

async function run() {
  const pose = await loadImagePose();
  say('model hazır');
  for (;;) {
    let job;
    try {
      job = await (await fetch('/api/garments/next')).json();
    } catch {
      await wait(3000); // sunucu yeniden başlıyor olabilir
      continue;
    }
    if (job.idle) {
      await wait(2000);
      continue;
    }
    const t0 = performance.now();
    try {
      const garment = await prepareGarment(job.item, job.slot, pose);
      await save(job.item.id, serializeGarment(garment));
      say(`✓ ${job.item.id} ${job.slot} (${garment.views.length} açı, ${Math.round(performance.now() - t0)} ms)`);
    } catch (e) {
      await save(job.item.id, { error: String(e.message ?? e) });
      say(`✕ ${job.item.id}: ${e.message}`);
    }
  }
}

run().catch((e) => say(`hata: ${e.message}`));
