// Passby Web — uygulamasız müşteri. Vitrindeki QR okutulunca (ya da NFC etiketine dokununca) telefonun
// tarayıcısında açılır; kurulum yok. Vitrine bağlanır, ürünleri gezer, çarkı çevirir, kuponunu alır.
//
// Adres: /w?s=<mağaza>&t=<30 sn'de bir değişen QR imzası>   ya da   /w?s=<mağaza>&n=<NFC etiketi imzası>

import { couponText, h, lookArt, mark, post, remaining, storeBar, tl } from './ui.js';

const params = new URLSearchParams(location.search);
const storeId = params.get('s') ?? '';
const KEY = `passby-web:${storeId}`;
const root = document.getElementById('root');

let catalog;
let store;
let sessionId = null;
let state = null;
let lastRendered = '';
let lastCoupon = null;
let pollTimer = 0;
let tickTimer = 0;
let busy = false;

const storage = {
  get: () => { try { return sessionStorage.getItem(KEY); } catch { return null; } },
  set: (v) => { try { v ? sessionStorage.setItem(KEY, v) : sessionStorage.removeItem(KEY); } catch {} },
};

function screen(...children) {
  clearInterval(tickTimer);
  root.replaceChildren(...children);
}

function message({ icon, title, text, action }) {
  lastRendered = '';
  screen(h('section', { class: 'center' },
    icon === 'spinner' ? h('div', { class: 'spinner' }) : h('div', { class: 'icon' }, icon),
    h('h1', { class: 'title' }, title),
    text ? h('p', { class: 'muted' }, text) : null,
    action ?? null,
  ));
}

async function claim() {
  message({ icon: 'spinner', title: 'Vitrine bağlanıyorsun…' });
  let res;
  try {
    res = await post('/api/web/claim', { s: storeId, t: params.get('t'), n: params.get('n'), sessionId: storage.get(), locale: 'tr' });
  } catch {
    return message({ icon: '!', title: 'Bağlantı kurulamadı', text: 'İnternet bağlantını kontrol edip tekrar dene.', action: retryButton() });
  }
  if (res.status === 403) {
    return message({ icon: 'QR', title: 'Bu kodun süresi doldu', text: 'Vitrindeki QR her 30 saniyede yenilenir. Ekrandaki yeni kodu okut.' });
  }
  if (res.status === 409) {
    return message({ icon: '…', title: 'Vitrin şu an başka bir müşteride', text: 'Bir iki dakika içinde boşalır. Sonra tekrar dene.', action: retryButton() });
  }
  if (!res.ok) return message({ icon: '!', title: 'Vitrin bulunamadı', text: 'Kodu yeniden okutmayı dene.' });
  const data = await res.json();
  sessionId = data.sessionId;
  storage.set(sessionId);
  // İmzalı adres paylaşılmasın / yer imine eklenmesin.
  history.replaceState(null, '', `/w?s=${encodeURIComponent(storeId)}`);
  update(data.state);
  poll();
}

const retryButton = () => h('button', { class: 'btn soft', onclick: () => location.reload() }, 'Tekrar dene');

function poll() {
  clearTimeout(pollTimer);
  pollTimer = setTimeout(async () => {
    try {
      const next = await (await fetch(`/api/web/state?sessionId=${encodeURIComponent(sessionId)}`)).json();
      update(next);
      if (!next.active) return;
    } catch {}
    poll();
  }, 1500);
}

function update(next) {
  state = next;
  if (next.coupon) lastCoupon = next.coupon;
  if (!next.active) {
    storage.set(null);
    return ended();
  }
  const key = JSON.stringify(next);
  if (key === lastRendered) return;
  lastRendered = key;
  render();
}

async function act(action) {
  if (busy) return;
  busy = true;
  try {
    const res = await post('/api/action', { sessionId, action });
    if (res.ok) {
      const next = await (await fetch(`/api/web/state?sessionId=${encodeURIComponent(sessionId)}`)).json();
      update(next);
    }
  } finally {
    busy = false;
  }
}

// ---------------------------------------------------------------------------

function render() {
  const look = catalog.looks.find((l) => l.id === state.looks[state.index]);
  const status = h('span', { class: 'pill' }, h('i'), 'Vitrine bağlısın');
  screen(
    storeBar(store, status),
    look ? lookCard(look) : null,
    state.coupon ? couponCard(state.coupon) : gameCard(),
    appInvite(),
    h('button', { class: 'btn ghost', onclick: () => act('end') }, 'Bağlantıyı bitir'),
  );
}

