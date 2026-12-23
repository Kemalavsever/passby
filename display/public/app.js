import { tvHeaders } from './phone-camera.js';
// Passby vitrin ekranı — durum makinesi.
// Durumlar: bekleme → karşılama → görünümler ↔ sanal deneme → çark → kupon → veda → bekleme

import { garmentSVGDoc, mannequinSVG, markSVG, wheelSVG } from './art.js';
import { lang, percent, pick, price, setLang, t } from './i18n.js';
import { createMirror, diag } from './mirror.js';

window.addEventListener('error', (e) => diag('hata', e.message, `${e.filename ?? ''}:${e.lineno ?? ''}`));
window.addEventListener('unhandledrejection', (e) => diag('reddedilen söz', e.reason?.message ?? String(e.reason)));
import { qrSVG } from './qr.js';

const params = new URLSearchParams(location.search);
const baseLang = params.get('lang') === 'en' ? 'en' : 'tr';

let catalog;
let store;
let session = null;
let timers = [];
let countdownTimer = null;
const wheel = { angle: 0, spinning: false, raf: 0, last: 0 };
/** Açık Canlı Ayna sahnesi: { mirror, panel, lastSnapshotSeq } */
let mirrorUI = null;

// ---------------------------------------------------------------------------
// Yardımcılar

/** DOM oluşturucu. Metin çocuklar textContent olarak eklenir (XSS'e kapalı). */
function h(tag, props = {}, ...children) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value == null) continue;
    if (key === 'class') el.className = value;
    else if (key === 'svg') el.innerHTML = value; // yalnızca güvenilir, katalogdan üretilmiş SVG
    else if (key === 'style') el.style.cssText = value;
    else el.setAttribute(key, value);
  }
  for (const child of children.flat()) {
    if (child == null || child === false) continue;
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return el;
}

const colorOf = (id) => catalog.colors.find((c) => c.id === id)?.hex ?? '#9C9791';
const lookById = (id) => catalog.looks.find((l) => l.id === id);
const later = (fn, ms) => timers.push(setTimeout(fn, ms));
const clearTimers = () => { timers.forEach(clearTimeout); timers = []; };

/** Ürün görseli: gerçek marka ürünlerinde fotoğraf (markanın CDN'i), diğerlerinde çizim. */
function lookNode(look, className) {
  if (look.image) return h('div', { class: `${className} photo` }, h('img', { src: look.image, alt: '' }));
  return h('div', { class: className, svg: lookSVG(look) });
}

function lookSVG(look) {
  return garmentSVGDoc(catalog.garments[look.garment], colorOf(look.colors[0]), colorOf(look.colors[1] ?? 'black'));
}

function couponValue(coupon) {
  return coupon.kind === 'shipping' ? t('shipping') : percent(coupon.value);
}

function reasonText(code) {
  const [kind, value] = code.split(':');
  switch (kind) {
    case 'style': return t('reasonStyle', { x: pick(catalog.styles.find((s) => s.id === value)) });
    case 'color': return t('reasonColor', { x: pick(catalog.colors.find((c) => c.id === value)) });
    case 'category': return t('reasonCategory', { x: pick(catalog.categories.find((c) => c.id === value)) });
    case 'size': return t('reasonSize', { x: value });
    case 'history': return t('reasonHistory');
    default: return code;
  }
}

function show(className, build) {
  if (className !== 'mirror' && mirrorUI) {
    // Aynadan çıkınca kamera hemen kapanır.
    mirrorUI.mirror.stop();
    mirrorUI = null;
  }
  const host = document.getElementById('scene');
  for (const old of host.children) {
    old.classList.add('leaving');
    setTimeout(() => old.remove(), 340);
  }
  const el = h('section', { class: `scene ${className}` });
  build(el);
  host.append(el);
  return el;
}

// ---------------------------------------------------------------------------
// Çerçeve (tente, mağaza, durum, kayan yazı)

