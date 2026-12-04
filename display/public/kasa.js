// Kasa — müşterinin söylediği 4 haneli kodu (ya da tam kupon kodunu) girer, kupon "kullanıldı" olur.
// Bu sayfa yalnızca vitrin bilgisayarında çalışır (sunucu dışarıdan isteği reddeder).

import { couponText, h, post } from './ui.js';

const root = document.getElementById('root');
const input = h('input', { class: 'input', inputmode: 'numeric', autocomplete: 'off', placeholder: '4821', maxlength: '16', 'aria-label': 'Kasa kodu' });
const result = h('div', { style: 'margin-top:16px' });

const ERRORS = {
  not_found: 'Bu koda ait kupon yok.',
  already_used: 'Bu kupon daha önce kullanılmış.',
  expired: 'Bu kuponun süresi dolmuş.',
};

async function redeem(event) {
  event.preventDefault();
  const code = input.value.trim();
  if (!code) return;
  let data;
  try {
    data = await (await post('/api/coupons/redeem', { code })).json();
  } catch {
    data = { ok: false, error: 'network' };
  }
  const c = data.coupon;
  result.replaceChildren(h('section', { class: `card${data.ok ? ' night' : ''}` },
    h('div', { class: 'overline' }, data.ok ? 'Onaylandı' : 'Uygulanamadı'),
    h('h2', { class: 'title' }, data.ok ? `${couponText(c)} indirim uygula` : (ERRORS[data.error] ?? 'Bağlantı hatası.')),
    c ? h('p', { class: 'muted' }, `${c.storeName} · ${c.code} · kasa kodu ${c.cashier}`) : null,
  ));
  input.value = '';
  input.focus();
}

root.replaceChildren(
  h('h1', {}, 'Kasa'),
  h('p', { class: 'muted' }, 'Müşterinin söylediği 4 haneli kodu ya da kupon kodunu gir.'),
  h('form', { onsubmit: redeem, style: 'max-width:420px;margin-top:20px' },
    input,
    h('button', { class: 'btn primary', type: 'submit', style: 'margin-top:12px' }, 'Kuponu kullan'),
  ),
  h('div', { style: 'max-width:420px' }, result),
);
input.focus();