function lookCard(look) {
  return h('section', { class: 'card' },
    h('div', { class: 'look' },
      lookArt(catalog, look),
      h('div', {},
        h('div', { class: 'look-count' }, `${String(state.index + 1).padStart(2, '0')} / ${String(state.looks.length).padStart(2, '0')} · VİTRİNDE`),
        h('div', { class: 'look-name', style: 'margin-top:8px' }, look.name.tr),
        h('div', { class: 'look-price' }, tl(look.price)),
        look.url ? h('a', { class: 'small muted', href: look.url, target: '_blank', rel: 'noopener', style: 'display:inline-block;margin-top:8px' }, `${store.name} sitesinde gör ↗`) : null,
      ),
    ),
    h('div', { class: 'nav' },
      h('button', { class: 'btn soft', onclick: () => act('prev') }, '‹ Önceki'),
      h('button', { class: 'btn soft', onclick: () => act('next') }, 'Sonraki ›'),
    ),
  );
}

function gameCard() {
  const spinning = state.game === 'spinning';
  return h('section', { class: 'card night' },
    h('div', { class: 'overline' }, pick(store.offer.text)),
    h('h2', { class: 'title' }, spinning ? 'Vitrine bak, çark dönüyor!' : 'Çarkı çevir, indirimini kap.'),
    h('p', { class: 'muted', style: 'margin:8px 0 16px' },
      spinning ? 'Hazır olunca DUR’a bas. Kazandığın kupon burada ve vitrinde görünür.' : 'Çark vitrinde döner; kazandığın kupon bu telefonda kalır. Üye olman gerekmez.'),
    spinning
      ? h('button', { class: 'btn big stop', onclick: () => act('stop') }, 'DUR!')
      : h('button', { class: 'btn big primary', onclick: () => act('spin') }, 'ÇARKI ÇEVİR'),
  );
}

const pick = (value) => (typeof value === 'string' ? value : value?.tr ?? '');

function couponCard(c) {
  const timer = h('span', { class: 'timer' }, remaining(c.expiresAtMs));
  tickTimer = setInterval(() => { timer.textContent = remaining(c.expiresAtMs); }, 1000);
  const text = couponText(c);
  return h('section', { class: 'card night coupon' },
    h('div', { class: 'overline' }, 'Kazandın'),
    h('div', { class: `value${text.length > 4 ? ' text' : ''}` }, text),
    h('div', { class: 'muted' }, `${c.storeName} mağazasında geçerli · kalan `, timer),
    h('div', { class: 'cashier-box' }, h('small', {}, 'Kasada bu kodu söyle'), h('b', {}, c.cashier)),
    h('div', { class: 'code' }, c.code),
    h('div', { class: 'nav' },
      h('a', { class: 'btn volt', href: `/c/${c.code}` }, 'Kuponu aç'),
      h('button', { class: 'btn soft', onclick: () => share(c) }, 'Kaydet / paylaş'),
    ),
    h('p', { class: 'small muted', style: 'margin:12px 0 0' }, 'İpucu: ekran görüntüsü alman da yeterli.'),
  );
}

async function share(c) {
  const url = `${location.origin}/c/${c.code}`;
  try {
    if (navigator.share) await navigator.share({ title: `${c.storeName} · ${couponText(c)} kupon`, text: `Kasada kodum: ${c.cashier}`, url });
    else await navigator.clipboard.writeText(url);
  } catch {}
}

function appInvite() {
  return h('section', { class: 'card' },
    h('div', { class: 'app-invite' },
      mark(),
      h('div', {},
        h('b', {}, 'Passby uygulamasıyla vitrin seni tanısın'),
        h('p', { class: 'small muted', style: 'margin:4px 0 0' }, 'Tarzına göre öneriler, kupon cüzdanı ve tüm mağazalarda puan. Uygulama varken vitrine yaklaşman yeter; Bluetooth ile bağlanır.'),
      ),
    ),
  );
}

function ended() {
  clearTimeout(pollTimer);
  const c = lastCoupon;
  screen(
    storeBar(store, h('span', { class: 'pill off' }, h('i'), 'Bağlantı bitti')),
    c ? couponCard(c) : null,
    h('section', { class: 'center', style: 'min-height:auto;padding:20px 8px' },
      h('h1', { class: 'title' }, c ? 'Kuponun seni bekliyor.' : 'Görüşmek üzere!'),
      h('p', { class: 'muted' }, 'Vitrine tekrar bağlanmak için ekrandaki QR’ı okutman yeterli.'),
    ),
    appInvite(),
  );
}

async function boot() {
  catalog = await (await fetch('/catalog.json')).json();
  store = catalog.stores.find((s) => s.id === storeId);
  if (!store) return message({ icon: '?', title: 'Vitrin bulunamadı', text: 'Vitrindeki QR kodu yeniden okut.' });
  document.title = `${store.name} · Passby`;
  claim();
}

boot();