function renderChrome() {
  // Üstte mağazanın marka renginde ince şerit (perakende ekranlarındaki marka bandı).
  document.getElementById('awning').style.background = store.accent;
  const badge = document.getElementById('storeBadge');
  badge.textContent = store.monogram;
  badge.style.background = store.accent;
  document.getElementById('storeName').textContent = store.name;
  document.getElementById('storeTagline').textContent = pick(store.tagline);
  const brand = document.getElementById('brand');
  brand.replaceChildren(h('span', { svg: markSVG() }), h('span', {}, 'pass', h('b', {}, 'by')));
  renderTicker();
}

function renderTicker() {
  const items = session && session.channel !== 'walkup'
    ? [session.level === 'personal' ? t('personalNote') : t('anonNote'), t('tickerLive'), t('browse')]
    : [t('ticker', { offer: pick(store.offer.text) }), t('tickerApp'), pick(store.tagline)];
  const track = document.getElementById('ticker');
  // Kesintisiz kayma için iki kopya
  track.replaceChildren(...[...items, ...items].map((text) => h('span', {}, text)));
}

function setStatus(state) {
  const pill = document.getElementById('statusPill');
  pill.className = `status-pill ${state}`;
  document.getElementById('statusText').textContent =
    state === 'live' ? (session?.channel === 'walkup' ? t('guestStatus')
      : t(session?.verified === 'bluetooth' ? 'connectedBle' : 'connected', { device: session?.device ?? 'iPhone' }))
      : state === 'offline' ? t('offline') : t('waiting');
}

// ---------------------------------------------------------------------------
// Sahneler

const prizeLabel = (prize) => prize.kind === 'shipping' ? (lang() === 'en' ? 'SHIP' : 'KARGO') : percent(prize.value);
const post = (path, body) => fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

/** Ekrana dokunan misafir (telefonsuz): çark döner, ödül kasa koduyla ekranda görünür. */
function walkup() {
  if (session && session.channel !== 'walkup') return;
  post('/api/walkup', { storeId: store.id, locale: baseLang });
}

/**
 * Bekleme ekranı — tek mesaj, tek eylem: "Çevir, kazan."
 * Ekrana dokunan çarkı çevirir; telefonu olan QR'ı okutup (uygulama gerekmez) vitrini telefonundan yönetir.
 * Uygulaması olanlar Bluetooth ile zaten otomatik bağlanır (alt şeritte yazar).
 */
function showIdle() {
  clearTimers();
  stopWheel();
  setLang(baseLang);
  renderChrome();
  setStatus('waiting');
  const looks = catalog.looks.filter((l) => l.store === store.id);
  let index = 0;
  show('idle', (el) => {
    const spinner = h('button', { class: 'wheel-wrap idle-wheel', type: 'button', 'aria-label': t('tapToSpin') },
      h('div', { class: 'pointer' }),
      h('div', { class: 'wheel-rotor idle-rotor', svg: wheelSVG(catalog.prizes, prizeLabel) }),
      h('span', { class: 'tap-badge' }, h('i'), t('tapToSpin')),
    );
    spinner.addEventListener('click', walkup);

    const qr = h('div', { class: 'join-qr' });
    const refreshQR = async () => {
      try {
        const data = await (await fetch(`/api/screen/qr?store=${encodeURIComponent(store.id)}`)).json();
        qr.innerHTML = qrSVG(data.url);
        later(refreshQR, data.refreshInMs);
      } catch {
        later(refreshQR, 5000);
      }
    };
    const localDisplay = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname);
    const tvMode = params.get('view') === 'tv' || (!localDisplay && !location.search);
    if (!tvMode) refreshQR();

    const feature = h('div', { class: 'feature' });
    const paint = () => {
      const look = looks[index++ % looks.length];
      if (!look) return;
      feature.replaceChildren(
        lookNode(look, 'feature-art swap'),
        h('div', { class: 'feature-text' },
          h('small', {}, t('nowInWindow')),
          h('b', {}, pick(look.name)),
          h('span', {}, price(look.price, catalog.currency)),
        ),
      );
    };
    paint();
    const cycle = () => { paint(); later(cycle, 4000); };
    later(cycle, 4000);

    if (tvMode) {
      el.append(feature, h('div', {},
        h('div', { class: 'overline' }, store.name),
        h('h1', { class: 'headline' }, t('idle1'), h('br'), t('idle2'), ' ', h('span', { class: 'accent' }, t('idle3'))),
        h('p', { class: 'lead' }, t('idleSub')),
      ));
      return;
    }
    el.append(
      spinner,
      h('div', {},
        h('div', { class: 'overline' }, pick(store.offer.text)),
        h('h1', { class: 'headline', style: 'margin-top:26px' }, t('spinWin1'), h('br'), h('span', { class: 'accent' }, t('spinWin2'))),
        h('p', { class: 'lead' }, t('spinWinSub')),
        h('div', { class: 'join' },
          qr,
          h('div', { class: 'join-text' },
            h('b', {}, t('qrScan')),
            h('span', {}, t('qrNoApp')),
          ),
        ),
        feature,
      ),
    );
  });
}

