// Vitrin ekranı çizimleri. Kıyafet ve manken yolları shared/catalog.json'dan gelir —
// iOS uygulamasındaki GarmentView / MannequinView ile birebir aynı veri.
// Not: buradaki SVG metinleri yalnızca güvenilir katalog verisiyle üretilir;
// telefondan gelen hiçbir metin innerHTML'e girmez.

const INK = '#0E0E12';

export function garmentSVG(garment, fill, accent, { mirrored = false } = {}) {
  const detail = garment.detail
    ? `<path d="${garment.detail}" fill="none" stroke="${accent}" stroke-opacity=".75" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>`
    : '';
  const flip = mirrored ? ' transform="translate(100 0) scale(-1 1)"' : '';
  return `<g${flip}><path d="${garment.path}" fill="${fill}"/>${detail}<path d="${garment.path}" fill="none" stroke="${INK}" stroke-width="1.9" stroke-linejoin="round"/></g>`;
}

export function garmentSVGDoc(garment, fill, accent) {
  return `<svg class="garment" viewBox="0 0 100 100" overflow="visible">${garmentSVG(garment, fill, accent)}</svg>`;
}

/** Sanal deneme mankeni; kıyafet ilgili bölgeye "giydirilir". */
export function mannequinSVG(catalog, look, colorOf) {
  const m = catalog.mannequin;
  const [bw, bh] = m.box;
  const [hx, hy, hr] = m.head;
  let garmentLayer = '';
  if (look) {
    const garment = catalog.garments[look.garment];
    const slot = m.slots[garment.slot];
    const fill = colorOf(look.colors[0]);
    const accent = colorOf(look.colors[1] ?? 'black');
    if (garment.slot === 'feet') {
      const [x, y, w, h] = slot;
      const shoeW = (w * 1.25) / 2;
      const left = x + w / 2 - shoeW;
      garmentLayer = `
        <svg x="${left}" y="${y}" width="${shoeW}" height="${h}" viewBox="0 0 100 100" preserveAspectRatio="none" overflow="visible">${garmentSVG(garment, fill, accent, { mirrored: true })}</svg>
        <svg x="${left + shoeW}" y="${y}" width="${shoeW}" height="${h}" viewBox="0 0 100 100" preserveAspectRatio="none" overflow="visible">${garmentSVG(garment, fill, accent)}</svg>`;
    } else {
      const [x, y, w, h] = slot;
      garmentLayer = `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 100 100" preserveAspectRatio="none" overflow="visible" class="worn">${garmentSVG(garment, fill, accent)}</svg>`;
    }
  }
  return `<svg class="mannequin" viewBox="0 0 ${bw} ${bh}" preserveAspectRatio="none" overflow="visible">
    <path d="${m.body}" fill="#EDEDF1" stroke="${INK}" stroke-opacity=".35" stroke-width="1"/>
    <circle cx="${hx}" cy="${hy}" r="${hr}" fill="#E9C3A2" stroke="${INK}" stroke-opacity=".35" stroke-width="1"/>
    ${garmentLayer}
  </svg>`;
}

/** Ödül çarkı: dilim 0 tepeden başlar, saat yönünde ilerler (iOS WheelFace ile aynı). */
export function wheelSVG(prizes, labelOf) {
  const colors = ['#FF3D2E', '#D4FF3F', '#FFFFFF'];
  const r = 96;
  const seg = 360 / prizes.length;
  const rad = (deg) => (deg * Math.PI) / 180;
  let slices = '';
  prizes.forEach((prize, i) => {
    const a0 = i * seg - 90;
    const a1 = a0 + seg;
    const mid = a0 + seg / 2;
    const x0 = r * Math.cos(rad(a0)), y0 = r * Math.sin(rad(a0));
    const x1 = r * Math.cos(rad(a1)), y1 = r * Math.sin(rad(a1));
    const tx = 62 * Math.cos(rad(mid)), ty = 62 * Math.sin(rad(mid));
    const textColor = i % colors.length === 0 ? '#FFFFFF' : INK;
    slices += `<path d="M0 0 L${x0.toFixed(2)} ${y0.toFixed(2)} A${r} ${r} 0 0 1 ${x1.toFixed(2)} ${y1.toFixed(2)} Z" fill="${colors[i % colors.length]}"/>`;
    slices += `<text x="${tx.toFixed(2)}" y="${ty.toFixed(2)}" transform="rotate(${mid + 90} ${tx.toFixed(2)} ${ty.toFixed(2)})" text-anchor="middle" dominant-baseline="middle" class="wheel-label" fill="${textColor}">${labelOf(prize)}</text>`;
  });
  return `<svg class="wheel-face" viewBox="-100 -100 200 200">${slices}
    <circle r="${r}" fill="none" stroke="${INK}" stroke-width="3"/>
    <circle r="11" fill="${INK}"/><circle r="4" fill="#F5F5F7"/></svg>`;
}

/** Passby logosu (uygulama ikonu ile aynı geometri). */
export function markSVG({ tiled = true, color = tiled ? '#FFFFFF' : '#0E0E12', waves = '#FF3D2E' } = {}) {
  const tile = tiled ? `<rect width="100" height="100" rx="27" fill="#0E0E12"/>` : '';
  const inner = tiled ? 'translate(12 12) scale(.76)' : '';
  return `<svg class="mark" viewBox="0 0 100 100">${tile}<g transform="${inner}" fill="none" stroke-linecap="round" stroke-linejoin="round">
    <path d="M24 74 L24 26 L34 26 A19 19 0 0 1 34 64 L24 64" stroke="${color}" stroke-width="12"/>
    <path d="M60 24.68 A33 33 0 0 1 60 65.32" stroke="${waves}" stroke-width="8"/>
    <path d="M72.16 21.15 A45 45 0 0 1 72.16 68.85" stroke="${waves}" stroke-width="8" stroke-opacity=".55"/></g></svg>`;
}
