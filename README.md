# Passby — İnteraktif Akıllı Vitrin

Mağaza vitrinindeki dijital ekran, önünden geçen kullanıcının telefonuyla (Bluetooth / Wi‑Fi) haberleşir ve
ona özel ürün önerileri, sanal deneme ve QR indirim kodu gösterir. Kullanıcı ne paylaşacağına kendisi karar
verir: **anonim** (yalnızca beden/tarz) ya da **kişisel** (adı + geçmiş alışverişleri).

| Parça | Klasör | Teknoloji |
|---|---|---|
| iOS uygulaması | `ios/` | SwiftUI, SwiftData, Keychain, CoreBluetooth, VisionKit (QR), Network (Bonjour) |
| Vitrin ekranı + sunucu | `display/` | Node.js (sıfır bağımlılık), Server‑Sent Events, HTML/CSS/JS |
| Ortak veri | `shared/catalog.json` | Mağazalar, ürünler, renkler, stiller, kıyafet çizimleri (SVG yolları), ödüller |

Tasarım dili: açık krem zemin + canlı turuncu (`#FF5A1F`), SF Pro Expanded başlıklar, stok görsel yerine
tamamen vektör çizimler (tenteli vitrin, manken, kıyafetler). Logo: "P" + yayın dalgaları.

---

## Hızlı başlangıç

**1. Vitrin sunucusu**

```bash
node display/server.mjs
```

Tarayıcıda `http://localhost:8787/?store=kavak` açılır (diğer mağazalar: `mono`, `lune`, `atlas`, `nordlys`, `koza`).
Vitrin ekranında **F** tam ekran yapar, **D** telefonsuz demo oturumu başlatır. `?lang=en` bekleme ekranını İngilizce yapar.

**2. iOS uygulaması**

```bash
open ios/Passby.xcodeproj
```

Bir iPhone simülatörü seçip ⌘R. Komut satırından derlemek için:

```bash
xcodebuild -project ios/Passby.xcodeproj -scheme Passby -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Gerçek iPhone'da çalıştırmak için Xcode'da *Signing & Capabilities* bölümünden kendi Apple ID ekibini seç.
Telefon ve Mac aynı Wi‑Fi'daysa uygulama vitrin sunucusunu **Bonjour ile kendiliğinden bulur**
(Profil → Sunum → Vitrin sunucusu). Simülatör `http://localhost:8787` adresini kullanır.

---

## Gerçek test: Mac = vitrin televizyonu, iPhone = Passby

**1. Mac'i vitrin yap**

```bash
./mac-vitrin/build.sh
open "mac-vitrin/build/Passby Vitrin.app"
```

Uygulama vitrin sunucusunu kendisi başlatır, vitrin ekranını gösterir ve Mac'in Bluetooth'uyla `PB KAVAK`
adıyla yayın yapar (ilk açılışta macOS Bluetooth izni ister). Üstteki çubuktan mağaza seçilir; **TV modu** tam
ekran yapar, ⌘K çubuğu gizler/gösterir.

**2. iPhone'a kur:** Xcode'da `ios/Passby.xcodeproj` aç → *Passby* hedefi → *Signing & Capabilities* → Team: kendi
Apple ID'n (gerekirse Bundle Identifier'ı benzersiz yap, ör. `com.adin.passby`) → üstten iPhone'unu seç → ⌘R.
İlk kurulumda iPhone'da *Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu* açık olmalı ve *Ayarlar → Genel →
VPN ve Cihaz Yönetimi*'nden geliştiriciye güvenilmeli. iPhone ile Mac **aynı Wi‑Fi**'da olmalı.

**3. Dene:** Telefonu Mac'e yaklaştır (≈ 1–2 m). Uygulama vitrini Bluetooth ile duyar, kısa bir bağlantıyla
mağaza ve sunucu adresini okur, Keşfet'te *"Şu an önündesin"* çıkar. **Vitrini Ele Geçir** → telefon vitrine
taze bir nonce yazar, vitrin imzalar, sunucu imzayı doğrular → Mac ekranı senin oturumuna geçer
(*"Bluetooth ile doğrulandı"*). Canlı durum: Profil → Sunum → *Passby Link (Bluetooth)*.

Protokol ayrıntısı: `display/link.mjs` (imza = HMAC‑SHA256, 120 sn geçerli, tek kullanımlık). Testler:
`node --test display/link.test.mjs` ve `mac-vitrin/build.sh` içindeki öz‑test aynı test vektörünü
(`shared/link-test-vector.json`) kullanır.

---