function profileChips() {
  const p = session.profile;
  const chips = [
    h('span', { class: `chip level-${session.level}` }, session.level === 'personal' ? t('personal') : t('anonymous')),
  ];
  const fit = t(`fit_${p.fit}`);
  if (fit) chips.push(h('span', { class: 'chip' }, fit));
  if (p.sizes?.top) chips.push(h('span', { class: 'chip' }, `${t('size')} ${p.sizes.top} · ${p.sizes.bottom} · ${p.sizes.shoe}`));
  for (const id of p.styles.slice(0, 3)) chips.push(h('span', { class: 'chip' }, pick(catalog.styles.find((s) => s.id === id))));
  if (p.colors.length) {
    chips.push(h('span', { class: 'chip' }, p.colors.slice(0, 5).map((id) => h('i', { class: 'dot', style: `background:${colorOf(id)}` }))));
  }
  return chips;
}

function showWelcome() {
  clearTimers();
  stopWheel();
  setLang(session.locale);
  renderChrome();
  setStatus('live');
  show('welcome', (el) => {
    el.append(
      h('div', {},
        h('div', { class: 'overline' }, t('picked', { n: session.looks.length })),
        h('h1', { class: 'headline', style: 'margin-top:28px' },
          session.profile.firstName ? t('helloName', { name: session.profile.firstName }) : t('hello')),
        h('div', { class: 'chips' }, profileChips()),
      ),
      h('div', { class: 'orb welcome-orb', svg: markSVG({ tiled: false, color: '#FFFFFF', waves: '#D4FF3F' }) }),
    );
  });
  later(showLook, 3000);
}

function showLook() {
  clearTimers();
  stopWheel();
  const ranked = session.looks[session.index] ?? session.looks[0];
  const look = lookById(ranked.id);
  show('look', (el) => {
    el.append(
      h('div', { class: 'orb' },
        lookNode(look, 'swap'),
      ),
      h('div', {},
        h('div', { class: 'counter' }, `${String(session.index + 1).padStart(2, '0')} / ${String(session.looks.length).padStart(2, '0')}`),
        h('h2', { class: 'look-name' }, pick(look.name)),
        h('div', { class: 'look-price' }, price(look.price, catalog.currency)),
        h('div', { class: 'chips' }, ranked.reasons.slice(0, 3).map((code) => h('span', { class: 'chip reason' }, `✓ ${reasonText(code)}`))),
        h('div', { class: 'thumbs' }, session.looks.map((r, i) => {
          const l = lookById(r.id);
          return lookNode(l, `thumb${i === session.index ? ' active' : ''}`);
        })),
        h('div', { class: 'hint' }, h('span', { class: 'phone' }), t('browse')),
      ),
    );
  });
}

