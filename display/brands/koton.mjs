// Koton (kadın) — Akinon altyapısı; kategori sayfaları `Accept: application/json` ile ürün listesini verir.

import { createBrand, sleeveFromTitle, USER_AGENT } from './brand.mjs';

/** Kategori sayfası → ayna katmanı. */
const CATEGORIES = [
  { path: 'kadin-elbise', slot: 'dress', label: { tr: 'Elbise', en: 'Dress' }, render: true },
  { path: 'kadin-bluz', slot: 'blouse', label: { tr: 'Bluz', en: 'Blouse' }, render: true },
  { path: 'kadin-gomlek', slot: 'shirt', label: { tr: 'Gömlek', en: 'Shirt' }, render: true },
  { path: 'kadin-blazer-ceket', slot: 'jacket', label: { tr: 'Blazer ceket', en: 'Blazer' }, render: true },
  { path: 'kadin-hirka', slot: 'layer', label: { tr: 'Hırka', en: 'Cardigan' }, render: true },
  { path: 'kadin-sweatshirt', slot: 'sweat', label: { tr: 'Sweatshirt', en: 'Sweatshirt' }, render: true },
  { path: 'kadin-tisort', slot: 'tee', label: { tr: 'Tişört', en: 'T-shirt' }, render: true },
  { path: 'kadin-pantolon', slot: 'trousers', label: { tr: 'Pantolon', en: 'Trousers' }, render: true },
  { path: 'kadin-kot-pantolon', slot: 'denim', label: { tr: 'Jean', en: 'Jeans' }, render: true },
  { path: 'kadin-etek', slot: 'skirt', label: { tr: 'Etek', en: 'Skirt' }, render: true },
  { path: 'kadin-canta', slot: 'bag', label: { tr: 'Çanta', en: 'Bag' }, render: false },
  { path: 'kadin-kemer', slot: 'belt', label: { tr: 'Kemer', en: 'Belt' }, render: false },
];

const RECIPES = [
  { id: 'elbise', title: { tr: 'Elbise şıklığı', en: 'Dress up' }, subtitle: { tr: 'Elbise + çanta', en: 'Dress + bag' }, slots: ['dress', 'bag'] },
  { id: 'ofis-kadin', title: { tr: 'Ofis şıklığı', en: 'Office chic' }, subtitle: { tr: 'Blazer + gömlek + pantolon', en: 'Blazer + shirt + trousers' }, slots: ['trousers', 'shirt', 'jacket', 'belt'] },
  { id: 'denim-gunu', title: { tr: 'Denim günü', en: 'Denim day' }, subtitle: { tr: 'Tişört + hırka + jean', en: 'Tee + cardigan + jeans' }, slots: ['denim', 'tee', 'layer', 'bag'] },
  { id: 'etek-bluz', title: { tr: 'Etek & bluz', en: 'Skirt & blouse' }, subtitle: { tr: 'Bluz + etek + çanta', en: 'Blouse + skirt + bag' }, slots: ['skirt', 'blouse', 'bag'] },
];

const PAGES_PER_CATEGORY = 2;

function attr(product, key) {
  return product.attributes_kwargs?.[key]?.value ?? product.attributes?.[key] ?? null;
}

/** Akinon "boy" özelliği → etek/elbise boyu (aynada etek ucunun nerede kesileceği). */
function lengthOf(product) {
  const value = `${attr(product, 'filterable_boy') ?? ''} ${product.name}`.toLowerCase();
  if (/maxi|uzun/.test(value)) return 'maxi';
  if (/midi/.test(value)) return 'midi';
  if (/diz/.test(value)) return 'knee';
  if (/mini|kısa/.test(value)) return 'mini';
  return 'midi';
}

function sleeveOf(product) {
  const fromTitle = sleeveFromTitle(product.name);
  if (fromTitle !== 'long') return fromTitle;
  const value = String(attr(product, 'filterable_kol_boyu') ?? '').toLowerCase();
  if (/kolsuz|askı/.test(value)) return 'none';
  if (/kısa/.test(value)) return 'short';
  return 'long';
}

function toItem(product, slot) {
  const images = [...(product.productimage_set ?? [])].sort((a, b) => (a.order ?? 0) - (b.order ?? 0)).map((i) => i.image);
  const price = Number(product.price) || 0;
  const retail = Number(product.retail_price) || null;
  return {
    id: `koton-${product.pk}`,
    slot,
    title: product.name,
    price,
    compareAt: retail && retail > price ? retail : null,
    // Sıra: önden tam boy, yan, arka, detaylar.
    image: images[0],
    images: images.slice(0, 6),
    thumb: images[0],
    url: `https://www.koton.com${product.absolute_url}`,
    sleeve: sleeveOf(product),
    color: attr(product, 'filterable_color') ?? attr(product, 'variantable_color') ?? '',
    length: ['dress', 'skirt'].includes(slot) ? lengthOf(product) : null,
  };
}

export const koton = createBrand({
  id: 'koton',
  name: 'Koton',
  gender: { tr: 'Kadın', en: 'Women' },
  url: 'https://www.koton.com',
  accent: '#1F1F1F',
  slots: CATEGORIES.map(({ slot, label, render }) => ({ slot, label, render })),
  recipes: RECIPES,
  async load() {
    const items = [];
    for (const category of CATEGORIES) {
      for (let page = 1; page <= PAGES_PER_CATEGORY; page++) {
        const res = await fetch(`https://www.koton.com/${category.path}/?page=${page}`, {
          headers: { 'User-Agent': USER_AGENT, Accept: 'application/json' },
        });
        if (!res.ok) throw new Error(`Koton ${category.path} ${res.status}`);
        const products = (await res.json()).products ?? [];
        for (const product of products) {
          if (!product.in_stock || !product.is_listable || !product.productimage_set?.length) continue;
          items.push(toItem(product, category.slot));
        }
        if (items.filter((i) => i.slot === category.slot).length >= 12 || products.length < 24) break;
      }
    }
    return items;
  },
});
