# ProKamera

iPhone için doğal görünümlü kamera uygulaması (iOS 26+, iPhone 17 Pro Max hedeflendi).

## Önce telefonu kontrol et
Uygulamadan bağımsız olarak "berbat çekiyor" şikâyetinin sık sebepleri:
- Lens üzerinde parmak izi/yağ (puslu, parlayan fotoğraf). Mikrofiber bezle sil.
- Lens koruyucu cam veya kılıf kenarı (yansıma, yumuşaklık).
- **Ayarlar → Kamera → Fotoğrafik Stiller**: güçlü bir stil seçili olabilir.
- Yakın çekimde otomatik makroya geçiş (görüntü aniden değişir).

Lens temizken, gün ışığında 1× fotoğraflar hâlâ bulanıksa donanım arızası olabilir; Apple servisine göster.

## Modlar

| Mod | Ne yapar |
|---|---|
| **FOTO** + RAW | Bayer RAW (yaklaşık 12 MP) çeker, az keskinleştirmeyle geliştirir. Gün ışığında en doğal sonuç. |
| **FOTO**, RAW kapalı | Apple'ın işlemesiyle en yüksek çözünürlük + renk profili. **Loş ışıkta bunu kullan** (RAW karanlıkta grenli olur). |
| **+DNG** | Ham dosyayı da fotoğrafın yanına kaydeder. |
| **PORTRE** | Derinlik verisiyle arka plan bulanıklığı; derinlik yoksa (ör. 4×) özne ayırma. f değeri ayarlanır. |
| **SİNEMATİK** | Apple'ın sinematik video API'si, 30 fps. Dokun: özneyi takip et. Uzun bas: odağı sabitle. |
| **PRO** | Pozlama telafisi, elle ISO, enstantane, odak, beyaz ayarı. |

Renk profilleri (Doğal, Canon tarzı, Nikon tarzı, Lumix GX, G7X, Sinema, S/B) fotoğraf ve portreye
**çekimden sonra** uygulanır; vizör ham görüntüyü gösterir. Profiller yaklaşık ayarlardır, markaların
gerçek renk bilimi değildir. Videoya renk profili uygulanmaz.

Telefon sensörü büyük sensörlü bir makineye dönüşmez: optik alan derinliği ve karanlık performansı
fiziksel sınırdır. Uygulama aşırı işlenmiş görünümü azaltır.

Kamera Denetimi düğmesi ve ses tuşları deklanşör olarak çalışır. Dikey kilitli arayüzde telefonu yatay
tutarsan çekim yatay kaydedilir.

## Derleme ve kurulum (Windows)

1. GitHub'da yeni bir repo aç ve bu klasörü `main` dalına yükle.
2. **Actions → Build IPA** çalışır (ya da Codemagic'te bu repoyu ekle).
3. `ProKamera.ipa` dosyasını indir, Sideloadly ile telefona yükle.
4. iPhone: **Ayarlar → Genel → VPN ve Aygıt Yönetimi → Güven**.

Ücretsiz Apple ID ile uygulama 7 günde bir yeniden yüklenmeli. Ücretsiz hesapta aynı anda en fazla
3 yan yüklenmiş uygulama olabilir.
