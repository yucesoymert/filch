# Filch — macOS harcama takipçisi için ürün ve uygulama planı

**Durum:** Araştırma ve uygulama planı · **Tarih:** 1 Aralık 2026 · **Öncelik:** macOS, ardından iOS  
**Ürün adı:** Filch · **Varsayılan bölge:** Türkiye · **Raporlama para birimi:** TRY

> **Kararlar, 11 Aralık 2026** (aşağıdaki metinle çeliştiği yerde bunlar geçerlidir)
> - Filch MIT lisanslı açık kaynak; App Store dışında dağıtılır (Developer ID, notarization, GitHub Releases).
> - Bütün sürümler ücretsiz (28 Aralık). Ücretli sürüm yok: aşağıdaki **Filch Pro** iptal.
> - **Her zaman kendi Google istemcin.** Filch içinde OAuth istemcisi gelmez. Her kullanıcı kendi Google Cloud projesinde bir Masaüstü OAuth istemcisi oluşturur ve indirdiği JSON'u Filch'e bırakır ([kurulum rehberi](./gmail-setup.md)). Filch'in Google restricted scope doğrulamasına hiç ihtiyacı olmaz.
> - v0.1 SwiftPM ve bir derleme betiğiyle kurulur, Xcode projesi yok. App Sandbox içinde çalışır; otomatik güncelleme henüz yok.
> - Hedef görünüm: [`design/mocks/fis-warm-paper-vivid.png`](../design/mocks/fis-warm-paper-vivid.png). Mock'larda "Fiş" yazar; ürün adı Filch.

