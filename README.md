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
| **FOTO** | Apple'ın işlemesiyle en yüksek çözünürlük + renk profili (varsayılan). |
| **FOTO** + RAW | Bayer RAW (yaklaşık 12 MP). İsteğe bağlı; gün ışığı için. |
| **+DNG** | Ham dosyayı da fotoğrafın yanına kaydeder. |
| **PORTRE** | Yapay zekâ ile özneyi ayırıp arka planı bulanıklaştırır. f değeri ayarlanır. |
| **SİNEMATİK** | 1080p, 24 kare/sn video; bulanık arka plan ve renk profili kayda işlenir. |
| **PRO** | Pozlama telafisi, elle ISO, enstantane, odak, beyaz ayarı; orijinali de kaydetme. |
| **Filtre** | 24 renk profili. |
| **Efekt** | Sis filtresi, Rüya, Işık sızıntısı, Minyatür, Retro lens, Tarih damgası, Sinema bandı. |
| **Ayar** | Efekt gücü, netlik, detay, kumlanma silme, pozlama, kontrast, doygunluk, sıcaklık, ışık/gölge, gren, köşe karartma. |
| **Derinlik** | FOTO'da da arka plan bulanıklığı, diyafram, arka plan karartma, yumuşak ya da mercek tipi bulanıklık. |
| **Preset** | Otomatik (sahneyi tanır), 11 hazır ayar, kendi ayarını kaydetme. |
| Üst çubuk | Flaş, zamanlayıcı (3/10 sn), seçili preset, en-boy oranı, ayarlar (dişli). |
| Ayarlar (dişli) | En net kareyi seçme (3 çekim), ızgara, RAW, orijinali saklama, elle kontroller. |
| İnceleme | İki parmakla yakınlaştırma; basılı tutarak efektsiz orijinalle karşılaştırma. |
| **Stüdyo** | Alt çubuktaki sarı düğme. Galeriden fotoğraf seçip aşağıdaki üç araçla çalışır. |
| Stüdyo → **Stillendir** | Farklı makinelerden gelen fotoğrafları aynı stile getirir: önce beyaz ayarı ve pozlama eşitlenir, sonra aynı ton/renk/gren/derinlik uygulanır. 21 hazır stil: Nikon Z, Canon EOS, Lumix GX7, Canon G7X, Sony α7, Leica M, Fuji X100, Velvia 50, Portra 400, CineStill 800T, Ricoh GR III, Hasselblad, Polaroid, Contax T2, Pro 400H, ARRI Sinema, Altın Saat, Ilford HP5, Kara Film, Pastel Rüya, Soluk Aksiyon. Stil gücü, eşitleme ve derinlik ayarlanır; basılı tutunca öncesi görünür. |
| Stüdyo → **Dump** | Kaydırmalı panorama dump: fotoğraflar slayt sınırlarından taşar, kaydırınca tek parça akar. 7 düzen (Akış, Dağınık, Bantlı, Kahraman, Film Şeridi, Mozaik, Merdiven), Karıştır, 11 zemin (slaytlara yayılan geçişler dahil), 1–10 slayt, 4:5 / 1:1 / 9:16. Öğeyi sürükle, iki parmakla büyüt/döndür; çerçeve, kırpım, yazı ekle. Bütün fotoğraflara tek stil uygulanabilir. |
| Stüdyo → **Karusel** | Kapak, içerik ve kapanış slaytlı temalı karusel. 6 tema (Editoryal, Minimal, Dergi, Film, Defter, Cesur), başlık/alt başlık, sayfa numaraları, düzenlenebilir yazılar. Slaytlar 1080 piksel genişlikte, sırayla Fotoğraflar'a kaydedilir. |

Renk profili ve arka plan bulanıklığı vizörde canlı görünür; fotoğrafa ve videoya aynen işlenir.
Profiller yaklaşık ayarlardır, markaların gerçek renk bilimi değildir.

Sinematik mod Apple'ın Sinematik modu değildir: odak sonradan değiştirilemez ve özne kenarları
(saç, parmak) yer yer hatalı ayrılabilir.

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