## Gerçek marka mağazaları: Koton (kadın) ve Kiğılı (erkek)

Caddedeki 6 örnek mağazaya ek olarak **Koton** ve **Kiğılı** mağazaları gerçek ürünleriyle katalogdadır
(`shared/catalog.json`; görseller markaların CDN'inden canlı yüklenir). Ürünleri güncellemek için:

```bash
node display/brands/export-catalog.mjs
```

Bu mağazalarda **Üzerimde dene**, manken yerine vitrin kamerasında Canlı Ayna'yı o ürünle açar.

## Canlı Ayna (Mac kamerası + Koton / Kiğılı canlı ürün akışı)

Vitrin (Mac) kamerası seni çeker; Kiğılı'nın gerçek ürünleri üzerine giydirilir.

- **Ürünler:** `display/brands/` — Kiğılı (Shopify `/products.json`) ve Koton (Akinon kategori JSON'u) akışları
  okunur, kategorilere ayrılır, hazır kombinler kurulur (Koton: Elbise, Ofis, Denim günü, Etek & bluz;
  Kiğılı: Hazır Giy Çık, Takım elbise, Ofis klasiği, Hafta sonu).
  Görseller vitrin ekranında doğrudan Kiğılı CDN'inden yüklenir.
- **Giydirme:** `display/public/mirror.js` — MediaPipe PoseLandmarker ürün fotoğrafındaki mankenin iskeletini ve
  silüetini bulur, kıyafeti gövde / üst kol / ön kol / uyluk / baldır parçalarına ayırır; kameradaki iskelete her
  parçayı ayrı oturtur. Ürünün farklı açılardan çekilmiş fotoğraflarından kullanıcının dönüşüne en yakını seçilir;
  arkasını dönünce (yüz görünmüyorsa) arka fotoğraf kullanılır.
- **Önceden hazırlama:** kıyafet kesimi sunucunun açtığı görünmez bir Chrome sekmesinde (`display/public/prepare.html`,
  `display/garments.mjs`) bir kez yapılır ve `display/.garments/` altına kaydedilir; ayna bunları anında yükler.
  Sunucu açılınca tüm Koton/Kiğılı ürünleri sırayla hazırlanır (ilk açılışta ~20 dk; istenen ürün sıranın başına
  geçer). Google Chrome kurulu olmalı. Teşhis: `curl localhost:8787/api/mirror-diag`.
- **Telefon:** canlı oturumda *Canlı ayna* kartı → kamerayı aç, kombin seç, parça değiştir, **Fotoğrafımı çek**
  (vitrin 3‑2‑1 sayar, fotoğraf ve ürün bağlantıları telefona gelir).
- **Vitrin klavyesi (sunum):** `M` ayna aç/kapat, `K` kadın (Koton), `E` erkek (Kiğılı), `1–4` kombinler,
  `P` fotoğraf. Mac uygulamasında ⌘R ekranı yeniler, ⌘K kontrol çubuğunu gösterir.
- **Gizlilik:** kamera görüntüsü vitrinden çıkmaz; yalnızca istenen fotoğraf sunucuya gelir, bellekte tutulur ve
  oturumla silinir. Ayna ekranında bu bilgi yazar.
- İnternet gerekir (MediaPipe modeli ve Kiğılı akışı). Akademik prototiptir; gerçek kullanımda marka ile anlaşma
  yapılıp ürün akışı resmi olarak bağlanır.

---

## Uygulamasız müşteri: dokun, okut, dokundur

Hocanın geri bildirimi: uygulaması olan zaten kodunu uygulamadan alır; asıl kazanılacak kitle **uygulaması olmayan**
yoldan geçen (teyzeler dahil). Vitrin kendi başına etkileşimli; ekranda tek mesaj, tek eylem: **"Çevir, kazan."**

| Yol | Ne olur | Gerekenler |
|---|---|---|
| **Ekrana dokun** | Çark döner; kazandığı kupon ekranda **4 haneli kasa koduyla** görünür ("Kasada bu kodu söyle: 4821"). | Hiçbir şey (dokunmatik TV ya da tıklama; sunumda `Boşluk`) |
| **QR'ı okut** | Telefon kamerası → tarayıcıda **Passby Web** (`/w`), kurulum yok: ürünleri gez, çarkı çevir, DUR'a bas, kupon telefonda kalır (`/c/<kod>`). | Herhangi bir akıllı telefon |
| **NFC'ye dokundur** | Vitrindeki etiket aynı sayfayı açar. | iPhone XS+ ya da NFC'li Android; etikete paneldeki adres yazılır (ör. "NFC Tools" uygulamasıyla) |
| **Passby uygulaması** | Yaklaşınca Bluetooth ile tanır (değişmedi); uygulama içi QR tarayıcı web adresini de tanır. | Uygulama |

- **Güvenlik:** QR'daki imza 30 sn'de bir değişir (HMAC, ~1 dk geçerli) → fotoğrafı çekilip evden bağlanılamaz.
  NFC etiketi mağazaya özel kalıcı imza taşır. Vitrin başkasındaysa web bağlantısı "şu an başka bir müşteride" der.
- **Televizyondan telefona Bluetooth isteği neden yok?** Uygulaması olmayan telefona Bluetooth ile içerik iten
  standart yol (Physical Web / Eddystone) Google tarafından 2018'de kapatıldı; iOS Safari'de Web Bluetooth yok.
  Geriye yalnızca cihaz taklidi (Flipper tarzı "BLE spam") kalıyor — yasa dışı ve ilkelerimize aykırı. Bu yüzden
  davet ekrandan, katılım QR/NFC ile tek adımda.
- **Kasa:** `http://localhost:8787/kasa` — müşterinin söylediği 4 haneli kodu gir, kupon "kullanıldı" olur.
- **Panel:** `http://localhost:8787/panel` — reklam hunisi (ekrana dokunan → QR okutan → NFC → uygulama → çark →
  kupon → kasada kullanan), mağaza başına canlı durum, NFC etiket adresleri, son kuponlar. Kişisel veri yok.
- **Mobil veri:** müşterinin telefonu mağaza Wi‑Fi'ında değil. `cloudflared` kuruluysa (`brew install cloudflared`)
  sunucu ücretsiz bir https tüneli açar ve QR bu adresi gösterir; değilse aynı Wi‑Fi'daki yerel adres kullanılır.
  `PUBLIC_URL=https://…` ile sabit adres de verilebilir.
  Hızlı tünel adresi her açılışta değişir; QR kendiliğinden güncellenir. NFC etiketi sabit adres ister → kalıcı
  kullanım için Cloudflare hesabıyla adlandırılmış tünel + `PUBLIC_URL`. Tünelden gelen istekler "dışarıdan" sayılır:
  panel, kasa ve Bluetooth anahtarı yalnızca bu bilgisayardan açılır.
- Dosyalar: `display/walkup.mjs` (imzalar, kupon defteri, ölçüm, tünel), `display/public/web.js|coupon.js|kasa.js|panel.js`.
  Kupon ve sayaçlar `display/.coupons.json`, `display/.metrics.json`.
- Kamera ile "durana dönme / el kaldırınca çark" sonraki faz (görüntü işleme).

---

## Sunum senaryosu (~3 dakika)

1. Tarayıcıda vitrin ekranını tam ekran aç (`F`). Bekleme döngüsü: "Yaklaş. Vitrin seni tanısın." Köşede
   Bluetooth'suz yedek yol için **QR + vitrin kodu** durur.
2. Uygulamada tanıtım (3 sayfa) → kayıt → kurulum (2 adım): **Tarzın**, sonra **Gizlilik** (paylaşım seviyesi,
   "Davranışıma göre kişiselleştir" izni, Bluetooth / bildirim / kamera).
3. **Keşfet**: demo yürüyüşü Kavak Denim'e yaklaşır, durum kartı "Şu an önündesin" olur, üstten banner gelir.
4. **Vitrini Ele Geçir**: vitrin "Merhaba!" der, eşleşme nedenleriyle öneriler gelir; **Üzerimde dene**, ♥ ile kaydet.
5. **Çarkı çevir → DUR!** Vitrinde ve telefonda aynı kupon + QR; kupon **Cüzdan**'a düşer.
6. Keşfet → **Senin için**: denenen ürün en üste çıkar ve kartta *"Kavak Denim vitrininde denedin · şimdi"* yazar.
   Karta dokun → **Neden bunu görüyorum?** (hangi veri, kaynağı ne, cihazdan çıktı mı).
7. **Profil → Reklam tercihleri**: kişiselleştirmeyi kapat → akıştaki davranış nedenleri kaybolur; ilgi profili,
   kanal (telefon / bilgisayar) ve sıklık sınırı. Her değişiklik **izin geçmişine** yazılır.
8. **Profil → Gizlilik & Bağlantı**: görünür/görünmez, paylaşım seviyesi, gerçek izin durumları, izin geçmişi,
   vitrinlere gönderilenler.
9. QR yolu: Keşfet → **QR ile bağlan** (gerçek iPhone'da kamera; simülatörde vitrin kodu, ör. `MONO`) ya da
   `xcrun simctl openurl booted "passby://connect?s=mono"`.

---

## Ekranlar

| Ekran | İçerik |
|---|---|
| Açılış & tanıtım | Animasyonlu logo; 3 sayfalık tanıtım, her sayfada özel çizim |
| Kayıt / giriş | Doğrulama, şifre gücü, hatalı giriş kilidi |
| Kurulum (2 adım) | Tarz (kalıp, stiller, renkler) → gizlilik (paylaşım seviyesi, kişiselleştirme izni, cihaz izinleri) |
| **Keşfet** | Durum kartı (aranıyor / önündesin / görünmez), QR ile bağlan, demo yürüyüşü, **Senin için** akışı |
| Canlı vitrin oturumu | Vitrinin canlı önizlemesi, öneriler + nedenleri, sanal deneme, kaydet, çark oyunu, gönderilen veri |
| **Cüzdan** | Passby puan ve seviye, bilet kuponlar, canlı geri sayım, QR, ödeme adımı (demo) |
| **Profil** | Tarzım · Gizlilik & Bağlantı · Reklam tercihleri · Cihazlarım · Hesap · Sunum |
| Reklam tercihleri | Davranışa göre kişiselleştirme (açık rıza, varsayılan kapalı), ilgi profili + sıfırla, kanallar, sıklık |
| Gizlilik & Bağlantı | Görünür/görünmez, paylaşım seviyesi, gerçek izin durumları, arka plan, izin geçmişi, gönderilenler |

---

## Mimari

```
 ┌──────────────── iPhone · Passby ────────────────┐
 │ ProximityEngine ── Demo yürüyüşü (simülasyon)    │        ┌────────── Mac / mağaza bilgisayarı ─────────┐
 │ OfferFeed ── "Senin için" (ilgi sinyalleri)      │        │  display/server.mjs (Node, bağımlılıksız)   │
 │ DisplayLink ── Bonjour "_passby._tcp" keşfi ─────┼─Wi‑Fi──▶  POST /api/takeover  (profil → öneriler)  │
 │             └─ HTTP POST ────────────────────────┼────────▶  POST /api/action    (next/tryon/spin/stop)│
 │ SwiftData (hesap, tercih, kupon, izin geçmişi)   │        │  GET  /events  (SSE) ──▶ vitrin ekranı      │
 │ Keychain (PBKDF2 şifre özeti)                    │        └──────────────────────────────────────────────┘
 └──────────────────────────────────────────────────┘
```

- Öneri motoru hem Swift'te (`Services/Recommender.swift`) hem sunucuda aynı puanlamayla çalışır: stil
  örtüşmesi, renk, kategori, beden uygunluğu, kişisel seviyede geçmiş alışveriş. Sunucuya ulaşılamazsa
  uygulama **önizleme modunda** kendi başına devam eder — demo asla kırılmaz.
- Kıyafet çizimleri `shared/catalog.json` içinde SVG yolu olarak tek yerde durur; iOS'ta küçük bir SVG yol
  çözücüyle (`Illustrations/Garments.swift`), vitrinde doğrudan `<path>` ile çizilir.
- Vitrin ekranındaki QR kodu internetsiz, kendi yazdığımız üreticiyle (`display/public/qr.js`) oluşturulur.
- **Senin için** akışı (`Services/OfferFeed.swift`) telefonda hesaplanır: kullanıcının verdiği tarz bilgisi her zaman,
  davranış sinyalleri (bakılan, denenen, kaydedilen ürünler, durulan vitrinler) yalnızca izin verildiyse kullanılır.
  Sinyaller 7 günde yarıya söner, 30 günden eskiler yok sayılır; her mağazadan en fazla 2 ürün gösterilir.
- Teklif bildirimleri kanal ve **sıklık sınırına** uyar (az: haftada 2, normal: günde 3, sık: günde 8).

## Gizlilik ve güvenlik

- **Şifre:** PBKDF2‑HMAC‑SHA256, 120.000 tur, 16 bayt rastgele tuz; yalnızca özet Keychain'de
  (`WhenUnlockedThisDeviceOnly`). Sabit süreli karşılaştırma; 5 hatalı denemede 30 sn kilit.
- **Veriler yalnızca cihazda** (SwiftData). Hesap silme her şeyi (Keychain dahil) kaldırır; JSON dışa aktarım
  KVKK/GDPR "verilerime erişim" hakkını karşılar.
- **Paylaşım seviyesi:** anonim (önerilen) seviyede ad ve alışveriş geçmişi hiç gönderilmez; sunucu da anonim
  oturumlarda kişisel alanları atar.
- **Görünmez mod:** tek anahtarla veri gönderimi ve bildirimler durur.
- **Kişiselleştirme açık rızayla:** davranışa göre kişiselleştirme varsayılan olarak kapalıdır; açılınca bile veriler
  cihazda kalır, "İlgi profilimi sıfırla" ile geçmiş sinyaller yok sayılır. Her teklifte "Neden bunu görüyorum?".
- **İzin geçmişi:** her izin/tercih değişikliği zaman damgasıyla eklenir, düzenlenemez.
- **Şeffaflık:** her bağlantıda vitrine hangi alanların gittiği kaydedilir ("Vitrinlere gönderilenler").
- **Sunucu:** girdi doğrulama (bilinmeyen etiketler atılır, metinler kırpılır, 64 KB gövde sınırı),
  ekranda kullanıcı metinleri yalnızca `textContent` ile basılır (XSS yok).

## Yakınlık: gerçek donanım ve demo

- v2'de iBeacon ve **konum izni kaldırıldı**. Gerçek yol, vitrin ekranının (Android TV ya da test için Mac) kendi
  Bluetooth yayınıdır; telefon yalnızca dinler (sonraki adım: Passby Link, plan dosyasında).
- iOS Simülatörü Bluetooth ve kamera desteklemez; bu yüzden **Demo yürüyüşü** caddede yürümeyi simüle eder,
  QR ekranı da vitrin kodu girişine düşer.
- Sanal deneme bu prototipte vitrindeki manken üzerinde simülasyondur; ARKit gövde takibi gelecek çalışmadır.

## Dil desteği

Türkçe (kaynak) + İngilizce. Uygulama iOS'un uygulama başı dil ayarını izler (Ayarlar → Passby → Dil).
Metinler `ios/Passby/Resources/Localizable.xcstrings`, izin açıklamaları `InfoPlist.xcstrings` içindedir.
Yeni metin eklendiğinde `ios/scripts/translations_en.json`'a çevirisi eklenip şu çalıştırılır:

```bash
python3 ios/scripts/build_strings.py
```

(Argüman olarak DerivedData'daki `Objects-normal/arm64` klasörü verilirse eksik çeviri kontrolü de yapar.)
Vitrin ekranı, bağlanan telefonun dilini otomatik kullanır.

## Testler

```bash
xcodebuild -project ios/Passby.xcodeproj -scheme Passby -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Swift Testing ile (18 test): şifre özetleme, e‑posta/şifre kuralları, anonim profilin kimlik içermemesi, satın
alınan ürünün önerilmemesi, katalog bütünlüğü, kupon kodu biçimi, çarkın doğru dilimde durması; **izin yokken
davranışın kullanılmaması**, denenen ürünün öne çıkması, sıfırlama ve 30 günlük pencere, mağaza başı sınır,
**bildirim sıklık sınırı** ve `passby://` bağlantı çözümü.

## Dosya haritası

```
shared/catalog.json                 ortak veri (mağaza, ürün, renk, stil, SVG kıyafetler, ödüller)
ios/Passby/App/                     giriş noktası, akış (RootView), sekmeler, oturum/hesap yönetimi
ios/Passby/DesignSystem/            renk paleti, tipografi, butonlar, bileşenler, logo
ios/Passby/Illustrations/           onboarding sahneleri, SVG çözücü, kıyafet ve manken çizimleri
ios/Passby/Data/                    SwiftData modelleri, katalog, Keychain/PBKDF2, örnek veri, dışa aktarım
ios/Passby/Services/                izinler, yakınlık, vitrin bağlantısı, öneri motoru, teklif akışı, passby:// bağlantıları
ios/Passby/Features/                ekranlar (Onboarding, Auth, Connection, Discover, LiveSession, Wallet, Profile, Style, Account)
ios/PassbyTests/                    birim testleri
ios/scripts/render_icon.swift       uygulama ikonunu ve açılış logosunu üretir
display/server.mjs                  vitrin sunucusu (HTTP + SSE + Bonjour)
display/public/                     vitrin ekranı (durum makinesi, çizimler, QR üretici, TR/EN metinler)
```

## Geliştirme notu: test hesabı

Geliştirme sırasında bu Mac'teki iPhone 17 simülatöründe şu test hesabı oluşturuldu (yalnızca o simülatörde
vardır): `demo@passby.test` / `vitrin2026`. Kendi hesabını kayıt ekranından oluşturabilirsin.