**Marka kimliği.** Filch, İngilizcede genellikle küçük bir şeyi gizlice aşırmak anlamına gelir. İsim, gündelik harcamaların cebindeki parayı fark ettirmeden eksiltmesine gönderme yapar. Maskeli fiş, harcamanın geride bıraktığı kanıttır. Ürün adı **Filch**, ücretli sürüm **Filch Pro**, önerilen mağaza başlığı **Filch — Receipt Tracker**. [Cambridge Dictionary](https://dictionary.cambridge.org/dictionary/english/filch)

**Onaylı uygulama simgesi.** Krem renkli fiş, aynı eksende hizalanmış gözleri ve ağzı, simetrik yan çentikleri ve eşit aralıklı zikzak kenarıyla maskeye de benzer. Kobalt zemin kare ve düz köşelidir. Köşe maskesini platform uygular. Ana dosya [düzenlenebilir SVG](../design/icons/receipt-mask-icon-square.svg), raster çıktı [1024 × 1024 PNG](../design/icons/receipt-mask-icon-square.png). macOS menü çubuğu için simgenin tek renkli şablon sürümü kullanılır.

## 1. Ürün kararı

Filch, e-postayla gelen ödeme kayıtlarını ve elle eklenen harcamaları yerel bir harcama defterinde birleştiren bir macOS uygulaması. Menü çubuğundaki fiş simgesine tıklanınca üstten kısa bir fiş açılır. Burada içinde bulunulan ayın toplamı, son işlemler, son tarama saati ve elle yenileme bulunur. Ayrı ayrıntı penceresi kategori grafiğini, düzenlenebilir işlem listesini ve aylık arşivi açar. Güncel görünüm PDF veya PNG olarak kaydedilebilir ve sistem paylaşım menüsünden gönderilebilir.

İlk sürüm tek kullanıcıyı ve isteğe bağlı bir Gmail hesabını destekler. Elle giriş ve yerel dekont ekleme bağımsız çalışır. SwiftUI ile yerel bir macOS uygulaması kurulur. Gmail ve TCMB dışında zorunlu ağ servisi bulunmaz. Yeni e-postalar uygulama açıkken kısa aralıklarla aktarılır. Gün sonu yakalama, uyku sonrası telafi ve elle yenileme aynı senkronizasyon yolunu kullanır. Uygulamanın kapalı olduğu sırada da anlık aktarım gerekirse ikinci aşamada Gmail push mimarisi değerlendirilir.

| Karar | İlk tercih | Yeniden değerlendirme koşulu |
|---|---|---|
| Uygulama tabanı | SwiftUI, Swift Concurrency, macOS 14+ ve ileride iOS 17+ | Desteklenecek cihaz listesi veya kullanılan SDK davranışı taban sürümü değiştirirse |
| Menü çubuğu | `MenuBarExtra`, `.window` stili, ayrı bir ayrıntı penceresi | Fişin açılış geometrisi, odak veya paylaşım düğmesi prototipte sorun çıkarırsa `NSStatusItem` ve `NSPopover` |
| Kalıcı veri | SwiftData, sürümlü şema, tek yazıcı; saf Swift işlem ve para hesapları | Tutarlılık ve göç testleri SwiftData ile sürdürülemiyorsa doğrudan SQLite değerlendirilir |
| Gmail | Doğrudan Gmail API, salt okunur, kullanıcının kendi OAuth istemcisiyle | Filch'e ait bir istemci istenirse yeniden değerlendirilir (restricted scope doğrulaması gerektirir) |
| Kur | TCMB günlük gösterge döviz satış kuru; işlem tarihine bağlı | İşlem anındaki piyasa kuru gerekirse ayrı veri sağlayıcı ve veri lisansı çalışması |
| Grafik | Swift Charts `SectorMark` ile ilk prototip, gerekirse özel SwiftUI `Shape` | Özel dilim uçları ve desenler aynı veri geometrisiyle okunaklı çizilemiyorsa Shape yaklaşımı |
| Dışa aktarma | SwiftUI çıktı şablonu, `ImageRenderer`, Core Graphics PDF, `ShareLink` | Uzun PNG boyut sınırını geçerse özet PNG ve ayrıntılı PDF |
| Dağıtım | Developer ID, notarization, GitHub Releases | Mac App Store (ve App Sandbox) ayrı değerlendirilir |

Apple'ın menü çubuğu tasarım kılavuzu basit menüleri öneriyor. SwiftUI belgeleri daha zengin içerik için pencere stilini sunuyor. Buradaki kullanımda işlem satırları, yenileme ve paylaşım aynı küçük yüzeyde bulunduğu için pencere stili prototipe değer. [MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra) · [Menü çubuğu tasarım kılavuzu](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)

## 2. İlk deneyim ve ekranlar

### Menü çubuğu ve fiş

- Minik, tek renk, şablon olarak çizilmiş fiş simgesi. Varsayılan olarak menü çubuğunda tutar yazmaz. Yenilenme veya hata durumu yalnızca panelde ve erişilebilir simge adında görünür. Menü çubuğu kalabalığında sabit metin alanı kaplamaz.
- 350–380 pt genişlikte panel. Ekranın kullanılabilir alanına göre yükseklik sınırlanır; son üç ila beş satırdan fazlası ayrıntı penceresinde görünür. Satırda kısa satıcı adı, gün veya saat ve sağda hizalı tutar.
- İçinde bulunulan ayı düz metin olarak göster, altına toplamı yerleştir. Sol altta son başarılı tarama, sağda **Yenile** bulunur. **Details** için nötr bir ikincil düğme ve uygulama içi **⇧⌘D** kısayolu kullan. Paylaşımı klavyeyle erişilebilir tut. Hesap ve ayarlar ayrı açılır.
- İlk bağlantıda tek eylem **Gmail’i bağla**. Uygulama incelenecek kapsamı ve tutulacak alanları izin ekranından önce açıklar. Varsayılan içe aktarma bu ay; tarih aralığı seçilebilir. Geçen ayı incelemek için bir önceki ay kolayca seçilir. Gerçek e-postalar dağıtılan uygulamaya veya test dosyalarına gömülmez.
- Panel hemen yerel veriyi yükler. Bağlantı kesilince son kayıtlar görünür ve yeniden bağlama düğmesi belirir. Hiç kayıt yok, henüz taranmadı, sorgu başarısız ve çevrimdışı durumları ayrı metinler kullanır. Yakın zamanda senkronize edilmişse menü çubuğunu açmak tekrar ağ isteği başlatmaz.

### Ayrıntı penceresi

- Tek detay penceresinde solda arşiv kenar çubuğu, sağda seçilen ayın grafiği, kategori listesi ve işlemleri yer alır. Dar pencerede kenar çubuğu kapanabilir. Geçmiş aylar kenar çubuğundan seçilir. Araç çubuğunda arama ve paylaşım, toplamın altında **TRY karşılığı** ve **Orijinal para birimi** bulunur.
- İşlem satırı seçilince tarih, orijinal tutar, TRY karşılığı, kullanılan kur ve kur günü, kaynak türü, kategori ve e-posta bağlantısı gösterilir. Kaynak e-posta normal Gmail arayüzünde açılır. Hesap seçimi ve link davranışı prototipte doğrulanır.
- Düzeltilebilen alanlar kategori, satıcı görüntü adı, işlem tarihi ve manuel kur veya TRY karşılığı. Düzenlenen değer ve e-postadan okunan değer ayrı saklanır. Tarih düzeltildiğinde yeni kur önerisi gösterilir; kullanıcı tarafından kilitlenmiş kur korunur. **İncelenecek** kuyruğu belirsiz tutarları, olası tekrarları ve eşleştirilememiş iadeleri toplar.
- Arama satıcı, kategori ve para birimini destekler. Filtrelenen grafiğin ve toplamın başlığı kapsamını belirtir. Ay değiştirme ve kategori seçimi birbirinden bağımsız görüş durumlarıdır.

### Aylık arşiv

- Yıl başına ay listesi. Dosya klasörü hissi için seçili ayda dış hat yerine yumuşak çıkıntılı bir sekme ve hafif kâğıt tonu. Aynı anda bir dosya öne gelir. Dar ekranda bu katmanlar sadeleşir.
- Ay satırı ay adını, işlem sayısını ve toplamı gösterir. Bilinen kur eksikleri kısa bir bilgiyle görünür. Klavye yön tuşlarıyla gezinme ve Enter ile açılma çalışır.
- Arşiv tamamlanan ayların canlı görünümlerini tutar. Geç gelen fiş işlem ayına işlenir. Daha önce dışa aktarılmış dosya bir anlık görüntüdür; yeni dışa aktarma güncel defteri yansıtır. Arşivdeki ayı düzenlemek ve yeniden paylaşmak mümkündür.

## 3. Görsel dil ve hareket

| Referans | Burada nasıl kullanılacak |
|---|---|
| 1 · Bilet biçimi | Belgenin dikey ritmi, tutar hizası, alt kenarda düşük genlikli bir yırtık çizgisi |
| 2 · Termal baskı | Panelin üstünden açılan kâğıt ve sabit dar çıkış ağzı |
| 3 · Harcama halkası | Merkezde toplam ve hemen yanında okunaklı kategori değerleri |
| 4 · Dilim bitişleri | İki renk sınırında uygulamaya özgü küçük lif izi |
| 5 · Dosya sekmeleri | Arşivde seçili ayı biraz öne taşıyan katmanlı kâğıt sırası |

**Malzeme ve tipografi.** Pencere, metin, klavye odağı ve arşiv seçimi macOS’un açık ve koyu görünümlerine uyum sağlayan sistem renklerini kullanır. Açıkta Warm Paper’ın krem fişi, koyuda nötr ve mat bir fiş yüzeyi kullanılır. Sistem yazı tipi, belirgin başlıklar ve hizalı rakamlar tercih edilir. Desteklenen sürümlerde Liquid Glass sistemin araç çubuğu ve kenar çubuğu kontrollerinde kullanılır. Fiş, grafik ve işlemler mat kalır.

**Grafik paleti.** Varsayılan **Canlı** palet mavi, mercan, bal sarısı ve turkuaz tonlarıyla başlar. Tonları açık ve koyu modda ayrı ayarla. **Ayarlar → Görünüm → Grafik renkleri → Canlı / Pastel** tercihini yerel sakla. Kategori-renk eşlemesini aylar, paletler ve çıktılar arasında tutarlı tut. Kategori etiketlerini ve erişilebilir odak durumunu koru.

**Halka grafiği.** Başlangıçta merkezde ayın net toplamı ve para birimi, yanda kategori adı, tutarı ve yüzdesi. Dilimler sabit kategori sırasıyla çizilir. Hover geçici vurgular, tıklama veya klavye seçimi sabitler; merkez tutarı buna göre değişir, Escape seçimi temizler. Kesin değerler listede bulunur. Küçük dilimlerde dekor kapalıdır. Özel çizimde iki komşu dilim aynı sınır yolunu paylaşır; maksimum 2–3 pt genlikli iki küçük lif çentiği sabit bir vektör şablonundan gelir. Çentik veri açısını değiştirmez. Çok dar dilimlerde düz sınır kullanılır. Doku her karede üretilmez ve renk tek ayırt etme aracı olmaz; kategori listesinde kısa ad ve gerekirse küçük nokta veya çizgi motifi de bulunur.

Halka pozitif brüt harcamaların payını gösterir. İadeler ayrı bir satırda ve net toplamda görünür. Örneğin 1.000 TL ödeme ve 200 TL iade, halkada 1.000 TL brüt dağılım ve merkezde **800 TL net** olarak belirtilir. Pozitif işlem yoksa boş halka yerine açıklayıcı durum görünür. TRY karşılığı eksik işlemler grafiğin TRY paydasından çıkarılır ve sayıları yazılır; orijinal para görünümünde tutarlar yer alır.

| Hareket | Hedef süre | Davranış |
|---|---:|---|
| Fiş açılışı | 240–300 ms | Panelin normal açılışından sonra sabit maskeden aşağı doğru açılan kâğıt. Metin ölçeklenmez. Sıfır sıçrama; panel yüksekliği sabit |
| Fiş kapanışı | 140–180 ms | Yön tersine döner, platform paneli anında kapatırsa animasyon bekletilmez |
| Yenileme sonucu | 120–180 ms | Yeni satırın kısa belirişi. Toplam doğrudan güncellenir ve eski odak korunur |
| Grafik seçimi | 140–180 ms | Opaklık ve hafif vurgu. Dilimlerin yeri, halkadaki ölçeği ve pencere boyutu sabit |
| Arşivden ay seçimi | 200–240 ms | Seçili dosya en fazla 8–12 pt öne gelir, ayrıntılar kısa geçişle değişir |
| Reduce Motion | 0–120 ms | Konum geçişleri yerine kısa opaklık değişimi veya anında geçiş |

Hareket ilk karede kullanıcı eylemine karşılık verir; veri gelmesini beklemez. İkinci tıklama veya Escape açılışı iptal edebilir. Sürekli film greni, ekran titreşimi, baskı sesi ve döngüsel animasyon kullanılmaz. SwiftUI maskesi ve `.smooth(duration:extraBounce:)` ile başlayın. Instruments ile panel hareketini 60 Hz ekranda inceleyin; tarama ve PDF render sırasında takılma olmaması bir prototip kapısı olsun. VoiceOver erişim sırası başlık → toplam → işlemler → eylemler. Dilim grafiğinin karşılığı okunabilir kategori listesi ve anlamlı grafik açıklamasıdır. [Apple Motion](https://developer.apple.com/design/human-interface-guidelines/motion) · [SwiftUI Animation](https://developer.apple.com/documentation/swiftui/animation) · [SectorMark](https://developer.apple.com/documentation/charts/sectormark) · [AXChartDescriptorRepresentable](https://developer.apple.com/documentation/swiftui/axchartdescriptorrepresentable) · [Erişilebilir görünüm seçenekleri](https://developer.apple.com/documentation/swiftui/accessible-appearance)

## 4. Gmail bağlantısı ve senkronizasyon

### Yetkilendirme

- Kullanıcı kendi Google Cloud projesini ve Masaüstü OAuth istemcisini getirir ([gmail-setup.md](./gmail-setup.md)); Filch istemci JSON'unu Keychain'de saklar. Mac için Google Desktop OAuth istemcisi, sistem tarayıcısı, loopback üzerinde rastgele yerel port, PKCE S256 ve tek kullanımlık `state`. Listener yalnızca loopback'e bağlanır, doğru callback veya süre sonrasında kapanır. Akış imzalı ve notarize edilmiş sürümde test edilir.
- `gmail.readonly` kullanılır; uygulama Gmail’de mesaj göndermeye, arşivlemeye veya etiket değiştirmeye yetki istemez. Kişiler erişimi istenmez. Google bu scope'u restricted sayar. İzin ekranında scope genişliği, uygulamanın fatura adaylarıyla sınırlı taraması ve yerel saklama anlaşılır biçimde anlatılır.
- Refresh token Keychain’de, erişim token’ı tercihen bellekte. Token eşzamanlı yenilemeleri tek görev altında birleştirilir. `invalid_grant` veya erişim iptalinde işlem durur ve yeniden bağla durumu gösterilir; eski veri kaybolmaz. **Bağlantıyı kes** ile yerel kimlik bilgisi kaldırılır, gerekli olduğunda Google yetkisi iptal edilir. İçe aktarılmış veriyi silme ayrı bir seçenek.
- Her kullanıcı kendi istemcisiyle kendi posta kutusunu okuduğu için Filch restricted scope incelemesine girmez. Google, Testing modundaki External istemcilere yedi günlük refresh token verir; bu yüzden kurulum rehberi Google'ın Personal modunu kullanır: yedi gün sınırı ve "doğrulanmamış uygulama" uyarısı yoktur, yalnızca istemciyi oluşturan hesap giriş yapabilir. [Personal mode](https://support.google.com/cloud/answer/15544987) · [Google Desktop OAuth](https://developers.google.com/identity/protocols/oauth2/native-app) · [OAuth token ömrü](https://developers.google.com/identity/protocols/oauth2#expiration) · [Gmail kapsamları](https://developers.google.com/workspace/gmail/api/auth/scopes) · [Restricted scope doğrulaması](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification) · [Google Workspace veri politikası](https://developers.google.com/workspace/workspace-api-user-data-developer-policy)

### Tarama davranışı

| Tetikleyici | Önerilen varsayılan | Beklenen davranış |
|---|---|---|
| İlk kurulum | Seçilen ay veya tarih aralığı | Hedefli Gmail sorgusu; adayları sayfalı işle ve bir özet sun |
| Menüden yenileme | Düğme ve uygulama içi ⌘R | Devam eden taramaya katıl veya hemen artımlı taramayı başlat |
| Düzenli tarama | Uygulama açıkken yaklaşık 10 dakika | Maliyeti düşük Gmail geçmişi sorgusu; istemci aralığı ayarlanabilir |
| Gün sonu | Varsayılan 22.30, Europe/Istanbul | Günlük yakalama görevi; uyku veya ağ kesilmesi durumunda ilk uygun anda telafi |
| Uyanma veya yeniden açılış | Son başarılı tarama eskidiyse | Bekleyen işleri ve önceki tarihe ait kur eksiklerini ele al |
| Sunucu push · sonraki aşama | Gmail watch → Pub/Sub | Bildirim taramayı tetikler; eksik bildirimler düzenli kontrolle telafi edilir |

Mac oturumu kapalıyken, cihaz uyurken veya uygulama sonlandırılmışken yerel tarama zamanında çalışmayabilir. İsteğe bağlı **Girişte aç** özelliği `SMAppService.mainApp` üzerinden sunulur. Uyanma AppKit bildirimiyle ele alınır. Tarama zamanını hesaplamak için `Calendar` ve ayarlanmış IANA zaman dilimi kullanılır; son başarılı çalışmanın zamanını ayrı kayıt tutar. Gmail saat ifadesindeki gün sınırı Türkiye için Unix saniyesine çevrilir. [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice) · [macOS uyanma bildirimi](https://developer.apple.com/documentation/appkit/nsworkspace/didwakenotification) · [Gmail arama ve saat dilimi](https://developers.google.com/workspace/gmail/api/guides/filtering)

**Senkronizasyon algoritması**

1. Her hesap için tek `SyncCoordinator` görevi. İlk içe aktarmadan hemen önce Gmail profilindeki tarihçe kimliği alınır. İlk tarama, kullanıcı seçimiyle sınırlı sorgudan `messages.list` sayfaları toplar ve adayları getirir. Ardından o başlangıç kimliğinden `history.list` çağrısı yaparak tarama sırasında gelen kayıtları yakalar.
2. Sonraki taramalar hesabın son kaydedilmiş `historyId` değerinden başlar. Kimliği sayısal ardışık sayaç gibi kullanmayın ve JavaScript sayı tipine aktarmayın. `messagesAdded` adayları ve kullanıcının eklediği fatura etiketi değişiklikleri işlenir. Spam, çöp ve giden iletiler atlanır. Arşivlenmiş gelen makbuzlar ve Updates kategorisi kapsama girer.
3. Önce başlık, gönderen ve etiketler üzerinden aday seçin. Bilinen işlem şablonu veya güçlü fatura sinyali varsa gövdeyi alın. Ek yalnızca tutar/tarih gibi gerekli bilgi başka yerde yoksa, tanınan MIME tipinde ve boyut sınırı içindeyse okunur. Yetersiz bilgi operatörün inceleme kuyruğuna gider.
4. Her işlenen mesajın sonucu ve kaynak kimliği kalıcı olarak yazılır. Cursor yalnızca bütün sayfalar kalıcı sonuçla tamamlanınca ilerler. Program yarıda kapanırsa aynı aralık yeniden oynatılır; benzersiz anahtarlar çift kaydı önler. İşleme sırasında erişilemeyen mesaj kalıcı bir yeniden deneme kuyruğuna kaydedilir veya cursor ilerlemez.
5. `history.list` 404 döndürdüğünde Google geçersiz geçmişten tam senkron önerir. Uygulama, kendi kapsamındaki belgeleri son doğrulanmış zaman işareti ile güvenlik örtüşmesinden bugüne kadar sayfalı yeniden sorgular. Başlangıç işareti yoksa kullanıcı tarafından seçilmiş içe aktarma kapsamına döner. Daha sonra yeni tarihçe kimliğinden tekrar yakalama yapılır.
6. Ağ, 429 ve geçici sunucu hatalarında sınırlı üstel gecikme, jitter ve varsa `Retry-After` kullanılır. Hesap geçişi veya bağlantı kesilmesi eski çalışmayı iptal eder; eski hesap yeni hesaba yazamaz. Senkronizasyon özeti eklenen, birleştirilen ve inceleme bekleyen sayıları gösterir. [Gmail senkronizasyon kılavuzu](https://developers.google.com/workspace/gmail/api/guides/sync) · [Geçmiş API](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.history/list) · [Mesaj listeleme](https://developers.google.com/workspace/gmail/api/guides/list-messages)

**Anlık aktarım kararı.** Google, kullanıcı cihazlarında polling yaklaşımını öneriyor. Mac kapalıyken aktarım istenirse Gmail `watch` ile Cloud Pub/Sub, doğrulanmış webhook ve kuyruk gerekir. Bildirim mesaj içeriğini taşımaz; Gmail geçmişi okunur. `watch` en geç yedi günde bir yenilenir; Google günlük yenileme öneriyor. Bildirimler gecikebilir veya düşebilir. Sunucu yapısına geçişin gerekçesi Mac kapalıyken çalışmak veya cihazlar arasında daha hızlı güncelleme gibi somut bir ihtiyaç olmalı. [Gmail push rehberi](https://developers.google.com/workspace/gmail/api/guides/push)

## 5. Belge ayrıştırma, tutarlılık ve kur

### Ayrıştırma ve eşleştirme

- Başlangıç şablonları **Apple, PayTR, Amazon Türkiye, Cloudflare ve Stripe formatındaki makbuzlar**. Gönderen ve belge yapısı birlikte değerlendirilir. Fatura, sipariş, başarılı ödeme, ödeme hatası, iade ve promosyon ayrı türler.
- MIME tercih sırası uygun düz metin → HTML'nin çevrimdışı metin ayrıştırması → ilgili PDF eki. Aynı mesajın HTML ve düz metin kopyaları tek belgedir. Uzaktaki görselleri ve takip piksellerini yüklemeyin. PDFKit ile metin çıkarımı; taranmış belge OCR’ı daha sonra Vision ile, yerel olarak ve inceleme kuyruğuna bağlı eklenebilir.
- Güvenilir başarılı ödeme otomatik deftere girer. Sipariş onayı tek başına **Bekliyor** olarak tutulur. Aynı siparişe ait ödeme makbuzu veya kullanıcının onayı ile kesinleşir. İptal, askıya alma, başarısız yenileme ve promosyonlar toplamın dışındadır. Fiyat ayrıştırmada brüt toplam ile vergi, ara toplam ve aylık plan fiyatını ayırın. Karışık faturada kalem toplamı kontrol edilir; tutarların farkı vergi veya kargo ise ayrı kalem gösterilir.
- Birincil tekilleştirme `(accountID, gmailMessageID)`. İşlem eşleştirme kademesi satıcı + işlem/sipariş/fatura ID’si ve belge türü. PayTR + satıcı faturası ancak güvenilir sipariş referansı veya doğrulanabilir başka ortak alanla birleşir. Yalnızca aynı satıcı, tarih ve tutar eşleşiyorsa inceleme önerilir. Aynı gün aynı fiyatlı uygulama içi alımlar farklı kimlikleri varsa ayrı kalır. Amazon siparişi birden çok gönderiye bölündüğünde sipariş toplamı üst kayda, gönderim tutarları ilişkili kanıta gider. İade ayrı, negatif işlem olarak kaydedilir ve mümkünse orijinale bağlanır.
- Kaynak önceliği ödeme makbuzu → ödenmiş fatura → sipariş kaydı. Finansal değerler tarih, kaynak ve ayrıştırıcı sürümüyle saklanır. Satıcı kuralından çıkarılan kategori kullanıcı düzeltmesinin üzerine yazmaz. Birleştirme geri alınabilir ve hangi e-postaların bağlı olduğu görüntülenebilir.

### İşlem günü kuru

**Önerilen varsayılan:** TCMB’nin işlem gününde yayımladığı gösterge **döviz satış** kuru. Bu referans TRY karşılığıdır. Banka makbuzunda fiilen tahsil edilen TRY açık biçimde varsa o değer rapor toplamında önceliklidir; orijinal para, referans değer ve fiili değer ayrı tutulur. İşlem tarihi önceliği doğrulanmış ödeme tarihi → belge tarihi → Gmail iç zaman damgası. Zaman damgasından türetilen tarih, düşük kesinlikli olarak işaretlenir. Dönüşüm İstanbul’a göre belirlenen işlem günü ile yapılır.

| Durum | Kullanılacak kural | Arayüz |
|---|---|---|
| TRY | Dönüşüm uygulanmaz | Orijinal tutar |
| Yabancı para, ilgili günün verisi var | İşlem günü TCMB döviz satış kuru | Orijinal tutar, TRY karşılığı ve kur tarihi |
| Bugün henüz kur yayımlanmadı | Geçici son bilinen değer veya kur bekliyor. Aynı gün kur yayımlanınca otomatik kesinleştir | **Geçici kur** |
| Tatil, hafta sonu veya yarım gün | Önceki yayımlanmış iş gününün kuru | **Önceki iş günü kuru** ve tarih |
| Ağ/veri kaynağı hatası | Satın alımı yine kaydet, oranı sonra tamamla. Kesinleşmiş eski veriyi yeniden yazma | **Kur bekleniyor** |
| Bankadan fiili TRY veya manuel değer | Kullanıcının onayladığı değer öncelikli | **Banka tutarı** veya **Manuel kur** |
| İade | İade gününün kuru veya mevcutsa fiili TRY iadesi | Kaynak alış ve iade farklı kurdaysa iki kayıt da görünür |

Oran `TRY / 1 birim döviz` olarak normalize edilir. TCMB kaydında kur birimi 100 ise örneğin 100 birim için verilen oran 100’e bölünür. Tutar ve oran `Decimal` ile işlenir. Orijinal tutar ISO 4217 ve küçük birim ölçeğiyle tutulur; TRY karşılığı işlem başına kuruşa yuvarlanır, toplam saklanan kuruşlardan hesaplanır. Yuvarlama ilkesi açıkça sabitlenir ve test edilir. Float yalnızca çizim açıları için. Aynı kaynak ve gün için kur önbelleği kullanılır, günlük oran sabitlenince yeni taramada sessizce değişmez. Kur veri modeli efektif tarih, istenen tarih, tip, oran, kaynak, alınma zamanı ve geçicilik durumunu taşır.

TCMB iş günleri saat 15.30’da gösterge kuru yayımladığını ve tatil/hafta sonu/yarım günlerde kur belirlemediğini belgeliyor. Birincil entegrasyon adayı **TCMB tarihli gösterge verisi**. Resmi XML adresi araştırmada zaman aşımına uğradı; güncel ve arşiv uç noktaları, yayın gecikmesi, 100 birim normalizasyonu, boş satış alanları ve kullanım şartları ilk teknik denemede doğrulanacak. EVDS, erişim ve ilgili serinin tarih anlamı doğrulandıktan sonra alternatif. Kaynaklar arasında tarih etiketlerinin aynı anlama geldiği varsayılmamalı; TCMB SSS, EVDS’deki ilgili piyasa verileri için önceki iş günü farkını açıklıyor. Bir sağlayıcı geçmiş tarihe veri veremiyorsa başka bir günün kurunu bugüne aitmiş gibi göstermeyin. [TCMB gösterge kurları](https://www.tcmb.gov.tr/wps/wcm/connect/TR/TCMB%20TR/Main%20Menu/Temel%20Faaliyetler/Doviz%20Efektif/Doviz%20ve%20Efektif%20Piyasalari/Gosterge%20Niteligindeki%20Kurlar) · [TCMB SSS](https://www.tcmb.gov.tr/wps/wcm/connect/bab69efb-d66c-45b5-91c6-1533886acd6e/GenelAg-SSS.pdf?CACHEID=ROOTWORKSPACE-bab69efb-d66c-45b5-91c6-1533886acd6e&attachment=true#page=20) · [EVDS kullanım kılavuzu](https://evds3.tcmb.gov.tr/igmevdsms-dis/documents/showDocument?docId=3#page=1)

## 6. Uygulama mimarisi

| Birim | Sorumluluk |
|---|---|
| MacApp | Menü çubuğu, pencere ve odak yönetimi, ayarlar, girişte açma, uyanma sinyali |
| LedgerCore | Saf Swift para, yerel gün, durum geçişleri, kategori ve toplama kuralları |
| GmailImport | OAuth, URLSession istemcisi, artımlı senkron, MIME ve belge ayrıştırma |
| ExchangeRates | Tarih bazlı `RateProvider`, TCMB adaptörü, kur önbelleği ve geçici oran çözümleme |
| LedgerStore | SwiftData şema sürümleri, tek yazıcı, işlem ve cursor kayıtları, taşınabilir sorgular |
| ReceiptsUI | Fiş görünümü, grafik, harcama listesi, arşiv ve export şablonları |
| iOSApp · sonraki aşama | iOS gezinmesi, yetkilendirme adaptörü, paylaşım ve arka plan tetikleyicileri |

Temel kayıtlar `ConnectedAccount`, `MailSource`, `LedgerEntry`, `LineItem`, `RateSnapshot`, `SyncState` ve `UserEdit`. Bir işlem birden çok kaynak belgesiyle, bir kaynak belgesi gerekiyorsa birden çok kalemle ilişkilenebilir. Kalıcı kayıtlar UI modellerinden ayrılır. İçe aktarım ve dosya işlemleri ana iş parçacığını kilitlemez; SwiftUI gözlemleri ve `ImageRenderer` onun gerektirdiği actor üzerinde çalışır. Uygulama farklı window’larda güncel ve aynı defteri görür. Şema V1’den itibaren sürümlenir ve göç testi eklenir. [SwiftData SchemaMigrationPlan](https://developer.apple.com/documentation/swiftdata/schemamigrationplan)

Kaynak belge kimliği, tarih, satıcı, tutar, kategori ve gerekli kanıt alanları uygulama konteynerinde tutulur. Tam ileti gövdesi ve ekler varsayılan olarak işlendikten sonra bırakılır; e-postaya geri gitmek için kimlik saklanır. Loglar konu, adres, kart bilgisi, tutar ve token içermez. Harici LLM, sürüm 1’de bağımlılık değildir. Entegrasyon testleri sentetik veya geri döndürülemez biçimde anonimleştirilmiş şablonlarla yürütülür. App Sandbox ileride benimsenirse HTTPS istemcisi, OAuth loopback listener ve kullanıcının seçtiği dosyaya yazma yetkisi test edilir. Dağıtım imzalı ve notarize edilmiş yapıda doğrulanır. [macOS App Sandbox](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox) · [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## 7. PDF, PNG ve paylaşım

- **Paylaş** güncel günün, ayın veya açık işlemin değişmez bir görüntüsünü üretir. Kapsam, para birimi ve gizlilik önizlemede gösterilir. Kullanıcı seçimiyle sistem paylaşım paneli açılır; dosya otomatik gönderilmez.
- **PNG:** Dikey fiş, açık kâğıt zemini, sabit tipografi ve yaklaşık 2× piksel ölçeği. Güncel fiş veya ayın özeti için. Çok uzun ayrıntı listesi için uygulama çok sayfalı PDF önerir. Bitmap için bellek sınırı belirleyin ve başarısız olursa kullanıcıya tekrar deneme verin.
- **PDF:** Ayrıntılı rapor A4 portre, sayfa numarası ve tekrar eden tablo başlığı. Kırılma işlemler arasında olur. Özet fiş tek sayfa çıkabilir. `ImageRenderer` üzerinden Core Graphics PDF context ile SwiftUI metin ve şekilleri çizilir; seçilebilir metin, Türkçe karakterler ve sağa hizalı kolonlar prototipte denetlenir.
- Önizlemenin varsayılan çıktısında e-posta adresi, kart son hanesi, fatura numarası, kaynak mesaj bağlantısı ve adres bulunmaz. Gerekli bilgileri kullanıcı seçebilsin. Geçici dosya paylaşım tamamlanana kadar kullanılabilir kalır, sonraki açılışta süresi dolmuş dosyalar temizlenir. Dışa aktarma adı `Filch-2026-11.pdf` gibi kişisel bilgi içermez.
- macOS’ta `fileExporter` veya `NSSavePanel`, paylaşım için `ShareLink` ve gerekirse AppKit paylaşım seçicisi. Sistem paylaşım yüzeyi menü panelini erken kapatırsa önizleme ve paylaşım eylemi ayrıntı penceresine taşınır. [ImageRenderer](https://developer.apple.com/documentation/swiftui/imagerenderer) · [ShareLink](https://developer.apple.com/documentation/swiftui/sharelink) · [FileRepresentation](https://developer.apple.com/documentation/coretransferable/filerepresentation)

## 8. iOS’a geçiş

iOS’ta giriş yüzeyi **Özet**, devamı **Hareketler** ve **Arşiv**. Fiş, ekranın tepesindeki özetten kısa bir açılışla görünür. Grafik, kategori listesi, veri ve çıktı şablonları paylaşılır. iOS’a özgü katman dokunma hedefleri, Dynamic Type, sistem paylaşım ekranı ve Google’ın iOS istemci akışını karşılar. Mac’in loopback akışı iOS’a taşınmaz. İlk iOS sürümü uygulama açılışı ve elle yenilemeye dayanır. `BGAppRefreshTask` uygun olduğunda ek tarama yapabilir; `earliestBeginDate` belirli saatte başlama garantisi vermez.

Mac ve iPhone ilk etapta aynı Gmail hesabını bağımsız okuyabilir. Kullanıcı düzeltmelerini ortaklaştırmak ayrı bir ürün kararıdır. iCloud veya ayrı bir backend düşünülürse önce hangi alanların Gmail’den türediği, Google veri politikası, veri silme ve silme çakışmaları, cihazlar arası birleştirme ile çevrimdışı durumlar doğrulanır. Paylaşılan Swift paketleri bu kararı şu anda gerektirmez. [Google yerel OAuth](https://developers.google.com/identity/protocols/oauth2/native-app) · [Apple arka plan görev zamanlaması](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate)

## 9. Elle giriş ve Pro dekont taraması

| İşlem | Temel sürüm | Pro |
|---|---|---|
| **Harcama ekle** | Harcama veya iade elle kaydedilir. Çevrimdışı ve Gmail bağlantısı olmadan çalışır | Aynı |
| **Dekont ekle** | Yeni veya mevcut işleme PDF ya da görsel iliştirilir. Dosya cihazda kalır | Aynı |
| **AI ile tara** | | Seçilen dekont Claude Haiku ile okunur. Alanlar otomatik doldurulur ve kısa bir kontrolden sonra işlem kaydedilir. Doğruluk kanıtlanınca isteğe bağlı otomatik kayıt eklenebilir |

### Elle giriş ve dekont ekleme

- Menü çubuğundaki fişin eylemlerine ve ayrıntı penceresinin araç çubuğuna **Harcama ekle** koy. Uygulama içi **⌘N** aynı kısa formu açsın. iOS’ta sistem ekleme düğmesi kullanılır. Klavye akışı tutardan başlar ve satıcı, kategori, tarih ve Kaydet ile devam eder.
- Tarih rapor saat diliminde bugün, para birimi TRY olarak başlasın. Harcamada pozitif tutar, para birimi ve tarih zorunlu. **İade** ayrı işlem türü, pozitif tutarla girilir ve raporda eksi işlenir. Satıcı, kategori, not ve dekont isteğe bağlı. Kategorisiz kayıtlar **Kategorisiz** görünür. İşlem kendi ayına eklenir ve Gmail kayıtlarıyla aynı kur hesaplamasını kullanır.
- Mac’te dosya seçici ve sürükle-bırak ile PDF, PNG ve JPEG kabul et. Seçilen dosyayı yerel uygulama konteynerine kopyala. Dosya türü ve boyutunu doğrula, orijinali önizlemeden ayrı yönet ve bağlantısı kalmayan dosyaları temizle. Dekont sonradan iliştirilebilir veya işlemden ayrı kaldırılabilir. İleride iOS paylaşım menüsünden de dekont alınabilir.
- Kaynak olarak **Elle giriş** veya **Dekont taraması** göster. Olası tekrarları mevcut Gmail ve elle girilmiş kayıtlarla dekont/işlem referansı, tarih, para birimi ve tutar üzerinden karşılaştır. Belirsiz eşleşmede mevcut işleme ekleme seçeneği sun. Aynı tutardaki farklı harcamalar ayrı kalır. Aynı dosyanın yeniden taranması veya bir görevin yeniden denenmesi çift işlem oluşturmamalı.
- Tutarları yerel ondalık biçimine göre doğrula. AI adımı iptal edilirse veya ağ hatası yaşanırsa taslağı koru. Eşzamanlı Gmail taraması kullanıcı düzenlemesini ezmemeli. Pro sona erse bile elle giriş, yerel dekont iliştirme ve önceki kayıtlar kullanılabilir.

### Pro akışı ve işlem başı maliyet

1. **Dosyayı seç ve önizle.** Bir görsel veya PDF seçilir. **AI ile tara** işleminin seçilen belgeyi veya görünür kesitini Anthropic’e göndereceği açıkça gösterilir. Bu akış Gmail taramasından ayrı çalışır. İlk sürümde bir taramada bir dekont ve makul sayfa/boyut sınırı uygula. Gerekli alanları koruyarak kırpma veya maskeleme seçeneği sun.
2. **Alanları çıkar.** Anthropic Messages API’de sabitlenmiş Claude Haiku sürümü kullan. İlk aday Haiku 4.5. Satıcı/alıcı, işlem tarihi, tutar, ISO 4217 para birimi, işlem türü ve varsa referans şemalı çıktı olarak döner. Eksik alanlar boş kalır. Belge metni veri olarak işlenir. Model araç veya bağlantı açmadan yalnızca izinli alanları çıkarır.
3. **Doğrula ve kaydet.** Tutar, tarih ve para birimini yerel olarak doğrula. Şemaya uyan bir çıktı yine yanlış değer içerebilir. Belirsiz alanları işaretle, kanıtı formun yanında göster ve ortak tekrar kontrolünü uygula. İlk Pro sürümünde **Harcamayı kaydet** onayı kullan. İsteğe bağlı otomatik kayıt, ölçülmüş doğruluk, gerekli alanların dolu olması, tutarlı kanıt ve çözülmemiş tekrar veya para birimi/kur belirsizliği kalmaması koşuluyla açılır. Diğer kayıtlar incelemeye gider. Otomatik kayıtlarda geri al sunulur.
4. **Yetkiyi ve kullanımı ölç.** Küçük bir Pro sunucusu üyeliği doğrular ve Anthropic API anahtarını sunucu tarafında tutar. Anahtar uygulamayla dağıtılmaz. Başarılı ve faturalandırılan denemelerde giriş/çıkış token kullanımını ölç. Hesaba bağlı görev anahtarı ile tekrar çağrıları birleştir, yeniden denemeyi sınırla ve kullanıcı kotasıyla toplam maliyet tavanı uygula. Kota bitmeden bilgi göster. Yükleme başarısızsa veya kota biterse elle giriş çalışmaya devam eder.
5. **Fiyatı ölçümden sonra belirle.** Görsel ve PDF örneklerini boyutlarına göre ayrı ölç. Yayınlanan token fiyatlarıyla model maliyetini, ardından yeniden deneme, sunucu ve ödeme maliyetini hesapla. Dahil tarama kotası ve abonelik fiyatını işlenen dekont başına medyan ve 95. yüzdelik maliyet üzerinden belirle. Model sürümü, kota ve fiyat ayarlanabilir kalır. Bu aşamada abonelik fiyatı belirlenmedi.
6. **Belgeyi mümkün olduğunca az sakla.** Belge içeriğini, çıkarılan ayrıntıları ve dosya adlarını istek kayıtlarına yazma. Geçici yüklemeleri işlem bittiğinde temizle. Seçilen Anthropic uç noktası ve hesabın saklama şartlarını kontrol edip gönderim öncesinde göster. İlk akışta Files API kullanma. Yerel dekontun saklanması kullanıcının kontrolünde kalır. [Claude Haiku 4.5 ve API ücretleri](https://platform.claude.com/docs/en/models/haiku-4-5/overview) · [PDF desteği](https://platform.claude.com/docs/en/build-with-claude/pdf-support) · [Yapılandırılmış çıktı sürüm notları](https://platform.claude.com/docs/en/release-notes/overview) · [Anthropic API veri saklama](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)

## 10. Teslim sırası ve kabul ölçütleri

| Aşama | Uygulanacak iş | Çıkış koşulu |
|---|---|---|
| 0 · Teknik denemeler | İmzalı uygulamada Gmail OAuth + geri dönüş; tek test mailini okuma; TCMB güncel/arşiv örneği; menü paneli, çok ekran ve PDF/PNG denemesi | Her risk için çalışan örnek veya seçilmiş yedek yaklaşım |
| 1 · Dikey dilim | Apple makbuzu → tekilleştirme → kur → yerel defter → menü fişi → PDF | Aynı e-posta iki kere tarandığında tek işlem; aynı gün iki farklı sipariş ayrı; kaynak ve TRY hesabı denetlenebilir |
| 2 · Otomasyon ve doğruluk | Elle giriş ve yerel dekont ekleme, ek satıcılar, gün sonu, artımlı imleç, 404 kurtarma, tekrar/iadeler, inceleme kuyruğu, kullanıcı düzenlemeleri | Çevrimdışı, uyku ve yeniden başlatma testlerinde eksik ya da çift kayıt oluşmuyor |
| 3 · Arayüz ve kişisel beta | Ayrıntı halkası, desen, arşiv, paylaşım, VoiceOver, Reduce Motion, koyu mod | Günlük iş akışı klavye ile bitirilebiliyor; örnek 1 sayfalı ve çok sayfalı çıktı doğru |
| 3b · Pro dekont taraması | Haiku ile ayrıştırma, inceleme, üyelik denetimi, kota ve dekont başına maliyet ölçümü | Bir yükleme en fazla bir işlem üretir. Belirsiz alanlar düzenlenebilir. Elle giriş Pro olmadan çalışır |
| 4 · iOS | Paylaşılan model ve ekranlar, ayrı OAuth akışı, uygulama açılışı ve elle yenileme | Aynı örnek defter iki platformda aynı kur ve toplamı üretiyor |
| 5 · İsteğe bağlı genişleme | Herkese açık dağıtım, Gmail push, cihazlar arası düzeltme senkronu | İzinli kullanım ve dağıtım koşulları doğrulanmış; push kesildiğinde polling ile toparlanma çalışıyor |

**Test matrisi**

- **Para:** `₺1.007,98`, `$43.21`, ücretsiz fatura, USD ile TRY aynı belgede, 100 birimlik döviz kuru, vergi ve kargo, kısmi iade, eski tarihli geç gelen kayıt, gece yarısı, tatil ve yayımlanmamış kur.
- **Senkron:** İki kez içe aktarma, farklı kanıtlardan aynı satın alma, aynı fiyatlı farklı işlem, 404, 429, kısmi ağ hatası, token iptali, yazım sırasında kapanma, hesap değişimi, uyanma ve saat dilimi değişimi.
- **Arayüz:** Açık/koyu mod, kontrast, VoiceOver, yalnız klavye, Reduce Motion, çentikli ekran, farklı monitör konumları, büyük tutarlar, uzun satıcı adları, uzun ve boş aylar.
- **Dekont girişi:** Çevrimdışı kayıt ve dosya ekleme, tekrar dosya, Gmail eşleşmesi, geçersiz tutar, iptal edilen yükleme, Pro bitişi, maskelenmiş görsel, belirsiz para birimi ve kota bitişi.
- **Çıktı:** PNG ölçeği, paylaşım iptali, uzun PDF’de tekrar başlık, Türkçe karakterler, varsayılan gizli alanların dosyaya girmemesi, kaynakları silinen eski ayın açılması.
- **Performans hedefi:** Yerel veriyle panel ilk görünümü 60 Hz ekranda 150 ms altında ölçmeyi hedefle; ilk içe aktarma, açılış animasyonunu etkilemesin. 24 aylık örnek veriyle arşiv ve aramayı, Mac uyandıktan sonraki ilk senkronu ve uzun PDF belleğini ölç.

**Öncelikli üç teknik deneme.** İlk olarak Gmail OAuth yetkisini imzalı Mac yapıda test et. Ardından TCMB kaydında belirtilen gün ile uygulamanın rapor gününün eşleşmesini kanıtla. Son olarak panelin açılış ve paylaşım davranışını çok ekranlı Mac’te dene. Bu üç bulgu macOS MVP’nin veri ve arayüz seçimlerini kesinleştirecek.