function showTryOn() {
  clearTimers();
  const ranked = session.looks[session.index] ?? session.looks[0];
  const look = lookById(ranked.id);
  const heightCm = session.profile.heightCm ?? 172;
  const factor = 0.92 + (Math.min(Math.max(heightCm, 150), 200) - 150) / 50 * 0.12;
  show('tryon', (el) => {
    const fitting = h('div', { class: 'fitting', svg: mannequinSVG(catalog, look, colorOf) });
    fitting.querySelector('.mannequin').style.height = `${Math.round(700 * factor)}px`;
    el.append(
      fitting,
      h('div', {},
        h('div', { class: 'overline' }, t('tryOn')),
        h('h2', { class: 'look-name' }, pick(look.name)),
        h('div', { class: 'look-price' }, price(look.price, catalog.currency)),
        h('p', { class: 'lead' }, t('scaled', { h: heightCm })),
        h('div', { class: 'swatches' }, look.colors.map((id) => h('i', { style: `background:${colorOf(id)}` }))),
      ),
    );
  });
}

function showGame() {
  clearTimers();
  const labelOf = prizeLabel;
  const walk = session?.channel === 'walkup';
  show('game', (el) => {
    el.append(
      h('div', { class: 'wheel-wrap' },
        h('div', { class: 'pointer' }),
        h('div', { class: 'wheel-rotor', id: 'rotor', svg: wheelSVG(catalog.prizes, labelOf) }),
      ),
      h('div', {},
        h('div', { class: 'overline' }, pick(store.offer.text)),
        h('h2', { class: 'look-name' }, t(walk ? 'walkSpinTitle' : 'spinTitle')),
        h('p', { class: 'lead' }, t(walk ? 'walkSpinSub' : 'spinSub')),
        h('div', { class: 'prize-list' }, catalog.prizes.map((p) => h('span', { class: 'chip' }, p.kind === 'shipping' ? t('shipping') : percent(p.value)))),
      ),
    );
  });
  startWheel();
}

function startWheel() {
  stopWheel();
  wheel.spinning = true;
  wheel.last = performance.now();
  const frame = (now) => {
    const rotor = document.getElementById('rotor');
    wheel.angle += ((now - wheel.last) / 1000) * 420;
    wheel.last = now;
    if (rotor) {
      rotor.style.transition = 'none';
      rotor.style.transform = `rotate(${wheel.angle}deg)`;
    }
    if (wheel.spinning) wheel.raf = requestAnimationFrame(frame);
  };
  wheel.raf = requestAnimationFrame(frame);
}

function stopWheel() {
  wheel.spinning = false;
  cancelAnimationFrame(wheel.raf);
}

/** Çarkı kazanılan dilimin işaretçi altına gelecek şekilde yavaşlatır (iOS WheelGame ile aynı hesap). */
function landWheel(prizeIndex, done) {
  if (!document.getElementById('rotor')) showGame();
  stopWheel();
  const segment = 360 / catalog.prizes.length;
  let target = -(prizeIndex * segment + segment / 2);
  while (target < wheel.angle + 720) target += 360;
  const rotor = document.getElementById('rotor');
  requestAnimationFrame(() => {
    rotor.style.transition = 'transform 2.6s cubic-bezier(.3, .45, .35, 1)';
    rotor.style.transform = `rotate(${target}deg)`;
  });
  wheel.angle = target;
  later(done, 2900);
}

