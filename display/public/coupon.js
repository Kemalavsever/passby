// Kupon sayfası (/c/<kod>) — uygulaması olmayan müşteri kuponunu telefonunda saklar; kasada gösterir.

import { qrSVG } from './qr.js';
import { couponText, h, mark, remaining } from './ui.js';

const root = document.getElementById('root');
const code = decodeURIComponent(location.pathname.split('/').pop() ?? '');

async function boot() {
  const res = await fetch(`/api/coupon/${encodeURIComponent(code)}`);
  if (!res.ok) {
    root.replaceChildren(h('section', { class: 'center' },
      h('div', { class: 'icon' }, '?'),
      h('h1', { class: 'title' }, 'Kupon bulunamadı'),
      h('p', { class: 'muted' }, 'Bağlantıyı kontrol et ya da kasada kodunu söyle.'),
    ));
    return;
  }
  const c = await res.json();
  const expired = c.expiresAtMs <= Date.now();
  const timer = h('span', { class: 'timer' }, remaining(c.expiresAtMs));
  if (!c.redeemed && !expired) setInterval(() => { timer.textContent = remaining(c.expiresAtMs); }, 1000);
  const text = couponText(c);
  document.title = `${c.storeName} · ${text} · Passby`;
  root.replaceChildren(
    h('header', { class: 'bar' },
      h('div', { class: 'bar-title' }, h('b', {}, c.storeName), h('span', { class: 'pill' }, 'Passby kuponu')),
      h('div', { class: 'logo' }, 'pass', h('b', {}, 'by')),
    ),
    h('section', { class: 'card night coupon' },
      h('div', { class: 'overline' }, 'İndirim kuponu'),
      h('div', { class: `value${text.length > 4 ? ' text' : ''}` }, text),
      h('div', { class: 'muted' }, c.redeemed || expired ? `${c.storeName} mağazasında` : [`${c.storeName} mağazasında geçerli · kalan `, timer]),
      h('div', { class: 'cashier-box' }, h('small', {}, 'Kasada bu kodu söyle'), h('b', {}, c.cashier)),
      h('div', { class: 'ticket-qr', svg: qrSVG(c.code, { color: '#0E0E12' }) }),
      h('div', { class: 'code' }, c.code),
      h('span', { class: `status-tag${c.redeemed || expired ? ' bad' : ''}` },
        c.redeemed ? 'Kullanıldı' : expired ? 'Süresi doldu' : 'Geçerli'),
    ),
    h('p', { class: 'small muted', style: 'text-align:center;margin:0' }, 'Bu sayfayı yer imlerine ekle ya da ekran görüntüsü al.'),
    h('section', { class: 'card' },
      h('div', { class: 'app-invite' },
        mark(),
        h('div', {},
          h('b', {}, 'Kuponların tek yerde dursun'),
          h('p', { class: 'small muted', style: 'margin:4px 0 0' }, 'Passby uygulamasında kupon cüzdanı, puan ve sana özel vitrin önerileri var.'),
        ),
      ),
    ),
  );
}

boot();
