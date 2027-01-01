import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sira_kimde/app_localization.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('translates interpolated messages and preserves dynamic values', () {
    final localizations = AppLocalizations(const Locale('en'));

    expect(
      localizations.text('Sıradaki görev:\nBulaşık'),
      'Your next task:\nBulaşık',
    );
    expect(
      localizations.text(
        'Sıra Kimde? "My Team" (Project Team) ekibine katıl! Davet kodu: A1B2C3',
      ),
      'Join "My Team" (Project Team) on Whose Turn! Invite code: A1B2C3',
    );
    expect(localizations.text('Sıra Kimde?'), 'Whose Turn?');
  });

  test('translates remaining group labels and dynamic task details', () {
    final localizations = AppLocalizations(const Locale('en'));

    expect(localizations.text('Grup Davet Kodu'), 'Group invite code');
    expect(localizations.text('Yorumlar (3)'), 'Comments (3)');
    expect(
      localizations.text('Bugün (Mon): Morning, Evening'),
      'Today (Mon): Morning, Evening',
    );
    expect(localizations.text('Easy · 2 Efor'), 'Easy · 2 effort');
    expect(localizations.text('Alex: 0 efor'), 'Alex: 0 effort');
    expect(localizations.text('Koyu Mod'), 'Dark mode');
    expect(
      localizations.text('Push Bildirimleri (FCM)'),
      'Push Notifications (FCM)',
    );
    expect(localizations.text('Bugün son gün'), 'Due today');
    expect(localizations.text('2 gün gecikti'), '2d overdue');
    expect(localizations.text('4 gün kaldı'), '4d left');
  });

  test('loads and persists the selected language', () async {
    SharedPreferences.setMockInitialValues({});
    await loadSavedAppLocale();
    expect(appLocale.value, isNull);

    await setAppLocale('en');
    expect(appLocale.value, const Locale('en'));

    appLocale.value = null;
    await loadSavedAppLocale();
    expect(appLocale.value, const Locale('en'));

    await setAppLocale(null);
    expect(appLocale.value, isNull);
  });
}