function showCoupon() {
  clearTimers();
  const coupon = session.coupon;
  show('coupon', (el) => {
    const countdown = h('b', {}, '');
    const tick = () => {
      const left = Math.max(0, Math.floor((coupon.expiresAtMs - Date.now()) / 1000));
      const hh = String(Math.floor(left / 3600)).padStart(2, '0');
      const mm = String(Math.floor((left % 3600) / 60)).padStart(2, '0');
      const ss = String(left % 60).padStart(2, '0');
      countdown.textContent = `${hh}:${mm}:${ss}`;
    };
    tick();
    clearInterval(countdownTimer);
    countdownTimer = setInterval(tick, 1000);
    const value = couponValue(coupon);
    const app = session.channel === 'app';
    el.append(
      h('div', {},
        h('div', { class: 'overline' }, t('won')),
        h('div', { class: `value${value.length > 4 ? ' small' : ''}` }, value),
        h('p', { class: 'lead' }, t('validAt', { store: store.name })),
        // Telefonu olmayan da kuponunu kullanabilsin: kasada 4 haneli kodu söylemesi yeterli.
        coupon.cashier ? h('div', { class: 'cashier' }, h('span', {}, t('cashierSay')), h('b', {}, coupon.cashier)) : null,
        h('div', { class: 'countdown' }, t('remaining'), countdown),
      ),
      h('div', { class: 'qr-card' },
        h('div', { svg: qrSVG(app ? `passby://coupon/${coupon.code}` : coupon.url) }),
        h('div', { class: 'code' }, coupon.code),
        h('div', { class: 'chip level-anonymous' }, t(app ? 'sentToPhone' : session.channel === 'web' ? 'onYourPhone' : 'takeToPhone')),
      ),
    );
  });
}

function showBye(firstName, locale) {
  clearTimers();
  stopWheel();
  clearInterval(countdownTimer);
  setLang(locale ?? baseLang);
  setStatus('waiting');
  show('center-scene', (el) => {
    el.append(
      h('div', {},
        h('div', { svg: markSVG() }),
        h('h1', { class: 'headline' }, firstName ? t('byeName', { name: firstName }) : t('bye')),
        h('p', { class: 'lead', style: 'margin: 34px auto 0' }, t('byeSub')),
      ),
    );
  });
  later(showIdle, 4200);
}

/** Yeniden bağlanınca sunucudaki oturum durumunu geri yükle. */
function restore() {
  setLang(session.locale);
  renderChrome();
  setStatus('live');
  if (session.mirror?.on) showMirror();
  else if (session.coupon) showCoupon();
  else if (session.game === 'spinning') showGame();
  else if (session.tryOn) showTryOn();
  else showLook();
}

// ---------------------------------------------------------------------------
// Canlı Ayna — kamera + marka kombinleri (Koton kadın, Kiğılı erkek)

function mirrorPanel(m) {
  const rows = [];
  m.pieces.forEach((p, i) => {
    if (i > 0) rows.push(h('div', { class: 'combo-plus' }, '+'));
    rows.push(h('div', { class: `combo-row${p.render ? '' : ' accessory'}` },
      h('img', { src: p.item.thumb, alt: '', crossorigin: 'anonymous' }),
      h('div', { class: 'combo-text' },
        h('div', { class: 'combo-label' }, pick(p.label)),
        h('div', { class: 'combo-name' }, p.item.title),
      ),
      h('div', { class: 'combo-price' }, price(p.item.price, catalog.currency),
        h('small', {}, p.render ? t('mirrorWorn') : t('mirrorAccessory'))),
    ));
  });
  return h('div', { class: 'combo-panel' },
    h('div', { class: 'overline' }, `${m.brand} × Passby${m.gender ? ` · ${pick(m.gender)}` : ''}`),
    h('h2', { class: 'combo-title' }, m.title ? pick(m.title) : ''),
    h('div', { class: 'combo-list' }, rows),
    h('div', { class: 'combo-total' }, h('span', {}, t('mirrorTotal')), h('b', {}, price(m.total, catalog.currency))),
    h('div', { class: 'combo-hint' }, t('mirrorHint')),
  );
}

async function showFit(state) {
  if (!mirrorUI) return;
  const frame = mirrorUI.countdown.parentElement;
  frame.querySelector('.fit-result')?.remove();
  if (!state) return;
  const overlay = h('div', { class: 'fit-result' });
  frame.append(overlay);
  if (state === 'countdown') {
    overlay.textContent = '3';
    later(() => { overlay.textContent = '2'; }, 1000);
    later(() => { overlay.textContent = '1'; }, 2000);
  } else if (state === 'processing') {
    overlay.textContent = 'Fotoğrafın hazırlanıyor…';
  } else if (state === 'ready') {
    try {
      const response = await fetch(`/api/fit?sessionId=${encodeURIComponent(session.id)}`, { headers: tvHeaders() });
      if (!response.ok || response.headers.get('Content-Type') !== 'image/jpeg') throw new Error();
      const image = new Image();
      const src = URL.createObjectURL(await response.blob());
      image.onload = image.onerror = () => URL.revokeObjectURL(src);
      image.src = src;
      overlay.replaceChildren(image, h('small', {}, 'Yapay zekâ ile sanal deneme'));
      overlay.classList.add('ready');
    } catch {
      overlay.textContent = 'Sonucu telefondan görüntüle';
    }
  } else {
    overlay.textContent = 'Deneme tamamlanamadı';
    later(() => overlay.remove(), 4000);
  }
}

