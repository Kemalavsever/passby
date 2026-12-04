// Koton ve Kiğılı mağazalarını, canlı ürün akışlarından seçilen ürünlerle shared/catalog.json'a yazar.
// Telefon uygulaması ve vitrin ekranı aynı katalogu kullanır; görseller markaların CDN'inden canlı yüklenir.
//
//   node display/brands/export-catalog.mjs      → ürünleri güncelle (önceki Koton/Kiğılı ürünlerinin yerine)

import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { kigili } from './kigili.mjs';
import { koton } from './koton.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const CATALOG = path.join(HERE, '..', '..', 'shared', 'catalog.json');

const STORES = {
  koton: {
    id: 'koton', name: 'Koton', monogram: 'KT', accent: '#1F1F1F',
    category: { tr: 'Kadın · canlı ürün akışı', en: 'Women · live product feed' },
    tagline: { tr: 'Kadın koleksiyonu, vitrinde üzerinde.', en: 'The women’s collection, on you in the window.' },
    offer: { percent: 10, text: { tr: 'Passby demo kuponu %10', en: 'Passby demo coupon 10%' } },
    streetX: 395, side: 'left', fit: 'women',
    slots: ['dress', 'blouse', 'jacket', 'skirt', 'trousers', 'denim', 'layer', 'shirt'],
  },
  kigili: {
    id: 'kigili', name: 'Kiğılı', monogram: 'KG', accent: '#6B4A33',
    category: { tr: 'Erkek · canlı ürün akışı', en: 'Men · live product feed' },
    tagline: { tr: 'Erkek koleksiyonu, vitrinde üzerinde.', en: 'The men’s collection, on you in the window.' },
    offer: { percent: 10, text: { tr: 'Passby demo kuponu %10', en: 'Passby demo coupon 10%' } },
    streetX: 450, side: 'right', fit: 'men',
    slots: ['suit', 'jacket', 'layer', 'shirt', 'trousers', 'denim', 'sweat', 'tee'],
  },
};
const LOOKS_PER_STORE = 12;

/** Ayna katmanı → Passby kategorisi ve beden türü */
const CATEGORY = {
  dress: 'dresses', suit: 'outerwear', jacket: 'outerwear', layer: 'tops', sweat: 'tops', shirt: 'tops',
  tee: 'tops', blouse: 'tops', trousers: 'bottoms', denim: 'bottoms', skirt: 'bottoms',
};
const STYLES = {
  dress: ['romantic', 'minimal'], suit: ['classic', 'smart'], jacket: ['smart', 'classic'], layer: ['minimal', 'classic'],
  sweat: ['street', 'sport'], shirt: ['classic', 'smart'], tee: ['minimal', 'street'], blouse: ['romantic', 'smart'],
  trousers: ['smart', 'workwear'], denim: ['street', 'minimal'], skirt: ['romantic', 'boho'],
};
/** Ürün adındaki renk kelimesi → katalog rengi */
const COLOR_WORDS = [
  [/lacivert/i, 'navy'], [/siyah/i, 'black'], [/antrasit|füme|gri/i, 'grey'], [/ekru|beyaz|krem/i, 'ecru'],
  [/bej|taş/i, 'sand'], [/kahve|camel|kahverengi|taba/i, 'camel'], [/kiremit|terracotta/i, 'terracotta'],
  [/hardal|sarı/i, 'mustard'], [/haki|zeytin/i, 'olive'], [/yeşil/i, 'forest'], [/açık mavi|bebe mavi/i, 'sky'],
  [/indigo|denim|kot/i, 'denim'], [/mavi/i, 'sky'], [/bordo/i, 'burgundy'], [/pudra|pembe/i, 'blush'],
  [/lila|mor/i, 'lilac'], [/gül|fuşya/i, 'rose'], [/ekose/i, 'grey'],
];

function colorsOf(title, slot) {
  const found = COLOR_WORDS.filter(([re]) => re.test(title)).map(([, id]) => id);
  const colors = [...new Set(found)];
  if (!colors.length) colors.push(slot === 'denim' ? 'denim' : 'black');
  if (colors.length === 1) colors.push(colors[0] === 'black' ? 'grey' : 'black');
  return colors.slice(0, 2);
}

function toLook(item, store) {
  const category = CATEGORY[item.slot];
  const sizes = category === 'bottoms' ? ['26', '28', '30', '32', '34', '36', '38'] : ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
  return {
    id: item.id,
    store: store.id,
    garment: null,
    image: item.image,
    images: item.images,
    url: item.url,
    slot: item.slot,
    sleeve: item.sleeve,
    length: item.length,
    colors: colorsOf(`${item.color ?? ''} ${item.title}`, item.slot),
    styles: STYLES[item.slot] ?? ['minimal'],
    category,
    fit: store.fit,
    price: Math.round(item.price * 100) / 100,
    sizes,
    name: { tr: item.title, en: item.title },
  };
}

/** Kategoriler arasında sırayla ürün seç (her mağazada çeşitlilik olsun). */
function pick(brand, slots) {
  const view = brand.view();
  const looks = [];
  for (let round = 0; looks.length < LOOKS_PER_STORE && round < 12; round++) {
    for (const slot of slots) {
      const id = view.alternatives[slot]?.[round];
      if (id && looks.length < LOOKS_PER_STORE) looks.push(view.items[id]);
    }
  }
  return looks;
}

const catalog = JSON.parse(await readFile(CATALOG, 'utf8'));
await Promise.all([koton.refresh(), kigili.refresh()]);

for (const [brand, def] of [[koton, STORES.koton], [kigili, STORES.kigili]]) {
  if (brand.view().error) throw new Error(`${brand.name}: ${brand.view().error}`);
  const { slots, fit, ...store } = def;
  catalog.stores = catalog.stores.filter((s) => s.id !== store.id).concat(store);
  catalog.looks = catalog.looks.filter((l) => l.store !== store.id).concat(pick(brand, slots).map((item) => toLook(item, def)));
}
catalog.street.length = Math.max(catalog.street.length, 480);

await writeFile(CATALOG, `${JSON.stringify(catalog, null, 2)}\n`);
console.log(`✓ ${CATALOG}`);
for (const id of ['koton', 'kigili']) {
  console.log(`  ${id}: ${catalog.looks.filter((l) => l.store === id).length} ürün`);
}
