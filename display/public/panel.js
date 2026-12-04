// Passby paneli — reklam platformunun hunisi (kişisel veri yok, yalnızca sayılar), vitrinlerin canlı durumu,
// NFC etiketlerine yazılacak adresler ve son kuponlar. Yalnızca vitrin bilgisayarında açılır.

import { qrSVG } from './qr.js';
import { couponText, h } from './ui.js';

const root = document.getElementById('root');
const CHANNEL = { app: 'uygulama', web: 'telefon · web', walkup: 'ekrandan', demo: 'demo' };
let scope = 'today';

function funnel(rows, values) {
  const max = Math.max(1, ...rows.map(([key]) => values[key] ?? 0));
  return h('div', { class: 'funnel' }, rows.map(([key, label]) => h('div', { class: 'funnel-row' },
    h('span', {}, label),
    h('div', { class: 'funnel-bar' }, h('i', { style: `width:${((values[key] ?? 0) / max) * 100}%` })),
    h('b', {}, values[key] ?? 0),
  )));
}

async function render() {
  let data;
  try {
    data = await (await fetch('/api/panel')).json();
  } catch {
    return;
  }
  const totals = Object.fromEntries(data.funnel.map(([key]) => [key, 0]));
  for (const m of Object.values(data.metrics)) for (const key in totals) totals[key] += m[scope][key] ?? 0;

  root.replaceChildren(
    h('div', { class: 'row between' },
      h('h1', {}, 'Passby paneli'),
      h('div', { class: 'row' },
        ['today', 'total'].map((s) => h('button', { class: `btn ${s === scope ? 'primary' : 'soft'}`, style: 'width:auto;min-height:40px', onclick: () => { scope = s; render(); } }, s === 'today' ? 'Bugün' : 'Tüm zamanlar')),
      ),
    ),
    h('p', { class: 'muted' }, 'Yoldan geçenden kasaya: vitrinlerin reklam hunisi. Kişisel veri tutulmaz; yalnızca sayılar.'),
    h('div', { class: 'grid' },
      h('section', { class: 'card' },
        h('div', { class: 'overline' }, 'Tüm vitrinler'),
        funnel(data.funnel, totals),
      ),
      h('section', { class: 'card' },
        h('div', { class: 'overline' }, 'Genel adres'),
        h('p', { class: 'mono', style: 'margin:10px 0' }, data.publicBase),
        h('p', { class: 'small muted' }, data.tunnel
          ? 'Tünel açık: mobil verideki telefonlar da QR ile bağlanabilir.'
          : 'Yalnızca aynı Wi‑Fi. Mobil veriden erişim için cloudflared kurulunca sunucu tüneli kendisi açar.'),
        h('p', { class: 'small' }, h('a', { href: '/kasa' }, 'Kasa ekranını aç ↗')),
      ),
    ),
    h('div', { class: 'grid' }, data.stores.map((s) => h('section', { class: 'card' },
      h('div', { class: 'row between' },
        h('b', {}, s.name),
        h('span', { class: `tag${s.live ? ' live' : ''}` }, s.live ? `canlı · ${CHANNEL[s.live] ?? s.live}` : 'boşta'),
      ),
      funnel(data.funnel, data.metrics[s.id][scope]),
      h('div', { class: 'row', style: 'margin-top:14px;align-items:flex-start' },
        h('div', { class: 'nfc-qr', svg: qrSVG(s.nfcURL, { color: '#0E0E12', margin: 1 }) }),
        h('div', {},
          h('div', { class: 'overline' }, 'NFC etiketi adresi'),
          h('p', { class: 'mono', style: 'margin:6px 0 0' }, s.nfcURL),
        ),
      ),
    ))),
    h('section', { class: 'card', style: 'margin-top:16px' },
      h('div', { class: 'overline' }, 'Son kuponlar'),
      h('table', {},
        h('tr', {}, ['Mağaza', 'Kupon', 'Kasa kodu', 'Durum'].map((t) => h('th', {}, t))),
        data.recentCoupons.map((c) => h('tr', {},
          h('td', {}, c.storeName),
          h('td', {}, `${couponText(c)} · `, h('span', { class: 'mono' }, c.code)),
          h('td', {}, c.cashier),
          h('td', {}, c.redeemed ? 'kullanıldı' : c.expiresAtMs < Date.now() ? 'süresi doldu' : 'geçerli'),
        )),
      ),
    ),
  );
}

render();
setInterval(render, 4000);