function showMirror() {
  const m = session.mirror;
  if (mirrorUI && (mirrorUI.sessionId !== session.id || mirrorUI.phone !== m.phone)) {
    mirrorUI.mirror.stop();
    mirrorUI = null;
  }
  if (mirrorUI) {
    mirrorUI.panel.replaceWith((mirrorUI.panel = mirrorPanel(m)));
    mirrorUI.mirror.setPieces(m.pieces);
    if (m.snapshotSeq > mirrorUI.lastSnapshotSeq) {
      mirrorUI.lastSnapshotSeq = m.snapshotSeq;
      takeSnapshot();
    }
    return;
  }
  clearTimers();
  stopWheel();
  const canvas = h('canvas', { class: 'mirror-canvas', width: 940, height: 706 });
  const status = h('div', { class: 'mirror-status' });
  const countdown = h('div', { class: 'mirror-countdown' });
  const panel = mirrorPanel(m);
  show('mirror', (el) => {
    el.append(
      h('div', { class: 'mirror-frame' },
        canvas,
        h('div', { class: 'mirror-badge' }, h('i'), t('mirrorLive')),
        status,
        countdown,
        h('div', { class: 'mirror-privacy' }, t(m.phone ? 'phonePrivacy' : 'mirrorPrivacy')),
      ),
      panel,
    );
  });
  const mirror = createMirror({
    canvas,
    phoneSession: m.phone ? session.id : null,
    testImage: params.get('mirrorTest'),
    onStatus: (key) => {
      const text = key === 'live' && !m.phone && !mirror.isReady() ? t('mirrorPreparing') : key === 'live' ? '' : t(`mirror_${key}`);
      if (status.textContent !== text) status.textContent = text;
      status.classList.toggle('hidden', !text);
    },
  });
  mirrorUI = { sessionId: session.id, phone: m.phone, mirror, panel, lastSnapshotSeq: m.snapshotSeq, countdown };
  mirror.setPieces(m.pieces);
  mirror.start();
  if (session.fitState) showFit(session.fitState);
}

function takeSnapshot() {
  const ui = mirrorUI;
  const sessionId = session.id;
  let n = 3;
  const tick = () => {
    if (mirrorUI !== ui) return;
    if (n > 0) {
      ui.countdown.textContent = String(n--);
      ui.countdown.classList.add('on');
      later(tick, 800);
      return;
    }
    ui.countdown.textContent = '';
    ui.countdown.classList.remove('on');
    ui.countdown.classList.add('flash');
    later(() => ui.countdown.classList.remove('flash'), 400);
    const image = ui.mirror.snapshot(`${session.mirror.brand} × Passby · ${session.mirror.title ? pick(session.mirror.title) : ''}`);
    fetch('/api/snapshot', { method: 'POST', headers: { ...tvHeaders(), 'Content-Type': 'application/json' }, body: JSON.stringify({ sessionId, image }) });
  };
  tick();
}

// ---------------------------------------------------------------------------
// Sunucu olayları (Server-Sent Events)

