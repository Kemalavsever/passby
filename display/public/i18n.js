// Vitrin ekranı metinleri. Oturum sırasında telefonun dili (locale) kullanılır.

const STRINGS = {
  tr: {
    mirror_waitingPhone: 'Telefon kamerası bekleniyor…',
    phonePrivacy: 'iPhone ön kamerası · Canlı görüntü Wi-Fi üzerinden aktarılıyor.',
    spinWin1: 'Çevir,',
    spinWin2: 'kazan.',
    spinWinSub: 'Ekrana dokun ya da telefon kameranla QR’ı okut.',
    tapToSpin: 'DOKUN, ÇEVİR',
    qrScan: 'Telefon kamerasıyla okut',
    qrNoApp: 'Uygulama gerekmez · vitrini telefonundan yönet',
    nowInWindow: 'Şu an vitrinde',
    walkSpinTitle: 'Çark dönüyor…',
    walkSpinSub: 'Bakalım bugün şansın ne diyor!',
    cashierSay: 'Kasada bu kodu söyle',
    takeToPhone: 'Okut, kuponun telefonunda kalsın',
    onYourPhone: 'Kuponun telefonunda da açık',
    guestStatus: 'Misafir · ekrandan oynuyor',
    tickerApp: 'Passby uygulaması varsa yaklaşman yeter · Bluetooth ile tanır',
    idle1: 'Yaklaş.',
    idle2: 'Vitrin seni',
    idle3: 'tanısın.',
    idleSub: 'Passby uygulamasını aç, Bluetooth açık kalsın — bu vitrin yalnızca sana özel bir teklif hazırlasın.',
    step1: 'Passby’ı aç',
    step2: 'Bluetooth açık',
    step3: 'Vitrine yaklaş',
    qrConnect: 'Bluetooth yok mu? Okut ya da kodu yaz',
    waiting: 'Yakındaki telefonlar bekleniyor',
    connected: '{device} bağlı',
    connectedBle: '{device} bağlı · Bluetooth ile doğrulandı',
    mirrorLive: 'CANLI AYNA',
    mirrorPrivacy: 'Görüntün yalnızca bu ekranda işlenir, kaydedilmez.',
    mirrorWorn: 'aynada',
    mirrorAccessory: 'aksesuar',
    mirrorTotal: 'Kombin toplamı',
    mirrorHint: 'Kombini telefonundan değiştir · fotoğrafını çek',
    mirrorPreparing: 'Kıyafetler hazırlanıyor…',
    mirror_loading: 'Yapay zekâ modeli yükleniyor…',
    mirror_noCamera: 'Kamera kullanılamıyor — izin verildi mi?',
    mirror_modelError: 'Yapay zekâ modeli yüklenemedi — internet bağlantısını kontrol et',
    mirror_searching: 'Kameranın karşısına geç',
    mirror_closer: 'Omuzların görünsün — biraz geri çekil',
    offline: 'Sunucu bağlantısı yok',
    helloName: 'Merhaba {name}.',
    hello: 'Merhaba!',
    anonymous: 'Anonim profil',
    personal: 'Kişisel profil',
    anonNote: 'Anonim profil · kimliğin bu ekranda gösterilmez',
    personalNote: 'Kişisel profil · geçmiş alışverişlerinle eşleştirildi',
    picked: 'Senin için {n} parça seçtik',
    size: 'Beden',
    height: '{h} cm',
    browse: 'Telefonundan gez · Üzerimde dene · Çarkı çevir',
    tryOn: 'Sanal deneme',
    scaled: '{h} cm boyuna göre ölçeklendi',
    spinTitle: 'Telefonundan DUR’a bas!',
    spinSub: 'Çark durduğunda kodun hem burada hem telefonunda.',
    won: 'Kazandın!',
    validAt: '{store} mağazasında geçerli',
    sentToPhone: 'Cüzdanına da eklendi',
    remaining: 'Kalan süre',
    shipping: 'Ücretsiz kargo',
    byeName: 'Görüşmek üzere, {name}!',
    bye: 'Görüşmek üzere!',
    byeSub: 'Kuponun cüzdanında seni bekliyor.',
    reasonStyle: 'Tarzın: {x}',
    reasonColor: 'Sevdiğin renk: {x}',
    reasonCategory: 'İlgi alanın: {x}',
    reasonSize: 'Bedenin var: {x}',
    reasonHistory: 'Geçmiş alışverişlerine uygun',
    fit_women: 'Kadın', fit_men: 'Erkek', fit_unisex: 'Unisex', fit_unspecified: '',
    ticker: '{offer} · Ekrana dokun, çarkı çevir · Kasada kodunu söyle',
    tickerLive: 'Bu ekran şu an sana özel · Oturum 3 dk hareketsizlikte kapanır',
  },
  en: {
    mirror_waitingPhone: 'Waiting for phone camera…',
    phonePrivacy: 'iPhone front camera · Streaming over Wi-Fi.',
    spinWin1: 'Spin,',
    spinWin2: 'win.',
    spinWinSub: 'Tap the screen or scan the QR with your phone camera.',
    tapToSpin: 'TAP TO SPIN',
    qrScan: 'Scan with your phone camera',
    qrNoApp: 'No app needed · control the window from your phone',
    nowInWindow: 'In the window now',
    walkSpinTitle: 'Spinning…',
    walkSpinSub: 'Let’s see what luck says today!',
    cashierSay: 'Tell the cashier this code',
    takeToPhone: 'Scan to keep the coupon on your phone',
    onYourPhone: 'Your coupon is open on your phone too',
    guestStatus: 'Guest · playing on screen',
    tickerApp: 'Have the Passby app? Just walk up · Bluetooth recognises you',
    idle1: 'Come closer.',
    idle2: 'Let the window',
    idle3: 'know you.',
    idleSub: 'Open the Passby app and keep Bluetooth on — this window will prepare an offer just for you.',
    step1: 'Open Passby',
    step2: 'Bluetooth on',
    step3: 'Walk up',
    qrConnect: 'No Bluetooth? Scan or type the code',
    waiting: 'Waiting for nearby phones',
    connected: '{device} connected',
    connectedBle: '{device} connected · verified via Bluetooth',
    mirrorLive: 'LIVE MIRROR',
    mirrorPrivacy: 'Your image is processed only on this screen and never stored.',
    mirrorWorn: 'on you',
    mirrorAccessory: 'accessory',
    mirrorTotal: 'Outfit total',
    mirrorHint: 'Change the outfit from your phone · take a photo',
    mirrorPreparing: 'Preparing the clothes…',
    mirror_loading: 'Loading the AI model…',
    mirror_noCamera: 'Camera unavailable — was access granted?',
    mirror_modelError: 'Couldn’t load the AI model — check the internet connection',
    mirror_searching: 'Step in front of the camera',
    mirror_closer: 'Show your shoulders — step back a little',
    offline: 'No server connection',
    helloName: 'Hello {name}.',
    hello: 'Hello!',
    anonymous: 'Anonymous profile',
    personal: 'Personal profile',
    anonNote: 'Anonymous profile · your identity is never shown here',
    personalNote: 'Personal profile · matched with your purchase history',
    picked: 'We picked {n} pieces for you',
    size: 'Size',
    height: '{h} cm',
    browse: 'Browse from your phone · Try it on · Spin the wheel',
    tryOn: 'Virtual try-on',
    scaled: 'Scaled to your {h} cm height',
    spinTitle: 'Hit STOP on your phone!',
    spinSub: 'When the wheel stops, your code shows up here and on your phone.',
    won: 'You won!',
    validAt: 'Valid at {store}',
    sentToPhone: 'Also saved to your wallet',
    remaining: 'Time left',
    shipping: 'Free shipping',
    byeName: 'See you soon, {name}!',
    bye: 'See you soon!',
    byeSub: 'Your coupon is waiting in your wallet.',
    reasonStyle: 'Your style: {x}',
    reasonColor: 'A color you love: {x}',
    reasonCategory: 'Your interest: {x}',
    reasonSize: 'Your size is in: {x}',
    reasonHistory: 'Matches your past purchases',
    fit_women: 'Women', fit_men: 'Men', fit_unisex: 'Unisex', fit_unspecified: '',
    ticker: '{offer} · Tap the screen, spin the wheel · Tell the cashier your code',
    tickerLive: 'This screen is personalised for you · Session ends after 3 min idle',
  },
};

let current = 'tr';

export function setLang(lang) {
  current = lang === 'en' ? 'en' : 'tr';
  document.documentElement.lang = current;
}

export const lang = () => current;

export function t(key, vars = {}) {
  const template = STRINGS[current][key] ?? STRINGS.tr[key] ?? key;
  return template.replace(/\{(\w+)\}/g, (_, name) => String(vars[name] ?? ''));
}

/** Katalogdaki {tr, en} nesnesinden metin seçer. */
export function pick(value) {
  if (!value) return '';
  if (typeof value === 'string') return value;
  return value[current] ?? value.tr;
}

export function percent(value) {
  return current === 'en' ? `${value}%` : `%${value}`;
}

export function price(value, currency = 'TRY') {
  return new Intl.NumberFormat(current === 'en' ? 'en-US' : 'tr-TR', {
    style: 'currency', currency, currencyDisplay: 'narrowSymbol', maximumFractionDigits: 0,
  }).format(value);
}
