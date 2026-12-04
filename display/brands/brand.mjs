// Marka ürün akışı → Passby "Canlı Ayna" kombinleri (ortak altyapı).
//
// Her marka bir yükleyici (`load`) sağlar: markanın herkese açık ürün akışını okuyup ürünleri ortak biçime
// çevirir. Görseller vitrin ekranında doğrudan markanın CDN'inden (CORS açık) yüklenir; bu bilgisayara
// görsel indirilmez. Akış bellekte tutulur ve saatte bir yenilenir.
//
// Not: Bu bir akademik prototiptir. Gerçek kullanımda marka ile anlaşma yapılıp ürün akışı (feed) resmi
// olarak bağlanır — Passby'ın iş modeli de budur.

const REFRESH_MS = 60 * 60 * 1000;
export const PER_SLOT = 12;
export const USER_AGENT = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15 Passby-Vitrin/1.0 (akademik prototip)';

/**
 * Ortak ürün biçimi:
 * { id, slot, title, price, compareAt, image, images[], thumb, url,
 *   sleeve: 'long' | 'short' | 'none', length: 'mini' | 'knee' | 'midi' | 'maxi' | null }
 *
 * @param def.slots   [{ slot, label: {tr,en}, render }] — render: aynada giydirilir mi (aksesuarlar hayır)
 * @param def.recipes [{ id, title, subtitle, slots: [...] }] — parça sırası = aynada alttan üste çizim sırası
 * @param def.load    async () => ortak biçimde ürünler
 */
export function createBrand(def) {
  let state = { items: new Map(), bySlot: new Map(), combos: [], updatedAt: 0, error: null };

  function index(products) {
    const bySlot = new Map(def.slots.map((s) => [s.slot, []]));
    const items = new Map();
    for (const item of products) {
      const list = bySlot.get(item.slot);
      if (!list || list.length >= PER_SLOT || items.has(item.id)) continue;
      list.push(item);
      items.set(item.id, item);
    }
    const combos = def.recipes
      .filter((r) => r.slots.every((slot) => bySlot.get(slot)?.length))
      .map((r, n) => ({
        id: r.id,
        title: r.title,
        subtitle: r.subtitle,
        // Her kombin farklı ürünlerle başlasın.
        pieces: r.slots.map((slot) => ({ slot, itemId: bySlot.get(slot)[n % bySlot.get(slot).length].id })),
      }));
    return { items, bySlot, combos };
  }

  async function refresh() {
    try {
      state = { ...index(await def.load()), updatedAt: Date.now(), error: null };
    } catch (error) {
      state.error = String(error.message ?? error);
    }
    return state;
  }

  return {
    id: def.id,
    name: def.name,
    gender: def.gender,
    refresh,
    start(log = () => {}) {
      const run = () => refresh().then((s) => log(s.error
        ? `✕ ${def.name} akışı alınamadı: ${s.error}`
        : `🧥 ${def.name} akışı: ${s.items.size} ürün, ${s.combos.length} kombin`));
      run();
      setInterval(run, REFRESH_MS).unref();
    },
    view() {
      return {
        brand: { id: def.id, name: def.name, gender: def.gender, url: def.url, accent: def.accent },
        slots: def.slots,
        combos: state.combos,
        items: Object.fromEntries(state.items),
        alternatives: Object.fromEntries([...state.bySlot].map(([slot, list]) => [slot, list.map((i) => i.id)])),
        updatedAt: state.updatedAt,
        error: state.error,
      };
    },
    summary() {
      return { id: def.id, name: def.name, gender: def.gender, accent: def.accent, combos: state.combos.map(({ id, title, subtitle }) => ({ id, title, subtitle })) };
    },
    item: (id) => state.items.get(id) ?? null,
    combo: (id) => state.combos.find((c) => c.id === id) ?? null,
    firstCombo: () => state.combos[0] ?? null,
    slotInfo: (slot) => def.slots.find((s) => s.slot === slot) ?? null,
    /** Kombindeki bir parçayı aynı kategorideki bir sonraki ürünle değiştirir. */
    nextItem(slot, currentId, step = 1) {
      const list = state.bySlot.get(slot) ?? [];
      if (!list.length) return null;
      const i = list.findIndex((x) => x.id === currentId);
      return list[(i + step + list.length) % list.length].id;
    },
    _index: index,
  };
}

/** Başlıktan kol boyu tahmini (akışta yoksa). */
export function sleeveFromTitle(title) {
  if (/kolsuz|askılı|straplez/i.test(title)) return 'none';
  if (/kısa kol/i.test(title)) return 'short';
  return 'long';
}
