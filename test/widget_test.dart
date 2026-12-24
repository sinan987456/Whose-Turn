import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sira_kimde/analytics_dashboard_sheet.dart';
import 'package:sira_kimde/app_theme.dart';
import 'package:sira_kimde/authentication.dart';
import 'package:sira_kimde/group_service.dart';
import 'package:sira_kimde/kvkk_privacy_sheet.dart';
import 'package:sira_kimde/main.dart';
import 'package:sira_kimde/state/app_controller.dart';
import 'package:sira_kimde/superapp_widgets.dart';

void main() {
  testWidgets('registration submits validated email and password', (
    WidgetTester tester,
  ) async {
    String? submittedEmail;
    String? submittedPassword;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {},
          onRegister: (email, password) async {
            submittedEmail = email;
            submittedPassword = password;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('auth-mode-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      ' user@example.com ',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'secure123');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submittedEmail, isNull);
    expect(
      find.text('Kayıt olmak için KVKK onayını işaretlemelisiniz.'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('auth-kvkk-checkbox')));
    await tester.tap(find.byKey(const Key('auth-kvkk-checkbox')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submittedEmail, 'user@example.com');
    expect(submittedPassword, 'secure123');
  });

  testWidgets('registration with display name passes trimmed name', (
    WidgetTester tester,
  ) async {
    String? submittedName;
    String? submittedEmail;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {},
          onRegister: (_, _) async {},
          onRegisterWithName: (displayName, email, password) async {
            submittedName = displayName;
            submittedEmail = email;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('auth-mode-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('auth-display-name')),
      '  Emre  ',
    );
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'emre@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'secure123');
    await tester.ensureVisible(find.byKey(const Key('auth-kvkk-checkbox')));
    await tester.tap(find.byKey(const Key('auth-kvkk-checkbox')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submittedName, 'Emre');
    expect(submittedEmail, 'emre@example.com');
  });

  testWidgets('invalid credentials are not submitted', (
    WidgetTester tester,
  ) async {
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {
            submitted = true;
          },
          onRegister: (_, _) async {
            submitted = true;
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(submitted, isFalse);
    expect(find.text('E-posta adresini girin.'), findsOneWidget);
    expect(find.text('Şifrenizi girin.'), findsOneWidget);
  });

  testWidgets('Firebase authentication errors are shown to the user', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {
            throw FirebaseAuthException(code: 'wrong-password');
          },
          onRegister: (_, _) async {},
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'user@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'password');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();

    expect(find.text('E-posta veya şifre hatalı.'), findsOneWidget);
  });

  testWidgets('superapp header, grid and bottom nav trigger callbacks', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);
    var centerTapped = false;
    var selectedTab = 0;
    var searched = '';
    var actionTapped = false;
    var settingsTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Column(
            children: [
              SuperAppHeader(
                searchController: searchCtrl,
                searchHint: 'Ara...',
                onSearchChanged: (v) => searched = v,
                modeLabel: 'Demo',
                avatarText: 'E',
                onAvatarTap: () {},
                onSignOut: () {},
                onInfo: () {},
                onSettings: () => settingsTapped = true,
              ),
              Expanded(
                child: ListView(
                  children: [
                    SuperAppPromoCarousel(
                      slides: [
                        SuperAppPromoSlide(
                          badge: 'CANLI',
                          title: 'İlk Kart',
                          subtitle: 'Açıklama',
                          ctaLabel: 'Git',
                          icon: Icons.bolt,
                          gradient: AppColors.magentaGradient,
                          onTap: () {},
                        ),
                      ],
                    ),
                    SuperAppQuickGrid(
                      title: 'Hayatı Kolaylaştıranlar',
                      actions: [
                        SuperAppQuickAction(
                          label: 'Görev Ekle',
                          icon: Icons.add_task_rounded,
                          color: AppColors.magenta,
                          onTap: () => actionTapped = true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: SuperAppBottomNav(
            currentTab: selectedTab,
            thirdTabLabel: 'Profil',
            thirdTabIcon: Icons.person_rounded,
            onSelectTab: (t) => selectedTab = t,
            onCenterAction: () => centerTapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('settings-button')));
    expect(settingsTapped, isTrue);

    await tester.enterText(find.byType(TextField), 'bulaşık');
    await tester.pump();
    await tester.tap(find.text('Görev Ekle'));
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.tap(find.text('Ekip'));
    await tester.pumpAndSettle();

    expect(searched, 'bulaşık');
    expect(actionTapped, isTrue);
    expect(centerTapped, isTrue);
    expect(selectedTab, 2);

    // Search clear button clears text and triggers callback
    await tester.tap(find.byKey(const Key('superapp-search-clear')));
    await tester.pump();
    expect(searched, '');
  });

  testWidgets('theme toggle switches between light and dark mode', (
    WidgetTester tester,
  ) async {
    appThemeMode.value = ThemeMode.light;
    addTearDown(() => appThemeMode.value = ThemeMode.light);

    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) => MaterialApp(
          theme: buildAppTheme(),
          darkTheme: buildDarkAppTheme(),
          themeMode: mode,
          home: Scaffold(
            body: Column(
              children: [
                SuperAppHeader(
                  searchController: searchCtrl,
                  searchHint: 'Ara...',
                  onSearchChanged: (_) {},
                  modeLabel: 'Demo',
                  avatarText: 'E',
                  onAvatarTap: () {},
                  onSignOut: () {},
                  onInfo: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(appThemeMode.value, ThemeMode.light);
    await tester.tap(find.byKey(const Key('theme-toggle-button')));
    await tester.pumpAndSettle();
    expect(appThemeMode.value, ThemeMode.dark);
  });

  test('generateUserCode returns deterministic WT-XXXXXX id per uid', () {
    final code1 = GroupService.generateUserCode('uid_emre_123');
    final code2 = GroupService.generateUserCode('uid_emre_123');
    final code3 = GroupService.generateUserCode('uid_sinan_456');

    expect(code1, startsWith('WT-'));
    expect(code1.length, 9);
    expect(code1, code2);
    expect(code1, isNot(code3));
  });

  test('AppController manages tabs, members, tasks, and model round-trips', () {
    final controller = AppController(enableFirebaseSync: false);
    addTearDown(controller.dispose);

    expect(controller.authReady, isTrue);
    expect(controller.isSignedIn, isFalse);
    expect(controller.currentTab, AppTab.tasks);

    controller.setTab(AppTab.groups);
    expect(controller.tabIndex, 4);

    controller.addMember(
      MemberProfile(
        name: 'Ayşe',
        memberId: 'WT-AYSE01',
        color: profileColors.first,
      ),
    );
    expect(controller.memberNames, contains('Ayşe'));

    final initialTasks = controller.tasks.length;
    controller.addTask(title: 'Çöpü çıkar', firstMember: 'Ayşe');
    expect(controller.tasks.length, initialTasks + 1);
    final added = controller.tasks.last;
    expect(added.currentMember, 'Ayşe');

    controller.completeTask(added, effortPoints: 2, rating: 5);
    expect(controller.totalCompleted, 1);
    expect(controller.history.first.task, 'Çöpü çıkar');
    expect(controller.history.first.rating, 5);

    final serializedTask = Task.fromMap('t1', added.toMap());
    expect(serializedTask.title, added.title);
    expect(serializedTask.turn, added.turn);

    final serializedHistory = HistoryEntry.fromMap(
      controller.history.first.toMap(),
    );
    expect(serializedHistory.member, 'Ayşe');
    expect(serializedHistory.effortPoints, 2);
  });

  testWidgets(
    'SiraKimdeApp renders AuthPage via AppRouterDelegate when signed out',
    (WidgetTester tester) async {
      final controller = AppController(enableFirebaseSync: false);
      addTearDown(controller.dispose);

      await tester.pumpWidget(SiraKimdeApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.byKey(const Key('auth-email')), findsOneWidget);
    },
  );

  testWidgets(
    'AddMemberByIdDialog finds a user by ID and adds them without manual ID assignment',
    (WidgetTester tester) async {
      MemberProfile? addedMember;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    addedMember = await showDialog<MemberProfile>(
                      context: context,
                      builder: (_) => AddMemberByIdDialog(
                        existingNames: const ['Emre'],
                        existingMemberIds: const {'WT-EMRE01'},
                        currentUid: 'uid_emre',
                        onLookupUser: (query) async {
                          if (query.trim().toUpperCase() == 'WT-SINAN9') {
                            return const UserDirectoryEntry(
                              uid: 'uid_sinan',
                              userCode: 'WT-SINAN9',
                              displayName: 'Sinan Yılmaz',
                              email: 'sinan@example.com',
                            );
                          }
                          return null;
                        },
                      ),
                    );
                  },
                  child: const Text('Aç'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Aç'));
      await tester.pumpAndSettle();

      // Wrong ID shows not-found error and keeps add button disabled.
      await tester.enterText(
        find.byKey(const Key('member-lookup-input')),
        'WT-YOK999',
      );
      await tester.tap(find.byKey(const Key('member-lookup-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('member-lookup-result')), findsNothing);
      expect(find.textContaining('bulunamadı'), findsOneWidget);

      // Real friend's ID finds their account and adds them with their own ID.
      await tester.enterText(
        find.byKey(const Key('member-lookup-input')),
        'WT-SINAN9',
      );
      await tester.tap(find.byKey(const Key('member-lookup-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('member-lookup-result')), findsOneWidget);
      expect(find.text('Sinan Yılmaz'), findsOneWidget);

      await tester.tap(find.byKey(const Key('member-lookup-add-button')));
      await tester.pumpAndSettle();

      expect(addedMember, isNotNull);
      expect(addedMember!.name, 'Sinan Yılmaz');
      expect(addedMember!.uid, 'uid_sinan');
      expect(addedMember!.memberId, 'WT-SINAN9');
    },
  );

  test('AppController template packs, turn transfer, and effort balancing work fairly', () {
    final controller = AppController(enableFirebaseSync: false);
    addTearDown(controller.dispose);

    controller.addMember(
      MemberProfile(
        name: 'Emre',
        memberId: 'WT-EMRE02',
        color: profileColors.first,
      ),
    );

    final added = controller.addTemplateTasks([
      (title: 'Fırın temizliği', category: 'Ev İşi'),
      (title: 'Çöpü çıkar', category: 'Ev İşi'),
      (title: 'PR inceleme', category: 'Proje'),
    ]);
    expect(added, 3);

    final ovenTask = controller.tasks.firstWhere(
      (t) => t.title == 'Fırın temizliği',
    );
    expect(ovenTask.effortPoints, 4);
    expect(ovenTask.category, 'Ev İşi');

    controller.assignTaskTurn(ovenTask, 'Emre');
    expect(ovenTask.currentMember, 'Emre');

    controller.completeTask(
      ovenTask,
      effortPoints: 5,
      rating: 5,
      note: 'Pırıl pırıl oldu',
      tags: const ['Tertemiz', 'Özenli'],
    );
    expect(controller.history.first.note, 'Pırıl pırıl oldu');
    expect(controller.history.first.tags, contains('Tertemiz'));
    expect(controller.memberEffortTotals()['Emre'], 5);

    controller.balanceTaskTurns();
    // Pending tasks should prioritize a teammate with lower cumulative effort than Emre.
    expect(ovenTask.currentMember, isNot('Emre'));
  });

  test('setAppThemeMode and loadSavedAppThemeMode persist theme choice', () async {
    SharedPreferences.setMockInitialValues({});
    appThemeMode.value = ThemeMode.light;
    addTearDown(() => appThemeMode.value = ThemeMode.light);

    await setAppThemeMode(ThemeMode.dark);
    expect(appThemeMode.value, ThemeMode.dark);

    appThemeMode.value = ThemeMode.light;
    await loadSavedAppThemeMode();
    expect(appThemeMode.value, ThemeMode.dark);
  });

  test('AppController rates teammate performance and blocks self-rating', () {
    final controller = AppController(enableFirebaseSync: false);
    addTearDown(controller.dispose);

    controller.addMember(
      MemberProfile(
        name: 'Sinan',
        memberId: 'WT-SINAN1',
        color: profileColors.first,
      ),
    );

    // Self-rating is rejected
    final selfRated = controller.rateMemberPerformance(
      targetMemberName: 'Sinan',
      raterName: 'Sinan',
      stars: 5,
    );
    expect(selfRated, isFalse);

    // Peer rating succeeds and updates profile average
    final ok = controller.rateMemberPerformance(
      targetMemberName: 'Sinan',
      raterName: controller.primaryUserName,
      stars: 5,
      tags: const ['Güvenilir', 'Hızlı'],
      comment: 'Çok düzenli çalışıyor',
    );
    expect(ok, isTrue);

    final sinan = controller.getMemberProfile('Sinan');
    expect(sinan.averagePerformanceRating, 5.0);
    expect(sinan.performanceRatingCount, 1);
    expect(sinan.performanceRatings.first.comment, 'Çok düzenli çalışıyor');
  });

  testWidgets('forgot password dialog sends trimmed email to onResetPassword', (
    WidgetTester tester,
  ) async {
    String? resetEmail;

    await tester.pumpWidget(
      MaterialApp(
        home: AuthPage(
          onSignIn: (_, _) async {},
          onRegister: (_, _) async {},
          onResetPassword: (email) async {
            resetEmail = email;
          },
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      '  emre@example.com  ',
    );
    await tester.tap(find.byKey(const Key('auth-forgot-password')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('auth-reset-email-input')), findsOneWidget);
    await tester.tap(find.byKey(const Key('auth-reset-submit')));
    await tester.pumpAndSettle();

    expect(resetEmail, 'emre@example.com');
  });

  test('AppController tracks streaks and advances recurring task due dates', () {
    final controller = AppController(enableFirebaseSync: false);
    addTearDown(controller.dispose);

    final startDue = DateTime(2026, 12, 22, 18, 0);
    controller.addTask(
      title: 'Haftalık çöp',
      firstMember: controller.primaryUserName,
      recurrence: 'weekly',
      dueDate: startDue,
    );

    final recurring = controller.tasks.last;
    expect(recurring.recurrence, 'weekly');
    expect(recurring.dueDate, startDue);

    controller.completeTask(recurring, effortPoints: 1, rating: 5);
    expect(recurring.dueDate, startDue.add(const Duration(days: 7)));
    expect(controller.currentStreakDays(), greaterThanOrEqualTo(1));
    expect(controller.weeklyCompletedCount(), 1);
  });

  test('buildKvkkDataExportJson produces KVKK Article 11 export with AI masking metadata', () {
    final jsonText = buildKvkkDataExportJson(
      displayName: 'Emre',
      email: 'emre@example.com',
      userCode: 'WT-ABC123',
      completedTasks: 4,
      totalEffort: 12,
      activeTaskTitles: const ['Fırın temizliği'],
    );

    expect(jsonText, contains('6698 Sayılı KVKK'));
    expect(jsonText, contains('WT-ABC123'));
    expect(jsonText, contains('"realNameSentToAiApi": false'));
    expect(jsonText, contains('"proofPhotoRetentionDays": 7'));
    expect(jsonText, contains('Fırın temizliği'));
  });

  test('AppController handles leave mode, task handover audit, subtasks, weekly report, CSV, and badges', () {
    final controller = AppController(enableFirebaseSync: false);
    addTearDown(controller.dispose);

    controller.addMember(
      MemberProfile(
        name: 'Sinan',
        color: profileColors[1],
        role: 'Backend Geliştirici',
      ),
    );
    final task = controller.tasks.first;
    final originalAssignee = task.currentMember;
    final target = originalAssignee == 'Sinan'
        ? controller.primaryUserName
        : 'Sinan';

    // Formal handover / swap creates an audit log entry without inflating completions/streaks
    final swapped = controller.swapTaskWith(
      task,
      target,
      reason: 'Sınav haftası',
    );
    expect(swapped, isTrue);
    expect(task.currentMember, target);
    expect(controller.history.first.task, contains('[Devir]'));
    expect(controller.history.first.note, 'Sınav haftası');
    expect(controller.totalCompleted, 0);
    expect(controller.weeklyCompletedCount(), 0);
    expect(controller.currentStreakDays(), 0);

    // Subtasks
    controller.addSubtask(task, 'Malzemeleri hazırla');
    expect(task.subtasks.length, 1);
    controller.toggleSubtask(task, 0);
    expect(task.completedSubtasksCount, 1);

    // Leave mode skips on-leave member during turn balancing, completeTask, and skipTaskTurn
    final onLeave = controller.toggleMemberLeave(target, reason: 'Sınav haftası');
    expect(onLeave, isTrue);
    expect(controller.getMemberProfile(target).leaveReason, 'Sınav haftası');
    expect(controller.suggestFairestAssignee(), isNot(target));
    controller.completeTask(task, effortPoints: 2);
    expect(task.currentMember, isNot(target));
    controller.skipTaskTurn(task);
    expect(task.currentMember, isNot(target));

    // Weekly report & CSV audit export
    final report = controller.buildWeeklySummaryReport(workspaceName: 'Ekip 01');
    expect(report, contains('HAFTALIK ADALET'));
    expect(report, contains('Ekip 01'));
    expect(report, contains('[İzinli: Sınav haftası]'));

    final csv = controller.buildHistoryCsvExport();
    expect(csv, contains('Tarih,Gorev,Uye,Efor,Puan,Etiketler,Not'));
    expect(csv, contains('[Devir]'));

    // 7-day activity chart returns 7 day buckets
    final bars = computeLast7DaysActivity(controller);
    expect(bars.length, 7);

    // Comments, Undo delete, profile photo, and admin role
    controller.addTaskComment(task, author: 'Emre', text: 'Deterjan aldım');
    expect(task.comments.length, 1);
    expect(task.comments.first.text, 'Deterjan aldım');

    final countBeforeDelete = controller.tasks.length;
    controller.deleteTask(task);
    expect(controller.tasks.length, countBeforeDelete - 1);
    controller.restoreTask(task, 0);
    expect(controller.tasks.length, countBeforeDelete);

    controller.updateMemberPhoto('Sinan', 'AQID');
    expect(controller.getMemberProfile('Sinan').photoBase64, 'AQID');
    expect(controller.toggleMemberAdmin('Sinan'), isTrue);
    expect(controller.getMemberProfile('Sinan').isAdmin, isTrue);
  });
}
