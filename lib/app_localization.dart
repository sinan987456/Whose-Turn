import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const appSupportedLocales = <Locale>[Locale('tr'), Locale('en')];
const _languagePreferenceKey = 'app_language';

final ValueNotifier<Locale?> appLocale = ValueNotifier<Locale?>(null);

Future<void> loadSavedAppLocale() async {
  final preferences = await SharedPreferences.getInstance();
  final languageCode = preferences.getString(_languagePreferenceKey);
  if (languageCode != null && (languageCode == 'tr' || languageCode == 'en')) {
    appLocale.value = Locale(languageCode);
  }
}

Future<void> setAppLocale(String? languageCode) async {
  if (languageCode != null &&
      !appSupportedLocales.any(
        (locale) => locale.languageCode == languageCode,
      )) {
    throw ArgumentError.value(languageCode, 'languageCode');
  }

  final preferences = await SharedPreferences.getInstance();
  final saved = languageCode == null
      ? await preferences.remove(_languagePreferenceKey)
      : await preferences.setString(_languagePreferenceKey, languageCode);
  if (languageCode != null && !saved) {
    throw StateError('Language preference could not be saved.');
  }
  appLocale.value = languageCode == null ? null : Locale(languageCode);
}

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('tr'));
  }

  String text(String source, [Map<String, Object?> arguments = const {}]) {
    var result = source;
    if (locale.languageCode == 'en') {
      result = _englishTranslations[source] ?? source;
      if (result == source) {
        for (final entry in _englishTranslations.entries) {
          final placeholders = RegExp(r'\{([^{}]+)\}')
              .allMatches(entry.key)
              .toList();
          if (placeholders.isEmpty) continue;
          final pattern = StringBuffer('^');
          var previousEnd = 0;
          for (final placeholder in placeholders) {
            pattern
              ..write(
                RegExp.escape(
                  entry.key.substring(previousEnd, placeholder.start),
                ),
              )
              ..write('([\\s\\S]+?)');
            previousEnd = placeholder.end;
          }
          pattern
            ..write(RegExp.escape(entry.key.substring(previousEnd)))
            ..write(r'$');
          final match = RegExp(pattern.toString()).firstMatch(source);
          if (match == null) continue;
          result = entry.value;
          for (var i = 0; i < placeholders.length; i++) {
            result = result.replaceFirst(
              '{${placeholders[i].group(1)}}',
              match.group(i + 1)!,
            );
          }
          break;
        }
      }
    }
    for (final argument in arguments.entries) {
      result = result.replaceAll('{${argument.key}}', '${argument.value}');
    }
    return result;
  }
}

extension AppLocalizationContext on BuildContext {
  String tr(String source, [Map<String, Object?> arguments = const {}]) {
    return AppLocalizations.of(this).text(source, arguments);
  }
}

class LanguagePickerButton extends StatelessWidget {
  const LanguagePickerButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: context.tr('Dil'),
      initialValue: appLocale.value?.languageCode ?? 'system',
      onSelected: (languageCode) async {
        try {
          await setAppLocale(languageCode == 'system' ? null : languageCode);
        } catch (error) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr('Dil tercihi kaydedilemedi: {error}', {
                  'error': error,
                }),
              ),
            ),
          );
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'system', child: Text(context.tr('Cihaz dili'))),
        PopupMenuItem(value: 'tr', child: Text(context.tr('Türkçe'))),
        PopupMenuItem(value: 'en', child: Text(context.tr('English'))),
      ],
      icon: Icon(Icons.language_rounded, color: color),
    );
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => appSupportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