function handle(event) {
  switch (event.type) {
    case 'idle':
      if (!session) showIdle();
      break;
    case 'state':
      session = event.session;
      restore();
      break;
    case 'takeover':
      session = event.session;
      if (session.channel === 'walkup') { setStatus('live'); break; } // ardından hemen 'spin' gelir
      showWelcome();
      break;
    case 'look':
      if (!session) return;
      session.index = event.index;
      session.tryOn = false;
      showLook();
      break;
    case 'tryon':
      if (!session) return;
      session.tryOn = event.on;
      if (event.on) showTryOn(); else showLook();
      break;
    case 'spin':
      if (!session) return;
      session.game = 'spinning';
      showGame();
      break;
    case 'stop':
      if (!session) return;
      session.coupon = event.coupon;
      session.game = 'done';
      landWheel(event.prizeIndex, showCoupon);
      break;
    case 'fit':
      if (!session) return;
      session.fitState = event.state;
      showFit(event.state);
      break;
    case 'mirror':
      if (!session) return;
      session.mirror = event.mirror;
      if (event.mirror.on) showMirror();
      else if (mirrorUI) restore();
      break;
    case 'end':
      session = null;
      renderTicker();
      if (event.channel === 'walkup') showIdle();
      else showBye(event.firstName, event.locale);
      break;
  }
}

function connect() {
  const events = new EventSource(`/events?store=${encodeURIComponent(store.id)}`);
  events.onmessage = (message) => handle(JSON.parse(message.data));
  events.onopen = () => setStatus(session ? 'live' : 'waiting');
  events.onerror = () => setStatus('offline'); // EventSource kendisi yeniden bağlanır
}

function fitStage() {
  const stage = document.getElementById('stage');
  const scale = Math.min(innerWidth / 1920, innerHeight / 1080);
  stage.style.transform = `translate(${(innerWidth - 1920 * scale) / 2}px, ${(innerHeight - 1080 * scale) / 2}px) scale(${scale})`;
}

/**
 * Sunum kısayolları (vitrin klavyesi): M = Canlı Ayna aç/kapat (oturum yoksa demo oturumu açar),
 * K = kadın (Koton), E = erkek (Kiğılı), 1–4 = o markanın hazır kombinleri, P = fotoğraf.
 * Normalde bunları telefon yönetir.
 */
async function mirrorShortcut(key) {
  const post = (path, body) => fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).then((r) => r.json());
  let id = session?.id;
  if (!id) id = (await post('/api/demo', { storeId: store.id, locale: baseLang })).sessionId;
  const on = session?.mirror?.on;
  if (key === 'm') return post('/api/action', { sessionId: id, action: on ? 'mirror.off' : 'mirror.on' });
  if (key === 'p') return post('/api/action', { sessionId: id, action: 'mirror.snapshot' });
  if (key === 'k' || key === 'e') {
    const brand = key === 'k' ? 'koton' : 'kigili';
    return post('/api/action', { sessionId: id, action: on ? 'mirror.brand' : 'mirror.on', args: { brand } });
  }
  const brandId = session?.mirror?.brandId ?? 'koton';
  const combos = (await (await fetch(`/api/brands/${brandId}`)).json()).combos;
  const combo = combos[Number(key) - 1];
  if (!combo) return;
  if (!on) await post('/api/action', { sessionId: id, action: 'mirror.on', args: { brand: brandId } });
  return post('/api/action', { sessionId: id, action: 'mirror.combo', args: { comboId: combo.id, brand: brandId } });
}

async function boot() {
  catalog = await (await fetch('/catalog.json')).json();
  store = catalog.stores.find((s) => s.id === params.get('store')) ?? catalog.stores[0];
  setLang(baseLang);
  fitStage();
  addEventListener('resize', fitStage);
  showIdle();
  connect();

  addEventListener('keydown', (e) => {
    if (e.key === ' ' || e.key === 'Enter') {
      e.preventDefault();
      walkup();
    } else if (e.key === 'd' || e.key === 'D') {
      fetch('/api/demo', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ storeId: store.id, locale: baseLang }) });
    } else if ('mMpPkKeE1234'.includes(e.key)) {
      mirrorShortcut(e.key.toLowerCase());
    } else if (e.key === 'f' || e.key === 'F') {
      document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen();
    }
  });
}

boot();
