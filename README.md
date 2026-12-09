# Whose-Turn (Sıra Kimde?)

Ortak görevleri adil ve sırayla takip etmenin kolay yolu olan Flutter uygulaması.

## Özellikler
- **Görev Yönetimi:** Ev veya grup görevlerini ekleme, sırayı takip etme ve tamamlama.
- **Ekip Yönetimi:** Ekip üyelerini ekleme ve yönetme.
- **Geçmiş:** Tamamlanan görev geçmişini zaman damgasıyla görüntüleme.
- **Cross-Platform:** Android, Web ve Windows desteği.

## Firebase grup kurulumu

Grup ve davet özellikleri Cloud Firestore kullanır. Firebase Console'da projeniz için **Firestore Database**'i oluşturup etkinleştirin. Ardından proje kökünde şu komutla kuralları dağıtın:

```sh
firebase deploy --only firestore:rules --project <firebase-project-id>
```

`firebase.json`, `firestore.rules` dosyasını dağıtım kaynağı olarak tanımlar. Kurallar dağıtılmadan grup oluşturma, katılma ve ortak görev işlemleri erişim hatası verir.

Yeni bir grup, oluşturan kişinin Firebase profil adını tek üye olarak kullanır ve başlangıç görevlerini kopyalar. Diğer kişiler yüksek entropili davet koduyla katılır; kod uygulamanın cihaz paylaşım menüsünden e-posta veya başka bir uygulamayla gönderilebilir. E-posta otomatik gönderilmez. Grup sahibi davet kodlarını iptal edebilir.

## Üye puanları ve görev eforu

Grup üyeleri, ekip ekranındaki üye profillerini 1-5 yıldızla puanlayabilir; kişi kendi profiline puan veremez. Profilde ortalama ve değerlendirme sayısı birlikte gösterilir. Aktif bir davet kodu girildiğinde, gruba katılmadan önce ad, grup rolü ve ortalama puan görülebilir; bireysel puanlar yalnızca grup üyelerine açıktır. Ekip önerileri ortalama puan, ardından puan sayısı ve ad sırasına göre listelenir; bunlar kişisel uyumluluk veya başarı garantisi değildir. Eski davet kodları önizleme desteklemez; grup sahibi yeni bir kod oluşturmalıdır.

Yeni görev başlığına göre 1-5 efor önerilir: çöp gibi basit işler 1, rutin işler 2, eşleşmeyen başlıklar 3, mutfak/banyo temizliği 4, derin veya ağır işler 5. Öneri oluştururken düzenlenebilir ve görev menüsünden sonradan güncellenebilir. Bu puan öznel bir tahmindir.