const _englishTranslations = <String, String>{
  'Dil': 'Language',
  'Cihaz dili': 'Device language',
  'Dil tercihi kaydedilemedi: {error}':
      'Could not save language preference: {error}',
  'Aydınlık Mod': 'Light mode',
  'Aydınlık': 'Light',
  'Koyu Mod': 'Dark mode',
  'Bilgi': 'Info',
  'Çıkış yap': 'Sign out',
  'Ana Sayfa': 'Home',
  'Ekip': 'Team',
  'Adalet': 'Fairness',
  'Profil': 'Profile',
  'Profilim': 'My profile',
  'Gruplar': 'Groups',
  'Ayarlar': 'Settings',
  'AI Asistan': 'AI Assistant',
  'AI Adalet Asistanı': 'AI Fairness Assistant',
  'Performans': 'Performance',
  'Performansını Puanla': 'Rate Performance',
  'Puanı Kaydet': 'Save Rating',
  'Güvenilir': 'Reliable',
  'Temiz İş': 'Clean Work',
  'İletişimi İyi': 'Good Communication',
  'Takım Oyuncusu': 'Team Player',
  'Kısa yorum (isteğe bağlı)': 'Short comment (optional)',
  'Ekip arkadaşının görev performansını puanla:':
      'Rate your teammate\'s task performance:',
  'AI Önerilen Projeler · Ekip puanı ve beceri uyumuna göre sıralandı':
      'AI Recommended Projects · Ranked by team rating and skill match',
  'Efor, sıra, performans veya kural sor...':
      'Ask about effort, turns, performance, or rules...',
  'Haftalık plan, kişi analizi, efor veya kural sor...':
      'Ask for weekly plan, member report, effort, or rules...',
  'Sohbeti Temizle': 'Clear chat',
  'Sıraları Adil Dengele': 'Balance turns fairly',
  'Yanıt kopyalandı': 'Reply copied',
  'Şifremi unuttum?': 'Forgot password?',
  'Şifre Sıfırlama': 'Reset Password',
  'E-posta adresini yaz; sana şifre sıfırlama bağlantısı gönderelim.':
      'Enter your email address and we will send you a password reset link.',
  'Sıfırlama Linki Gönder': 'Send Reset Link',
  'Şifre sıfırlama bağlantısı e-posta adresine gönderildi.':
      'Password reset link has been sent to your email.',
  'Bildirimler': 'Notifications',
  'Yeni bildirimin yok, her şey yolunda!': 'No new notifications, all clear!',
  'E-posta Doğrulama': 'Email Verification',
  'E-posta adresin doğrulandı': 'Your email is verified',
  'Doğrulama bağlantısı gönder': 'Send verification link',
  'Doğrulama bağlantısı e-posta adresine gönderildi.':
      'Verification link sent to your email.',
  'Şifre Değiştir': 'Change Password',
  'Hesap şifreni güncelle': 'Update your account password',
  'Yeni Şifre (en az 6 karakter)': 'New Password (at least 6 characters)',
  'Şifren başarıyla güncellendi.': 'Your password has been updated.',
  'Uygulama Turu': 'App Walkthrough',
  'Temel özellikleri tekrar gör': 'Replay the app introduction',
  'Hesabımı Kalıcı Sil': 'Delete Account Permanently',
  'KVKK kapsamında tüm verilerini siler': 'Deletes all your data under KVKK',
  'Kalıcı Sil': 'Delete Permanently',
  'Çevrimdışı mod — bağlantı gelince eşitlenecek.':
      'Offline mode — will sync when reconnected.',
  'Tekrar Dene': 'Retry',
  'Atla': 'Skip',
  'Devam Et': 'Continue',
  'Başlayalım': 'Get Started',
  'Tema': 'Theme',
  'Açık tema': 'Light theme',
  'Koyu tema': 'Dark theme',
  "Kullanıcı ID'm": 'My User ID',
  'Filtreyi Temizle': 'Reset filter',
  'Açık İşler': 'Open tasks',
  'Hatırlatma': 'Reminders',
  'Canlı Grup': 'Live group',
  'Demo Modu': 'Demo mode',
  'Grup veya proje ara...': 'Search groups or projects...',
  'Görev, kişi veya ID ara...': 'Search tasks, people, or IDs...',
  'Ortak görevleri, projeleri ve sorumlulukları adil paylaş.':
      'Share tasks, projects, and responsibilities fairly.',
  'Lütfen önce ekibe en az bir kişi ekleyin.':
      'Please add at least one person to the team first.',
  'Henüz tamamlanan görev yok.': 'No completed tasks yet.',
  'Sıradaki görev önerisi: {name} (en düşük toplam efor yükü)':
      'Suggested next turn: {name} (lowest total effort load)',
  '{count} yeni şablon görev sıraya eklendi!':
      'Added {count} new template tasks to the queue!',
  'Bu paketteki görevler zaten listende mevcut.':
      'Tasks in this pack are already in your list.',
  '{count} görev adil sıraya göre dengelendi.':
      'Balanced {count} tasks into a fair turn order.',
  'Görevler zaten dengeli dağılmış durumda.':
      'Tasks are already distributed fairly.',
  '{count} görev adil sıraya göre dengelendi!':
      'Balanced {count} tasks into a fair turn order!',
  'Görev sırası {member} kişisinde!': 'It is {member}’s turn!',
  'Ev & Mutfak Paketi': 'Home & Kitchen Pack',
  'Bulaşık, çöp, ocak/tezgah ve ortak alışveriş sırası':
      'Dishes, trash, stovetop/counters, and shared shopping rotation',
  'Çöpü çıkar': 'Take out the trash',
  'Mutfak tezgahı & ocak temizliği': 'Clean kitchen counters & stovetop',
  'Market & eksik alışverişi': 'Grocery and household shopping',
  'Banyo & lavabo düzeni': 'Tidy the bathroom & sink',
  'Yazılım & Ders Projesi Paketi': 'Software & Class Project Pack',
  'PR inceleme, dokümantasyon, test ve demo hazırlığı':
      'PR reviews, documentation, testing, and demo preparation',
  'PR inceleme ve kod kontrolü': 'PR review and code check',
  'Haftalık sprint & rapor güncellemesi': 'Weekly sprint & report update',
  'Test & hata kontrolü': 'Testing & bug check',
  'Sunum ve demo hazırlığı': 'Presentation and demo preparation',
  'Hafta Sonu Derin Temizlik': 'Weekend Deep Cleaning',
  'Buzdolabı, fırın, süpürme ve detaylı ortak alan bakımı':
      'Fridge, oven, vacuuming, and detailed shared-area cleaning',
  'Buzdolabı içi temizliği': 'Clean inside the refrigerator',
  'Fırın & aspiratör temizliği': 'Clean the oven & range hood',
  'Tüm odaları süpür ve sil': 'Vacuum and mop all rooms',
  'Sıradaki görev · {effort}': 'NEXT TASK · {effort}',
  'Hazır şablonlar': 'READY-MADE TEMPLATES',
  'Sıra: {member} · {effort} efor puanı':
      'Turn: {member} · {effort} effort points',
  '{completed} görev · {effort} toplam efor':
      '{completed} tasks · {effort} total effort',
  'Giriş yap': 'Sign in',
  'Kayıt ol': 'Sign up',
  'İptal': 'Cancel',
  'Vazgeç': 'Cancel',
  'Kaydet': 'Save',
  'Tamam': 'Done',
  'Devam': 'Continue',
  'Sıra Kimde?': 'Whose Turn?',
  'Ortak görevleri adil paylaş, kolay takip et.':
      'Share chores fairly and keep track with ease.',
  'Yeni Hesap Oluştur': 'Create an account',
  'Tekrar Hoş Geldin': 'Welcome back',
  'Ev veya ekip grubuna katılmak için bilgilerini gir.':
      'Enter your details to join a home or team group.',
  'Devam etmek için hesabına giriş yap.': 'Sign in to continue.',
  'Ad Soyad (ör. Emre)': 'Full name (e.g. Alex)',
  'E-posta': 'Email',
  'E-posta adresini girin.': 'Enter your email address.',
  'Geçerli bir e-posta adresi girin.': 'Enter a valid email address.',
  'Şifre': 'Password',
  'Şifreyi gizle': 'Hide password',
  'Şifreyi göster': 'Show password',
  'Şifrenizi girin.': 'Enter your password.',
  'Şifre en az 6 karakter olmalı.': 'Password must be at least 6 characters.',
  'Kayıt olmak için KVKK onayını işaretlemelisiniz.':
      'You must accept the privacy notice to sign up.',
  'E-posta adresi geçerli değil.': 'The email address is invalid.',
  'Bu hesap devre dışı bırakılmış.': 'This account has been disabled.',
  'E-posta veya şifre hatalı.': 'Incorrect email or password.',
  'Bu e-posta adresiyle zaten bir hesap var.':
      'An account already exists with this email address.',
  'E-posta ve şifre ile giriş Firebase projesinde etkin değil.':
      'Email and password sign-in is not enabled for this Firebase project.',
  'Çok fazla deneme yapıldı. Biraz sonra tekrar deneyin.':
      'Too many attempts. Please try again later.',
  'Bağlantı kurulamadı. İnternet bağlantınızı kontrol edin.':
      'Could not connect. Check your internet connection.',
  'Kimlik doğrulama başarısız: {error}': 'Authentication failed: {error}',
  'KVKK Aydınlatma Metni: Yapay zeka puanlamasında yalnızca anonim kimlik ve görev verileri işlenir; kanıt fotoğrafları 7 gün sonra otomatik silinir.': 'Privacy notice: AI scoring processes only anonymized identity and task data; proof photos are automatically deleted after 7 days.',
  'Zaten hesabın var mı? Giriş yap': 'Already have an account? Sign in',
  'Hesabın yok mu? Kayıt ol': "Don't have an account? Sign up",
  'Profili Değiştir': 'Switch profile',
  'Profili Düzenle': 'Edit profile',
  'Profilimi Düzenle': 'Edit my profile',
  'Oturum durumu alınamadı: {error}':
      'Could not retrieve session status: {error}',
  'Kullanıcı ID kopyalandı: {id}': 'User ID copied: {id}',
  'Görev Ekle': 'Add task',
  'Yeni Görev Ekle': 'Add a task',
  'Sıralı': 'Turn-based',
  'Açık (Seçilebilir)': 'Open (claimable)',
  'Kolay': 'Easy',
  'Orta': 'Medium',
  'Zor': 'Hard',
  'Çok Zor': 'Very hard',
  'Genel': 'General',
  'Ev İşi': 'Household',
  'Proje': 'Project',
  'Alışveriş': 'Shopping',
  '"{query}" ile eşleşen görev, üye, ID veya geçmiş kaydı yok.':
      'No task, member, ID, or history entry matches "{query}".',
  '{member} görevini tamamladı ({rating}★, {effort} efor).':
      '{member} completed the task ({rating}★, {effort} effort).',
  '{person} görevi tamamladı ({rating}★, {effort} efor).':
      '{person} completed the task ({rating}★, {effort} effort).',
  '{person} görevi tamamladı. Sıra {member} kişisinde!':
      '{person} completed the task. It is now {member}’s turn!',
  'Sıra: {members}': 'Turns: {members}',
  '{effort} · {points} efor': '{effort} · {points} effort',
  '{effort} efor · {count} görev': '{effort} effort · {count} tasks',
  'Ekip Üyeleri': 'Team members',
  'Ekle': 'Add',
  'Görev geçmişi': 'Task history',
  'Görev Geçmişi': 'Task history',
  'Henüz geçmiş yok': 'No history yet',
  'Bir görevi tamamladığında burada görünecek.':
      'Completed tasks will appear here.',
  'Tamamlanan görevleri ve kimin yaptığını burada görebilirsin.':
      'See completed tasks and who did them here.',
  'Henüz aktivite yok': 'No activity yet',
  'Tamamladığınız görevler burada listelenecektir.':
      'Your completed tasks will be listed here.',
  'Oluştur': 'Create',
  'İlk sıra kimde?': 'Who goes first?',
  'Not (isteğe bağlı)': 'Note (optional)',
  'Örn. Pazar akşamına kadar': 'e.g. By Sunday evening',
  'Örn. Mutfak temizliği veya PR inceleme':
      'e.g. Clean the kitchen or review a PR',
  'Önerilen (en hafif yük): {name}': 'Suggested (lightest load): {name}',
  'ID ile Kişi Bul ve Ekle': 'Find and add a person by ID',
  'Lütfen eklemek istediğin kişinin ID\'sini yaz.':
      'Enter the ID of the person you want to add.',
  'Bu ID\'ye ait kayıtlı hesap bulunamadı. Kişinin uygulamaya giriş yapıp kendi WT-... ID\'sini sana vermiş olması gerekir.': 'No account was found for this ID. They need to sign in to the app and share their WT-... ID with you.',
  'Bu senin kendi ID\'n! Arkadaşının ID\'sini yazmalısın.':
      'That is your own ID! Enter your friend’s ID.',
  '{name} ({id}) zaten ekibinde bulunuyor.':
      '{name} ({id}) is already on your team.',
  'Kişi aranırken hata oluştu: {error}':
      'An error occurred while searching for the person: {error}',
  'Herkesin profilinde kendine özel bir WT-... ID\'si bulunur. Arkadaşının verdiği ID\'yi yazıp Bul\'a bas:': 'Everyone has a unique WT-... ID on their profile. Enter the ID your friend shared and tap Find:',
  'Bul': 'Find',
  'Ekibe Ekle': 'Add to team',
  'Profil Rengi': 'Profile color',
  'Biyografi': 'Bio',
  'Rol / Unvan': 'Role / title',
  'Kullanıcı ID veya E-posta': 'User ID or email',
  'Ekip Rolü': 'Team role',
  'İsim': 'Name',
  'Yeni görev oluştur': 'Create a task',
  'Kategori': 'Category',
  'Otomatik Zorluk: {difficulty} ({effort} efor)':
      'Automatic difficulty: {difficulty} ({effort} effort)',
  'Adalet & Efor Panosu': 'Fairness & effort dashboard',
  'Görevler': 'Tasks',
  'Görevler ({count})': 'Tasks ({count})',
  'Görev Sırası ({count})': 'Task queue ({count})',
  'Arama Sonuçları ({count})': 'Search results ({count})',
  'Geçmiş ({count})': 'History ({count})',
  'Hoş geldin, {name}!': 'Welcome, {name}!',
  '{count} aktif': '{count} active',
  '{count} görev': '{count} tasks',
  'Tamamlananlar': 'Completed',
  'Bekleyenler': 'Pending',
  'Geçmiş': 'History',
  'Adalet Panosu': 'Fairness dashboard',
  'Adil Dengele': 'Balance fairly',
  'Şablon Ekle': 'Add template',
  'Kolay (1-2)': 'Easy (1-2)',
  'Zor (4-5)': 'Hard (4-5)',
  'Hızlı Araçlar': 'Quick tools',
  'SIRADAKİ GÖREV · {effort}': 'NEXT TASK · {effort}',
  'HAZIR ŞABLONLAR': 'READY-MADE TEMPLATES',
  'KOLAY': 'EASY',
  'ORTA': 'MEDIUM',
  'ZOR': 'HARD',
  'ÇOK ZOR': 'VERY HARD',
  'Ekip Efor Özeti': 'Team effort summary',
  'Hazır Görev Paketleri': 'Ready-made task packs',
  'Her görev başlığına göre otomatik 1-5 efor seviyesi atanır ve sıraya dağıtılır.': 'An effort level from 1 to 5 is automatically assigned to each task and distributed in turn.',
  'Tüm görevler tamamlandı!': 'All tasks completed!',
  'Hazır şablon paketlerinden veya + butonundan görev ekle':
      'Add a task from a template pack or the + button.',
  'Şablon Aç': 'Open templates',
  'ADALET & EFOR DENGESİ': 'FAIRNESS & EFFORT BALANCE',
  'Panoyu Aç →': 'Open dashboard →',
  'En hafif yük: {name} · Detaylı dağılımı gör':
      'Lightest load: {name} · View detailed distribution',
  'Üyeler arası efor ve yıldız dengesini incele':
      'Review effort and star ratings across members.',
  'Sırayı atla': 'Skip turn',
  'Sırayı devret (Takas)': 'Transfer turn (swap)',
  'Zorluk / Not düzenle': 'Edit difficulty / note',
  'Görevi sil': 'Delete task',
  'Tamamladım': 'Done',
  'Bu filtrede görev yok': 'No tasks in this filter',
  'Filtreyi değiştirebilir veya + / Şablonlar ile yeni görev ekleyebilirsin.':
      'Change the filter or use + / Templates to add a task.',
  'Sonuç bulunamadı': 'No results found',
  'Temizle': 'Clear',
  'Örn. Sadece haftada iki kez': 'e.g. Only twice a week',
  'Kişi Ekle': 'Add person',
  'Sıramdakiler': 'My turns',
  'Görev adı': 'Task name',
  'Görev Notu': 'Task note',
  'Tamamlama Notu (isteğe bağlı)': 'Completion note (optional)',
  'Kaydet ve Tamamla': 'Save and complete',
  'Davet Koduyla Katıl': 'Join with an invite code',
  'Davet Kodu': 'Invite code',
  'Örn. 7K9P2M': 'e.g. 7K9P2M',
  'Önizle': 'Preview',
  'Ekibe Katıl': 'Join team',
  '"{name}" grubu; üyeleri, görevleri, geçmişi, puanlamaları ve kanıt fotoğraflarıyla birlikte silinecek. Bu işlem geri alınamaz.': 'The group "{name}", including its members, tasks, history, ratings, and proof photos, will be deleted. This cannot be undone.',
  'Sıra Kimde? "{name}" ({category}) ekibine katıl! Davet kodu: {code}':
      'Join "{name}" ({category}) on Whose Turn! Invite code: {code}',
  '"{name}" grubu kalıcı olarak silindi.':
      'Group "{name}" was permanently deleted.',
  '{name} ({category}) oluşturuldu!': '{name} ({category}) was created!',
  '{name} grubuna katıldın.': 'You joined the group "{name}".',
  '{name} ekibine katıldın!': 'You joined the team "{name}"!',
  'Tümü': 'All',
  'Gruplarım': 'My groups',
  'Keşfet (Açık)': 'Discover (public)',
  'Yeni Ekip\nveya Proje': 'New team\nor project',
  '+ Oluştur': '+ Create',
  'Kodla Katıl': 'Join with code',
  'Davet kodu gir': 'Enter invite code',
  'Açık Projeler': 'Public projects',
  'Yerel alana geç': 'Switch to local demo',
  'Ekip bul & katıl': 'Find & join a team',
  'Gruplar alınamadı: {error}': 'Could not load groups: {error}',
  'Açık projeler alınamadı: {error}': 'Could not load public projects: {error}',
  'Bu kategoride henüz grubun yok.': 'You have no groups in this category yet.',
  'Yukarıdan yeni bir ekip oluşturabilir veya Keşfet sekmesinden açık projelere katılabilirsin.':
      'Create a new team above or join a public project from the Discover tab.',
  'Açık Projeleri Keşfet': 'Discover public projects',
  'Şu an katılabileceğin açık proje yok.':
      'There are no public projects to join right now.',
  'Yeni bir ekip kurarken "Keşfet\'te açık olsun" seçeneğini açarak başkalarının seni bulmasını sağlayabilirsin.':
      'When creating a team, enable "Make it public" so others can find you.',
  'İlk Açık Ekibi Kur': 'Create the first public team',
  'Aktif': 'Active',
  'Davet kodunu paylaş': 'Share invite code',
  'Grup seçenekleri': 'Group options',
  '{category} · {count} üye': '{category} · {count} members',
  '{count} üye': '{count} members',
  'Yeni Grup veya Proje Kur': 'Create a new group or project',
  'Ev işleri, üniversite dersi, yazılım projesi veya etkinlik için ekip oluştur.': 'Create a team for household chores, a university class, a software project, or an event.',
  'Örn. COMP205 Mobil Ekip': 'e.g. COMP205 Mobile Team',
  'Örn. Ev 304': 'e.g. Home 304',
  'Örn. Bitirme Sunumu Grubu': 'e.g. Capstone Presentation Group',
  'Kısa Açıklama (isteğe bağlı)': 'Short description (optional)',
  'Ne üzerine çalışıyorsunuz? Kimleri arıyorsunuz?':
      'What are you working on? Who are you looking for?',
  'Aranan Roller / Beceriler (virgülle)':
      'Roles / skills wanted (comma-separated)',
  'Örn. Flutter, UI/UX, Sunum, Araştırma':
      'e.g. Flutter, UI/UX, presentations, research',
  'Keşfet\'te açık olsun': 'Make this group public',
  'Birbirini tanımayan kullanıcılar grubu görüp katılabilir.':
      'Users who do not know each other can find and join this group.',
  'Örnek başlangıç görevleri ekle': 'Add sample starter tasks',
  'Oluştur ve Başla': 'Create and start',
  'Mevcut Üyeler & Akran Puanları': 'Current members & peer ratings',
  'Üye önizleme bilgisi henüz yok.':
      'No member preview information available yet.',
  'Puan yok': 'No rating',
  'Üyeleri Gör & Katıl': 'View members & join',
  'Görev gruba eklendi.': 'Task added to the group.',
  'Görev güncellendi.': 'Task updated.',
  'Görev fotoğraflı kanıtla tamamlandı (7 gün saklanır).':
      'Task completed with photo proof (stored for 7 days).',
  'Görev tamamlandı.': 'Task completed.',
  'Tamamlama hatası: {error}': 'Could not complete the task: {error}',
  'Görevi sahiplendin.': 'You claimed the task.',
  'Görev tekrar açığa bırakıldı.': 'Task returned to the open pool.',
  'Sıra bir sonraki üyeye geçirildi.': 'Turn passed to the next member.',
  'Görev silindi.': 'Task deleted.',
  'Akran değerlendirmesi kaydedildi.': 'Peer review saved.',
  'Henüz akran değerlendirmesi yok.': 'No peer reviews yet.',
  'Fotoğraf kanıtı yüklenemedi': 'Could not load photo proof',
  'Ekip profilin güncellendi.': 'Your team profile was updated.',
  'Yeni davet kodu oluşturuldu: {code}': 'New invite code created: {code}',
  'Davet kodu kopyalandı.': 'Invite code copied.',
  'Grup ayarları güncellendi.': 'Group settings updated.',
  'Geçmişi Temizle': 'Clear history',
  'Tüm tamamlanan görev geçmişi silinsin mi?':
      'Delete all completed task history?',
  'Geçmiş temizlendi.': 'History cleared.',
  'Gruptan Ayrıl': 'Leave group',
  '"{name}" grubundan ayrılmak istiyor musun?':
      'Do you want to leave the group "{name}"?',
  'Ayrıl': 'Leave',
  'Gruptan ayrıldın.': 'You left the group.',
  'Gemini AI API Anahtarı': 'Gemini AI API key',
  'Gemini API anahtarı temizlendi; deterministik motor aktif.':
      'Gemini API key cleared; deterministic engine is active.',
  'Gemini AI anahtarı kaydedildi.': 'Gemini AI key saved.',
  'Az önce': 'Just now',
  'Bu grup artık mevcut değil.': 'This group no longer exists.',
  'Gruplara Dön': 'Back to groups',
  'Üyeler ({count})': 'Members ({count})',
  'Tüm işler güncel!': 'Everything is up to date!',
  'Sıradaki görevin:\n{title}': 'Your next task:\n{title}',
  'Sıradaki görev:\n{title}': 'Your next task:\n{title}',
  '{name} ekibinde\nsıra sende görev yok!':
      'No tasks are waiting for you in {name}!',
  '{count} üye · {tasks} tamamlanan görev':
      '{count} members · {tasks} completed tasks',
  'Tamamla ✓': 'Complete ✓',
  'Ekip yükü ve yıldız puanları canlı': 'Live team workload and star ratings',
  'ADALET & PERFORMANS': 'FAIRNESS & PERFORMANCE',
  '{count} bekleyen bildirim var': '{count} pending reminders',
  '{effort} ({points} efor) · Dokun ve tamamla':
      '{effort} ({points} effort) · Tap to complete',
  '{query}" ile eşleşen görev, üye, Kullanıcı ID veya geçmiş kaydı bulunamadı.':
      'No task, member, user ID, or history entry matches "{query}".',
  '24 saati aşan değerlendirmeleri ve aktif sıraları gör':
      'View reviews over 24 hours old and active turns',
  'Gemini AI + 7 gün kanıt + KVKK koruması':
      'Gemini AI + 7-day proof + privacy protection',
  'Hatırlatmalar →': 'Reminders →',
  'Adalet Panosu →': 'Fairness dashboard →',
  'Grup Seçenekleri': 'Group options',
  'Yerel demo moduna dön': 'Return to local demo',
  'Kaydediliyor...': 'Saving...',
  'Seçili filtrede görev yok.': 'No tasks in the selected filter.',
  'Açık Görev': 'Open task',
  'Sıralı Görev': 'Turn-based task',
  'Günlük': 'Daily',
  'Haftalık': 'Weekly',
  'Müsaitliğe uygun': 'Matches availability',
  'SAHİPLENİLEBİLİR': 'AVAILABLE TO CLAIM',
  'SAHİPLENEN': 'CLAIMED',
  'ŞİMDİKİ SIRA': 'CURRENT TURN',
  'Boşta — isteyen alabilir': 'Open — anyone can claim',
  'Bırak': 'Release',
  'Görev Geçmişi & Akran Yorumları': 'Task history & peer reviews',
  'Henüz yorum yok': 'No reviews yet',
  'Kanıt': 'Proof',
  'Değerlendir': 'Rate',
  'Ekibe Kişi Ekle': 'Add a person to the team',
  'Senin Kullanıcı ID\'n: {id}': 'Your user ID: {id}',
  'Kullanıcı ID veya E-posta ile Ekle': 'Add by user ID or email',
  'Arkadaşının WT-... ID\'sini veya e-postasını girip doğrudan ekle':
      'Enter your friend’s WT-... ID or email to add them directly',
  'Grup Davet Koduyla Çağır': 'Invite with a group code',
  '6 haneli grup davet kodunu kopyala veya paylaş':
      'Copy or share the 6-character group invite code',
  'Hesapsız (İsimle) Ekle': 'Add without an account (by name)',
  'Henüz uygulaması olmayan arkadaşını misafir olarak sıraya kat':
      'Add a friend who does not have the app as a guest in the rotation',
  'Geri bildirim (isteğe bağlı)': 'Feedback (optional)',
  'Gönder': 'Submit',
  'Ekip Profilini Düzenle': 'Edit team profile',
  'Görünen Ad': 'Display name',
  'Beceriler / Alanlar (virgülle)': 'Skills / areas (comma-separated)',
  'Kısa Biyografi': 'Short bio',
  'Grup / Proje Adı': 'Group / project name',
  'Aranan Beceriler (virgülle)': 'Skills wanted (comma-separated)',
  'Üyeler & Puanlar': 'Members & ratings',
  'Üyenin üzerine dokunarak tamamladığı ve sıradaki görevlerini görebilirsin.':
      'Tap a member to see their completed and upcoming tasks.',
  'Bugün müsaitlik girilmedi': 'No availability entered for today',
  'Herhangi': 'Any time',
  'Sabah': 'Morning',
  'Öğle': 'Afternoon',
  'Akşam': 'Evening',
  'Grup kalıcı olarak silinsin mi?': 'Permanently delete this group?',
  'Kalıcı sil': 'Delete permanently',
  'Grubu kalıcı sil': 'Delete group permanently',
  'Grup silinemedi: {error}': 'Could not delete group: {error}',
  'Grubu yalnızca sahibi kalıcı olarak silebilir.':
      'Only the owner can permanently delete this group.',
  'Grup bulunamadı.': 'Group not found.',
  'İsimsiz Grup': 'Unnamed group',
  'Açık Ekip': 'Open team',
  'Grup / Proje Ayarları': 'Group / project settings',
  'Grup veya Proje Değiştir': 'Switch group or project',
  'Gruptan ayrıl': 'Leave group',
  'Genel Ekip': 'General team',
  'Proje Ekibi': 'Project team',
  'Okul / Ders': 'School / class',
  'Ev / Oda': 'Home / room',
  'Etkinlik / Topluluk': 'Event / community',
  'Proje Lideri': 'Project lead',
  'Geliştirici': 'Developer',
  'Tasarımcı': 'Designer',
  'Araştırmacı': 'Researcher',
  'Test / QA': 'Test / QA',
  'Üye': 'Member',
  'Ekip Lideri': 'Team lead',
  'Koordinatör': 'Coordinator',
  'Ev Sahibi': 'Homeowner',
  'Misafir': 'Guest',
  'Organizatör': 'Organizer',
  'İletişim': 'Communications',
  'Lojistik': 'Logistics',
  'Gönüllü': 'Volunteer',
  'Bu grupta henüz görev yok. Alttaki + butonundan yeni görev ekleyebilirsin.': 'There are no tasks in this group yet. Use the + button below to add one.',
  'Düzenle': 'Edit',
  'Sil': 'Delete',
  'Sahiplen': 'Claim',
  '{count} kez': '{count} times',
  'Son tamamlayan: {name}': 'Last completed by: {name}',
  'Günlük · Tekrar zamanı': 'Daily · Ready to repeat',
  'Haftalık · Tekrar zamanı': 'Weekly · Ready to repeat',
  'Atama türü': 'Assignment type',
  'Sıralı (Adil Rotasyon)': 'Turn-based (fair rotation)',
  'Açık Görev (Üyeler Sahiplenir)': 'Open task (claimed by members)',
  'Sürekli / Tek Sefer': 'Recurring / one-time',
  'Örn. Fırın ve buzdolabı temizliği': 'e.g. Clean the oven and refrigerator',
  'Tercih edilen zaman': 'Preferred time',
  'Tekrarlama': 'Repeat',
  'Zorluk: {difficulty} ({rating} / 5)':
      'Difficulty: {difficulty} ({rating} / 5)',
  'AI Tahmin': 'AI estimate',
  '{title} Değerlendir': 'Rate {title}',
  'Yapan: {name}': 'Completed by: {name}',
  'Puanla': 'Rate',
  'Üyeler': 'Members',
  'Ekibimiz': 'Our team',
  '{count} Üye': '{count} members',
  '{count} Görev': '{count} tasks',
  'Herkesin kendi hesabına ait benzersiz bir ID\'si vardır. Kişiyi eklemek için ID\'sini yazıp bulabilirsin.': 'Everyone has a unique ID for their account. Enter a person’s ID to find and add them.',
  'Arkadaşına bu ID\'yi vererek seni ekibine eklemesini sağlayabilirsin.':
      'Share this ID with a friend so they can add you to their team.',
  '{member} tamamladı · {effort} efor{rating}':
      '{member} completed · {effort} effort{rating}',
  'Tamamlanan Görev': 'Completed tasks',
  'Ekip Üyesi Sayısı': 'Team members',
  'Ekip Üyesi': 'Team member',
  'Bekleyen Sıra': 'Pending turns',
  'Son Etkinlikler ({count})': 'Recent activity ({count})',
  'Bekleyen Sıram': 'My pending turns',
  'Toplam Aktif Görev': 'Total active tasks',
  '{name} · Tamamlanan Görevler': '{name} · Completed tasks',
  '{name} · Sıradaki Görevler': '{name} · Upcoming tasks',
  '{name} · Bekleyen Sıradaki Görevler': '{name} · Pending upcoming tasks',
  'Şu anda sıran gelen bir görev yok.': 'You have no tasks waiting for you.',
  'Tüm Aktif Görevler ({count})': 'All active tasks ({count})',
  'Henüz aktif görev yok.': 'No active tasks yet.',
  'Son Etkinliklerim': 'My recent activity',
  'Sıra: {member} · {difficulty}': 'Turn: {member} · {difficulty}',
  'Tamamla': 'Complete',
  'Sıraları Efor Yüküne Göre Dengele': 'Balance turns by effort load',
  '{count} görevin sırası efor yüküne göre adil dengelendi!':
      'Fairly balanced the turn order for {count} tasks by effort load!',
  'Görev sıraları zaten adil dağılmış durumda.':
      'Task turns are already distributed fairly.',
  '{count} efor': '{count} effort',
  'Adalet & Denge Skoru': 'Fairness & balance score',
  'Tamamlanan': 'Completed',
  'Toplam Efor': 'Total effort',
  'AI Hazır': 'AI ready',
  'Oto Motor': 'Auto engine',
  'Analiz Modu': 'Analysis mode',
  'Analiz ediliyor...': 'Analyzing...',
  'Gemini AI ile Yenile': 'Refresh with Gemini AI',
  'Gemini AI Anahtarı Ekle': 'Add Gemini AI key',
  'Gemini API Anahtarı': 'Gemini API key',
  'Kaynak: {source}': 'Source: {source}',
  'Adalet & Sapma Uyarıları': 'Fairness & deviation alerts',
  'Üye Memnuniyet & Güvenilirlik': 'Member satisfaction & reliability',
  'Henüz üye verisi bulunmuyor.': 'No member data yet.',
  '{tasks} görev · {effort} efor': '{tasks} tasks · {effort} effort',
  'Efor Payı': 'Effort share',
  'Ağırlıklı Puan': 'Weighted score',
  'Deterministik Motor': 'Deterministic engine',
  'Gemini AI ({model})': 'Gemini AI ({model})',
  '{count} görev 24 saati aşkın süredir puanlanmadığı için varsayılan 4.0★ ile değerlendirildi.': '{count} tasks were rated 4.0★ by default because they had not been rated after 24 hours.',
  '{name} adlı üyenin yaptığı {count} değerlendirmenin tamamı {star}★ (olası puanlama yanlılığı).':
      'All {count} ratings by {name} were {star}★ (possible rating bias).',
  '{name} için profil yıldızı ({profile}★) ile görev puanları ({review}★) arasında belirgin sapma var.': 'There is a notable difference between {name}’s profile rating ({profile}★) and task ratings ({review}★).',
  'Henüz tamamlanmış görev yok. Görev tamamlandıkça iş yükü dengesi ve memnuniyet skorları hesaplanacak.': 'No tasks have been completed yet. Workload balance and satisfaction scores will be calculated as tasks are completed.',
  'Grup içi görev ve efor dağılımı oldukça dengeli (%{score}).': 'Task and effort distribution within the group is well balanced (%{score}).',
  'İş yükü dağılımında orta düzeyde fark var (%{score} denge).': 'There is a moderate difference in workload distribution (%{score} balance).',
  'Bazı üyeler eforun büyük kısmını üstleniyor (%{score} denge); sıra dağılımı önerilir.': 'Some members are taking on most of the effort (%{score} balance); a turn redistribution is recommended.',
  'Henüz görev tamamlamadı.': 'No tasks completed yet.',
  'Henüz görev tamamlamadı; bir sonraki uygun görevde sıra alması dengeyi artırır.': 'No tasks completed yet; assigning them the next suitable turn would improve balance.',
  'Grup ortalamasının üzerinde efor üstleniyor.':
      'Taking on more effort than the group average.',
  'Diğer üyelere göre daha az efor payına sahip.':
      'Taking on a smaller share of effort than other members.',
  'Efor dağılımı dengeli.': 'Effort distribution is balanced.',
  'Akran değerlendirmeleri çok olumlu.': 'Peer reviews are very positive.',
  'Tamamlama kalitesi için geri bildirimlere dikkat edilmeli.':
      'Feedback should be considered to improve completion quality.',
  'Öne çıkan etiketler: {tags}.': 'Top tags: {tags}.',
  '{member} için sırada bekleyen görev yok.':
      'No upcoming tasks are assigned to {member}.',
  'Ekip Üyeleri ({count})': 'Team members ({count})',
  '{subtitle} ({count} görev)': '{subtitle} ({count} tasks)',
  '{task} · Sırayı Devret': '{task} · Transfer turn',
  '{task} sırası {member} kişisine devredildi.':
      'Turn for {task} was assigned to {member}.',
  'Şablonlar': 'Templates',
  'Sıramdakiler ({count})': 'My upcoming tasks ({count})',
  'İpucu: Profil sekmesinde kendi Kullanıcı ID\'ni görebilir, Gruplar sekmesinden arkadaşlarını ID ile gerçek ekibe ekleyebilirsin.': 'Tip: Find your user ID in Profile, then add friends to a real team by ID from Groups.',
  'Kullanıcı ID ile eklendi ({code})': 'Added by user ID ({code})',
  'Örn. WT-7K9P2M': 'e.g. WT-7K9P2M',
  'Davet kodu kopyalandı: {code}': 'Invite code copied: {code}',
  '{taskTitle} · Değerlendirmeler': '{taskTitle} · Reviews',
  '{title} · Fotoğraf Kanıtı': '{title} · Photo evidence',
  '{member} için {rating} yıldız kaydedildi.':
      'Saved a {rating}-star rating for {member}.',
  '{group} grubuna katılmak için bu kodu paylaş:':
      'Share this code to invite people to {group}:',
  'Paylaş': 'Share',
  'Sıra Kimde? "{group}" grubuna katıl! Davet kodu: {code}':
      'Join the "{group}" team on Sıra Kimde! Invite code: {code}',
  'Gemini 2.5 Flash ile yapay zeka memnuniyet analizi ve akıllı zorluk sınıflandırması için Google AI Studio anahtarını girebilirsin. Boş bırakırsan deterministik motor kullanılır.': 'Enter a Google AI Studio key for AI satisfaction analysis and smart difficulty classification with Gemini 2.5 Flash. Leave it empty to use the deterministic engine.',
  'Grup yüklenemedi: {error}': 'Could not load group: {error}',
  '"{query}" ile eşleşen görev, üye, Kullanıcı ID veya geçmiş kaydı bulunamadı.':
      'No task, member, user ID, or history entry matches "{query}".',
  'Görev': 'Task',
  'Sahiplendiğin görev: {title}': 'Task you claimed: {title}',
  'Tamamlayınca fotoğraf/not ekleyerek kapatabilirsin.':
      'When you finish, you can close it with a photo or note.',
  'Sıra sende: {title}': 'Your turn: {title}',
  'Adil sıra hesaplamasına göre sıradaki üye sensin.':
      'The fair turn order says you are next.',
  '{title} değerlendirme bekliyor': '{title} is awaiting a review',
  '{performer} tamamladı · 24 saat geçti (varsayılan 4★ uygulandı), yine de oy verebilirsin.': '{performer} completed it · 24 hours passed (default 4★ applied), but you can still rate it.',
  '{performer} tamamladı · Akran değerlendirmesi bırak.':
      '{performer} completed it · Leave a peer review.',
  'Hatırlatmalar ({count})': 'Reminders ({count})',
  'Bekleyen sıra veya değerlendirme hatırlatman yok.':
      'You have no pending turn or review reminders.',
  'Henüz geçmiş yok.': 'No history yet.',
  'Lütfen arkadaşının WT-... ID\'sini yaz.': 'Enter your friend\'s WT-... ID.',
  'Bu ID\'ye ait kullanıcı bulunamadı. Arkadaşının uygulamaya giriş yapmış olması gerekir.': 'No user was found with this ID. Your friend must have signed in to the app.',
  'Arama sırasında hata oluştu: {error}': 'Search failed: {error}',
  'Kullanıcı ID ile Bul ve Ekle': 'Find and add by user ID',
  'Arkadaşının Profil ekranındaki WT-... ID\'sini yazıp Bul\'a dokun:': 'Enter the WT-... ID shown on your friend\'s Profile screen, then tap Find:',
  'Rol / Görev': 'Role / responsibility',
  'Örn. Sinan, Zeynep': 'e.g. Alex, Jamie',
  'Boşta (Sahiplenilebilir)': 'Open (available to claim)',
  '{role} · ID: {code} · Henüz puan yok':
      '{role} · ID: {code} · No ratings yet',
  'Sıradaki Görev': 'Upcoming tasks',
  '{name} · Sıradaki / Sahiplenilen Görevler':
      '{name} · Upcoming / claimed tasks',
  '{name} için bekleyen sıradaki görev yok.':
      'No upcoming tasks are assigned to {name}.',
  'Tüm Görevler': 'All tasks',
  'Tüm Grup Görevleri ({count})': 'All group tasks ({count})',
  'Grupta aktif görev yok.': 'No active tasks in this group.',
  'Üyeyi Puanla': 'Rate member',
  'Misafir üyeyi çıkar': 'Remove guest member',
  '{name} ekipten çıkarıldı.': 'Removed {name} from the team.',
  'Senin Kullanıcı ID\'n': 'Your user ID',
  'Bugün ({day}): {slots}': 'Today ({day}): {slots}',
  '{day} · {completed} bitti · {assigned} sırada':
      '{day} · {completed} completed · {assigned} upcoming',
  'Haftalık müsaitliğin kaydedildi.': 'Your weekly availability was saved.',
  'Müsaitlik kaydedilemedi: {error}': 'Could not save availability: {error}',
  'Görevi Düzenle': 'Edit task',
  'Yeni Grup Görevi': 'New group task',
  'Hızlı Etiketler': 'Quick tags',
  'Örn. Flutter, Sunum, Araştırma': 'e.g. Flutter, presentation, research',
  'Açıklama': 'Description',
  'Tamamlayan: {name}': 'Completed by: {name}',
  'Fotoğraf seçilemedi: {error}': 'Could not select photo: {error}',
  'Efor Puanı': 'Effort score',
  'Görev Puanı': 'Task rating',
  'Örn. Tezgah ve ocak silindi.': 'e.g. Wiped down the counter and stove.',
  'Fotoğraf Kanıtı (isteğe bağlı)': 'Photo evidence (optional)',
  'Galeriden Seç': 'Choose from gallery',
  'Kamera': 'Camera',
  'Tertemiz': 'Spotless',
  'Hızlı': 'Quick',
  'Özenli': 'Careful',
  'Yardımlaşma': 'Helpful',
  'Eksik Kaldı': 'Incomplete',
  'İş Yükü Dağılımı': 'Workload distribution',
  '{count} aktif görev · {effort} toplam efor':
      '{count} active tasks · {effort} total effort',
  'Henüz üye verisi yok.': 'No member data yet.',
  'Haftalık Müsaitlik': 'Weekly availability',
  'Sıra dağıtımı müsait dilimlerine göre yapılır.':
      'Turn assignment is based on available time slots.',
  '{count} dilim': '{count} slots',
  'Çar': 'Wed',
  'Pzt': 'Mon',
  'Sal': 'Tue',
  'Per': 'Thu',
  'Cum': 'Fri',
  'Cmt': 'Sat',
  'Paz': 'Sun',
  'Çarşamba': 'Wednesday',
  'Proje mimarisi ve görev dağılımı':
      'Plan project architecture and distribute tasks',
  'Haftalık ilerleme raporu ve test': 'Weekly progress report and testing',
  'Toplantı notlarını özetle': 'Summarize meeting notes',
  'Kaynak araştırması ve literatür özeti':
      'Research sources and summarize the literature',
  'Sunum slaytlarını hazırla': 'Prepare presentation slides',
  'Taslak yazım kontrolü': 'Proofread the draft',
  'Bulaşıkları yıka': 'Wash the dishes',
  'Çöpleri çıkar': 'Take out the trash',
  'Mutfağı temizle': 'Clean the kitchen',
  'Etkinlik mekanı ve takvim planı': 'Plan the event venue and schedule',
  'Duyuru paylaşımı yap': 'Share an announcement',
  'Katılımcı listesi kontrolü': 'Check the attendee list',
  'Haftalık planlama toplantısı': 'Weekly planning meeting',
  'Açık görevleri gözden geçir': 'Review open tasks',
  'Ev işlerinde düzenli ve sorumluluk sahibiyim.':
      'I am organized and responsible with household chores.',
  'Görevleri ve ekip sıralamasını düzenli takip ederim.':
      'I keep track of tasks and team turns.',
  'Ortak işlerde sıramı aksatmam.':
      'I stay on top of my turn for shared tasks.',
  'Haftalık planlama & kontrol': 'Weekly planning & review',
  'Ortak alanı düzenle': 'Tidy the shared space',
  'Tamamlayan:': 'Completed by:',
  'Sıra:': 'Turn:',
  'Mevcut': 'Current',
  'Kopyala': 'Copy',
  'Yenile': 'Refresh',
  'Sen': 'You',
  'Bilgilerim': 'My details',
  'Grup Davet Kodu': 'Group invite code',
  'Ad Soyad': 'Full name',
  'Sunum': 'Presentations',
  'Yazar': 'Writer',
  'Yorumlar ({count})': 'Comments ({count})',
  '"{group}" ekibine katıldın!': 'You joined the team "{group}"!',
  '"{name}" grubuna katıldın.': 'You joined the group "{name}".',
  '{role} · ID: {code}': '{role} · ID: {code}',
  '{role} · ID: {code} · {rating}': '{role} · ID: {code} · {rating}',
  '{role} · ID: {code} · {average} ★ ({count})':
      '{role} · ID: {code} · {average} ★ ({count})',
  '{title} · {difficulty} ({effort} efor)':
      '{title} · {difficulty} ({effort} effort)',
  '{assignee} · {difficulty} ({effort} efor)':
      '{assignee} · {difficulty} ({effort} effort)',
  '{difficulty} ({effort} efor)': '{difficulty} ({effort} effort)',
  '{difficulty} ({effort} efor) · {note}':
      '{difficulty} ({effort} effort) · {note}',
  '{difficulty} · {effort} Efor': '{difficulty} · {effort} effort',
  'Zorluk / Efor ({difficulty})': 'Difficulty / effort ({difficulty})',
  '{name}: {effort} efor': '{name}: {effort} effort',
  '{name} Puanla': 'Rate {name}',
  'Rol': 'Role',
  'İş yükü': 'Workload',
  'Efor': 'Effort',
  'puan': 'rating',
  'Türkçe': 'Turkish',
  'English': 'English',
  'Kısayollar': 'Shortcuts',
  'Hazır Listeler': 'Preset Lists',
  'Hazır Görev Listeleri': 'Preset Task Lists',
  'Seçtiğin listedeki görevler zorluk puanına göre sıraya eklenir.':
      'Tasks in your chosen list are added to the rotation by effort.',
  'Ev Düzeni': 'Home Routine',
  'Bulaşık, çöp, mutfak ve ortak alışveriş':
      'Dishes, trash, kitchen, and shared shopping',
  'Kod inceleme, rapor, test ve sunum':
      'Code review, reports, testing, and presentations',
  'Hafta Sonu Bakımı': 'Weekend Cleaning',
  'Buzdolabı, fırın ve genel temizlik': 'Fridge, oven, and general cleaning',
  'Dağılım': 'Analytics',
  'Gecikenler': 'Overdue',
  'Takvim': 'Calendar',
  'Görev Takvimi': 'Task Calendar',
  'Bu tarihte planlanmış görev yok.': 'No tasks scheduled for this date.',
  'Sırala': 'Sort',
  'Varsayılan Sıra': 'Default order',
  'Zorluğa Göre (5→1)': 'By difficulty (5→1)',
  'Son Tarihe Göre': 'By due date',
  'Asistan': 'Assistant',
  'Doğrulama Testi': 'Verification Test',
  'Asistan Doğrulama Testi': 'Assistant Verification Test',
  '30 soruluk otomatik doğrulama seti': '30-question automated verification suite',
  'Tekrar Çalıştır': 'Run Again',
  'Kategori Bazlı Başarı': 'Accuracy by Category',
  'Soru Detayları': 'Question Details',
  'Geri bildirimin kaydedildi.': 'Your feedback was saved.',
  'Görev devri (Takas)': 'Hand over task (Swap)',
  'Alt adımlar (Checklist)': 'Subtasks (Checklist)',
  'Geri Al': 'Undo',
  'Rapor': 'Report',
  'Haftalık Özet': 'Weekly Summary',
  'Üye Bazlı İş Yükü & Performans': 'Workload & Performance by Member',
  'Metni Kopyala': 'Copy Text',
  'Raporu Paylaş': 'Share Report',
  'Geçmişi CSV Kopyala': 'Copy History as CSV',
  'Haftalık rapor panoya kopyalandı.': 'Weekly report copied to clipboard.',
  'Geçmiş denetim kaydı (CSV) panoya kopyalandı.':
      'Audit history (CSV) copied to clipboard.',
  'Ekip yükü dengeli': 'Team workload is balanced',
  'Hafif yük dengesizliği var': 'Slight workload imbalance',
  'Acil dengeleme önerilir': 'Rebalancing recommended',
  'Son 7 Gün Aktivite Grafiği': 'Last 7 Days Activity',
  'Üye Efor Payı': 'Member Effort Share',
  'Sıraları Dengele': 'Balance Turns',
  'Haftalık Raporu Aç & Paylaş': 'Open & Share Weekly Report',
  'KVKK & Veri Gizliliği': 'KVKK & Data Privacy',
  'Veri gizliliği, maskeleme ve dışa aktarım':
      'Data privacy, masking, and export',
  'KVKK Aydınlatma Metni': 'KVKK Privacy Notice',
  'KVKK Aydınlatma Metnini Oku': 'Read KVKK Privacy Notice',
  'Anladım': 'Got it',
  '6698 Sayılı Kanun · Anonim AI & Veri Hakları':
      'Law No. 6698 · Anonymous AI & Data Rights',
  'Veri Maskeleme Önizlemesi': 'Data Masking Preview',
  '7 Günlük Fotoğraf Kanıtı Temizliği': '7-Day Proof Photo Cleanup',
  'Yüklenen görev kanıt fotoğrafları 7 gün sonra otomatik temizlenir.':
      'Uploaded proof photos are automatically deleted after 7 days.',
  'Owner-Based Firestore İzolasyonu': 'Owner-Based Firestore Isolation',
  'Kişisel çalışma alanın sadece sana, özel gruplar sadece üyelere açıktır.':
      'Your personal workspace is private to you; private groups are members-only.',
  'Aydınlatma Metni': 'Privacy Notice',
  'Verimi İndir (JSON)': 'Export My Data (JSON)',
  'KVKK Madde 11: Hesabımı ve Verilerimi Sil':
      'KVKK Art. 11: Delete My Account & Data',
  'KVKK veri dışa aktarımı (JSON) panoya kopyalandı.':
      'KVKK data export (JSON) copied to clipboard.',
  'Yardım & Geri Bildirim': 'Help & Feedback',
  'Sık sorulan sorular ve öneri gönder': 'FAQ and send suggestions',
  'Sık Sorulan Sorular': 'Frequently Asked Questions',
  'Hata Bildir veya Öneri Gönder': 'Report a Bug or Send Feedback',
  'Kısaca yazabilirsin...': 'Write a short message...',
  'Geri Bildirim Gönder': 'Send Feedback',
  'Geri bildirimin alındı ve panoya kopyalandı. Teşekkürler!':
      'Feedback received and copied to clipboard. Thank you!',
  'İzinli İşaretle': 'Mark On Leave',
  'İzinden Dön': 'Return from Leave',
  'İzin sebebi (isteğe bağlı)': 'Leave reason (optional)',
  'Örn. Sınav haftası, şehir dışındayım': 'e.g. Exam week, out of town',
  'Önerilen Projeler · Puan ve beceri uyumuna göre':
      'Recommended Projects · By rating and skill match',
  '{count}g': '{count}d',
  'Örnek Üye': 'Sample Member',
  'Push Bildirimleri (FCM)': 'Push Notifications (FCM)',
  'Sıra hatırlatmaları aktif': 'Turn reminders active',
  'Push bildirimleri kapalı': 'Push notifications off',
  'Bugün son gün': 'Due today',
  'Yarın': 'Tomorrow',
  '{count} gün gecikti': '{count}d overdue',
  '{count} gün kaldı': '{count}d left',
};
