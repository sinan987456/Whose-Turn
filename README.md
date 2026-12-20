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

## Mimari, State Management ve Router

Uygulama arayüzü ile durum yönetimi ve yönlendirme birbirinden ayrılmıştır:

- **Models (`lib/models/chore_models.dart`):** `MemberProfile`, `Task` ve `HistoryEntry` modelleri Firestore harita dönüşümleri (`toMap` / `fromMap`) ile tanımlıdır.
- **State Management (`lib/state/app_controller.dart`):** `AppController` (`ChangeNotifier`) Firebase Auth oturumunu, aktif sekme/grup yönlendirme durumunu, arama sorgusunu ve kullanıcının kişisel çalışma alanı (`users/{uid}/personal_workspace/state`) verilerini yönetir.
- **Router (`lib/router/app_router.dart`):** `MaterialApp.router` ile çalışan `AppRouteParser` ve `AppRouterDelegate`, `/auth`, `/`, `/history`, `/team`, `/profile`, `/fairness` ve `/groups` rotalarını ile geri tuşu (`popRoute`) davranışını yönetir.
- **Tema ve Kimlik Doğrulama:** Açık/koyu tema geçişi (`lib/app_theme.dart`) ve e-posta/şifre girişi (`lib/authentication.dart`, Firebase Auth) tüm ekranlarda geçerlidir.

## Güvenlik Kuralları (Owner-Based Rules)

`firestore.rules` içinde yalnızca oturum açmış kullanıcılara izin verilir:
- `users/{userId}/personal_workspace/{docId}` koleksiyonu yalnızca `request.auth.uid == userId` olan sahibine okuma/yazma izni verir.
- `groups/{groupId}` oluşturma `ownerUid == request.auth.uid` gerektirir; grup silme işlemi yalnızca grup sahibine (`isGroupOwner`) açıktır. Alt koleksiyonlar (`members`, `tasks`, `history`, `ratings`, `reviews`) üyelik ve yazar/sahip kontrolleriyle korunur.

## CI ve Mimari Karar Kayıtları (ADRs)

- **GitHub Actions CI (`.github/workflows/ci.yml`):** `main` branch'ine yapılan her `push` ve `pull_request` üzerinde `flutter pub get`, `flutter analyze` ve `flutter test` adımlarını otomatik çalıştırır.
- **ADR Belgeleri (`docs/adr/`):**
  - [ADR-0001: State Management (`AppController`) ve Navigator 2.0 Router](docs/adr/0001-state-management-and-router.md)
  - [ADR-0002: Firebase Auth ve Firestore Şeması](docs/adr/0002-firebase-auth-and-firestore-schema.md)
  - [ADR-0003: Owner-Based Güvenlik Kuralları](docs/adr/0003-owner-based-security-rules.md)
  - [ADR-0004: CI İş Akışı ve Deterministik Adalet Skoru](docs/adr/0004-ci-workflow-and-deterministic-fairness.md)
