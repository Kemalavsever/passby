// Kiğılı (erkek) — Shopify üzerindeki herkese açık /products.json akışı.

import { createBrand, sleeveFromTitle, USER_AGENT } from './brand.mjs';

const FEED = 'https://www.kigili.com/products.json';
const PAGES = 4;

/** Kategori (product_type) → ayna katmanı. */
const SLOTS = [
  { slot: 'suit', label: { tr: 'Takım elbise', en: 'Suit' }, render: true, match: /Takım Elbise/i },
  { slot: 'layer', label: { tr: 'Triko', en: 'Knitwear' }, render: true, match: /> Triko >/i },
  { slot: 'jacket', label: { tr: 'Ceket', en: 'Blazer' }, render: true, match: /> Ceket >.*(Klasik_Ceket|Blazer)/i },
  { slot: 'sweat', label: { tr: 'Sweatshirt', en: 'Sweatshirt' }, render: true, match: /SweaTshirt/i },
  { slot: 'shirt', label: { tr: 'Gömlek', en: 'Shirt' }, render: true, match: /Gömlek Uzun Kol/i },
  { slot: 'tee', label: { tr: 'T-shirt', en: 'T-shirt' }, render: true, match: /> T-Shirt >/i },
  { slot: 'trousers', label: { tr: 'Pantolon', en: 'Trousers' }, render: true, match: /Klasik_Pantolon|Casual_Pantolon > Casual_Pantolon/i },
  { slot: 'denim', label: { tr: 'Denim', en: 'Denim' }, render: true, match: /Denim Pantolon/i },
  { slot: 'tie', label: { tr: 'Kravat', en: 'Tie' }, render: false, match: /Kravat/i },
  { slot: 'belt', label: { tr: 'Kemer', en: 'Belt' }, render: false, match: /> Kemer >/i },
  { slot: 'shoes', label: { tr: 'Ayakkabı', en: 'Shoes' }, render: false, match: /> Ayakkabı >/i },
];

const RECIPES = [
  { id: 'hazir-giy-cik', title: { tr: 'Hazır, Giy, Çık', en: 'Ready, Wear, Go' }, subtitle: { tr: 'Triko + gömlek + pantolon', en: 'Knit + shirt + trousers' }, slots: ['trousers', 'shirt', 'layer', 'belt', 'shoes'] },
  { id: 'takim', title: { tr: 'Takım elbise', en: 'The suit' }, subtitle: { tr: 'Takım + kravat', en: 'Suit + tie' }, slots: ['suit', 'tie', 'shoes'] },
  { id: 'ofis', title: { tr: 'Ofis klasiği', en: 'Office classic' }, subtitle: { tr: 'Ceket + gömlek + pantolon', en: 'Blazer + shirt + trousers' }, slots: ['trousers', 'shirt', 'jacket', 'tie'] },
  { id: 'hafta-sonu', title: { tr: 'Hafta sonu', en: 'Weekend' }, subtitle: { tr: 'Sweatshirt + denim', en: 'Sweatshirt + denim' }, slots: ['denim', 'sweat', 'shoes'] },
];

const imageURL = (src, width) => `${src.split('?')[0]}?width=${width}`;

function toItem(product, slot) {
  const variant = product.variants?.[0] ?? {};
  const price = Number(variant.price) || 0;
  const compareAt = Number(variant.compare_at_price) || null;
  return {
    id: `kigili-${product.id}`,
    slot,
    title: product.title,
    price,
    compareAt: compareAt && compareAt > price ? compareAt : null,
    // İlk görsel: mankenin önden tam boy fotoğrafı. Diğerleri yan/arka açılar ve detaylar.
    image: imageURL(product.images[0].src, 900),
    images: product.images.slice(0, 7).map((i) => imageURL(i.src, 720)),
    thumb: imageURL(product.images[0].src, 300),
    url: `https://www.kigili.com/products/${product.handle}`,
    sleeve: slot === 'tee' ? 'short' : sleeveFromTitle(product.title),
    length: null,
  };
}

export const kigili = createBrand({
  id: 'kigili',
  name: 'Kiğılı',
  gender: { tr: 'Erkek', en: 'Men' },
  url: 'https://www.kigili.com',
  accent: '#6B4A33',
  slots: SLOTS.map(({ slot, label, render }) => ({ slot, label, render })),
  recipes: RECIPES,
  async load() {
    const items = [];
    for (let page = 1; page <= PAGES; page++) {
      const res = await fetch(`${FEED}?limit=250&page=${page}`, { headers: { 'User-Agent': USER_AGENT } });
      if (!res.ok) throw new Error(`Kiğılı akışı ${res.status}`);
      const batch = (await res.json()).products ?? [];
      for (const product of batch) {
        if (!product.images?.length || product.title?.startsWith('Stil ')) continue;
        if (!product.variants?.some((v) => v.available !== false)) continue;
        const def = SLOTS.find((s) => s.match.test(product.product_type ?? ''));
        if (def) items.push(toItem(product, def.slot));
      }
      if (batch.length < 250) break;
    }
    return items;
  },
});
