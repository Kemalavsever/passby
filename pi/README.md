# Zero 2 W ile kablosuz Passby vitrini

Pi, vitrin sunucusunu çalıştırır ve Bluetooth LE ile mağaza kimliğini ve yerel ağ adresini yayınlar. iPhone yakınlığı Bluetooth ile doğrular. Uygulamanın seçili paylaşım düzeyine göre hazırladığı profil Wi-Fi üzerinden Pi'ye gider. Televizyon vitrin sayfasını kendi tarayıcısında açar.

## Ekransız kurulum

1. Raspberry Pi Imager ile microSD karta **Raspberry Pi OS Lite** yaz. Özelleştirmede cihaz adını **passby**, kullanıcı adını, parolayı, **2,4 GHz Wi-Fi** bilgilerini ayarla ve SSH'yi etkinleştir. Kartı Pi'ye takıp PWR IN girişinden güç ver.
2. Mac, iPhone ve TV'yi Pi'ye erişebilen aynı yerel ağa bağla. Cihazları birbirinden ayıran misafir ağları bu kurulum için uygun değildir. Aşağıdaki komutlarda KULLANICI yerine Imager'da seçtiğin adı yaz.
3. Mac'te bu **değiştirilmiş passby klasöründe** aşağıdaki komutları çalıştır. Pi için gereken üç klasörü aktarır.

```sh
ssh KULLANICI@passby.local 'mkdir -p ~/passby'
scp -r display shared pi KULLANICI@passby.local:passby/
ssh KULLANICI@passby.local
```

4. Pi'deki SSH oturumunda bağımlılıkları kur ve sunucuyu başlat.

```sh
sudo apt update
sudo apt install nodejs bluez python3-dbus-next
sudo systemctl enable --now bluetooth
sudo rfkill unblock bluetooth
bluetoothctl power on
cd ~/passby
node display/server.mjs
```

5. Mac'ten ikinci bir SSH oturumu aç ve Pi'de yayıncıyı başlat. Sunucu ile yayıncı çalışırken iki oturumu da açık tut.

```sh
cd ~/passby
/usr/bin/python3 pi/beacon.py --store kavak
```

### Açılışta otomatik başlatma

İlk denemeden sonra Pi'nin yeniden başlaması durumunda iki SSH oturumuna gerek kalmaması için servis dosyalarını kur:

```sh
sudo install -m 644 ~/passby/pi/passby-display.service ~/passby/pi/passby-beacon.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now passby-display.service passby-beacon.service
systemctl is-active passby-display.service passby-beacon.service
```

Bu servis dosyaları `vitrin` kullanıcısını ve `/home/vitrin/passby` yolunu kullanır. Farklı kullanıcı adı seçtiysen dosyalardaki `User`, `WorkingDirectory` ve `ExecStart` yollarını önce değiştir. Günlükleri `journalctl -u passby-display.service -u passby-beacon.service -f` ile izle.

6. Yayıncının yazdığı **TV adresini** televizyonun tarayıcısında aç. Örneğin `http://192.168.1.42:8787/?store=kavak&view=tv`. Bu adresi önce Mac'te açarak ağı ve arayüzü ayrı ayrı kontrol edebilirsin. TV'de modern JavaScript modülleri ve EventSource desteği gerekir. TV'nin tarayıcısı uygun değilse sayfayı Mac'te açıp Mac'i TV'nin desteklediği ekran yansıtma yöntemiyle bağlayabilirsin. Pi'nin adresi değişirse Bluetooth yayıncısını yeniden başlat.

## İlk eşleşme ve tekrar yaklaşma

Mac'te bu kopyadaki `ios/Passby.xcodeproj` projesini Xcode ile aç, Signing & Capabilities altında kendi Team seçimini yap ve uygulamayı fiziksel iPhone'a yükle. Telefonun Bluetooth ve yerel ağ izinlerini ver. Uygulamada paylaşmak istediğin profil düzeyini seç. Profil → Sunum altında Demo yürüyüşü kapalı olsun.

Pi'nin yanında **Bu vitrine yaklaşınca profilimi otomatik paylaş** seçeneğine dokun. Seçim bu hesaba ve telefondaki bu Bluetooth cihaz kimliğine kaydedilir. Uygulama ön planda ve görünmez mod kapalıyken yaklaşma oturumu başlatır. İlk denemede TV'de karşılama ve önerileri, iPhone'da **Bluetooth ile doğrulandı** durumunu kontrol et. Oturumu bitirip uzaklaş, yakınlık göstergesi temizlenince tekrar yaklaş. Sunum ayarından otomatik paylaşımı kapatabilirsin.

TV'de bekleme ekranı açık kalıyorsa iPhone tarayıcısından Pi'nin IP adresinde `/api/health` yolunu açarak Wi-Fi erişimini kontrol et. Sunum ekranında yayın görülemiyorsa Pi'de `bluetoothctl show` ile Powered durumunu kontrol et. Yerel HTTP kurulumunu güvendiğin bir demo ağında çalıştır. Canlı kamera kareleri bu ağda HTTP üzerinden taşınır.

## iPhone ön kamerasıyla Canlı Ayna

Güncel sunucuyu ve iPhone uygulamasını birlikte kullan. Vitrin sunucusunun başlangıçta yazdırdığı altı haneli TV kodunu al. TV sayfasını yenile, iPhone’da vitrin oturumu aç ve Canlı Ayna kartındaki “Ön kamerayı aç, üzerimde gör” düğmesine dokun. Kamera iznini ver ve telefonu dik tut. TV’de çıkan kutuya kodu yazıp Eşleştir’i seç. Kod aynı sekmede sunucu yeniden başlayana kadar geçerlidir.

Aynayı kapatınca veya uygulama arka plana geçince aktarım durur. Pi son kareyi en fazla iki saniye bellekte tutar. Fotoğrafımı çek seçeneği ayrıca oluşan fotoğrafı oturum süresince bellekte tutar. Kıyafet bindirmesi için önceden hazırlanmış kıyafet dosyaları ve tarayıcıda çalışan poz modeli gerekir. Pi üzerinde Mac’e özel kıyafet hazırlama işlemi çalışmaz.
