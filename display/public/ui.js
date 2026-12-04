// Passby Web sayfaları (telefon, kupon, kasa, panel) için küçük ortak yardımcılar.

import { garmentSVGDoc, markSVG } from './art.js';

/** DOM oluşturucu. Metin çocuklar textContent olarak eklenir (XSS'e kapalı). */
export function h(tag, props = {}, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value == null || value === false) continue;
    if (key === 'class') el.className = value;
    else if (key === 'svg') el.innerHTML = value; // yalnızca güvenilir, yerelde üretilmiş SVG
    else if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
    else el.setAttribute(key, value);
  }
  for (const child of children.flat()) {
    if (child == null || child === false) continue;
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return el;
}

export const tl = (value) => `₺${Number(value).toLocaleString('tr-TR', { maximumFractionDigits: 0 })}`;
export const couponText = (c) => (c.kind === 'shipping' ? 'Ücretsiz kargo' : `%${c.value}`);
export const post = (path, body) =>
  fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

export function remaining(ms) {
  const left = Math.max(0, Math.floor((ms - Date.now()) / 1000));
  const hh = String(Math.floor(left / 3600)).padStart(2, '0');
  const mm = String(Math.floor((left % 3600) / 60)).padStart(2, '0');
  const ss = String(left % 60).padStart(2, '0');
  return `${hh}:${mm}:${ss}`;
}

/** Ürün görseli: gerçek marka ürününde fotoğraf, diğerlerinde katalog çizimi. */
export function lookArt(catalog, look) {
  if (look.image) return h('div', { class: 'look-art' }, h('img', { src: look.image, alt: '' }));
  const color = (id) => catalog.colors.find((c) => c.id === id)?.hex ?? '#9C9791';
  return h('div', { class: 'look-art', svg: garmentSVGDoc(catalog.garments[look.garment], color(look.colors[0]), color(look.colors[1] ?? 'black')) });
}

export function storeBar(store, status) {
  return h('header', { class: 'bar' },
    h('div', { class: 'badge', style: `background:${store.accent}` }, store.monogram),
    h('div', { class: 'bar-title' }, h('b', {}, store.name), status),
    h('div', { class: 'logo' }, 'pass', h('b', {}, 'by')),
  );
}

export const mark = () => h('span', { class: 'mark', svg: markSVG() });
