import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'ai_chatbot_service.dart';
import 'ai_chatbot_sheet.dart';
import 'ai_recommendation_service.dart';
import 'analytics_dashboard_sheet.dart';
import 'app_localization.dart';
import 'app_theme.dart';
import 'authentication.dart';
import 'complete_task_sheet.dart';
import 'feedback_faq_sheet.dart';
import 'firebase_options.dart';
import 'group_service.dart';
import 'group_sync_service.dart';
import 'group_workspace.dart';
import 'groups.dart';
import 'kvkk_privacy_sheet.dart';
import 'models/chore_models.dart';
import 'notifications_sheet.dart';
import 'onboarding_page.dart';
import 'push_notification_service.dart';
import 'router/app_router.dart';
import 'state/app_controller.dart';
import 'superapp_widgets.dart';
import 'task_calendar_sheet.dart';
import 'task_effort.dart';
import 'weekly_report_sheet.dart';

export 'models/chore_models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  await loadSavedAppLocale();
  await loadSavedAppThemeMode();
  await PushNotificationService.instance.loadPreference();
  await GroupSyncService.loadSavedGeminiApiKey();
  runApp(const SiraKimdeApp());
}

class SiraKimdeApp extends StatefulWidget {
  const SiraKimdeApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<SiraKimdeApp> createState() => _SiraKimdeAppState();
}

class _SiraKimdeAppState extends State<SiraKimdeApp> {
  late final bool _ownsController = widget.controller == null;
  late final AppController _controller = widget.controller ?? AppController();
  late final AppRouteParser _routeParser = AppRouteParser();
  late final AppRouterDelegate _routerDelegate = AppRouterDelegate(
    controller: _controller,
    loadingBuilder: (_) => Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.magentaGradient),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 56),
              SizedBox(height: 12),
              Text(
                'Sıra Kimde?',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 18),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    errorBuilder: (errorContext, error) => Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            errorContext.tr('Oturum durumu alınamadı: $error'),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
    authBuilder: (_) => AuthPage(
      onSignIn: _controller.signInWithEmail,
      onRegister: _controller.registerWithEmail,
      onRegisterWithName: (displayName, email, password) => _controller
          .registerWithEmail(email, password, displayName: displayName),
      onResetPassword: _controller.sendPasswordResetEmail,
    ),
    homeBuilder: (_) => HomePage(controller: _controller),
  );

  @override
  void dispose() {
    _routerDelegate.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale?>(
      valueListenable: appLocale,
      builder: (context, locale, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) {
          return MaterialApp.router(
            debugShowCheckedModeBanner: false,
            title: 'Sıra Kimde?',
            locale: locale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildAppTheme(),
            darkTheme: buildDarkAppTheme(),
            themeMode: mode,
            routerDelegate: _routerDelegate,
            routeInformationParser: _routeParser,
          );
        },
      ),
    );
  }
}

class ChoreRepository {
  ChoreRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference tasksRef(String groupId) =>
      _db.collection('groups').doc(groupId).collection('tasks');

  CollectionReference historyRef(String groupId) =>
      _db.collection('groups').doc(groupId).collection('history');

  Future<void> addTask({
    required String groupId,
    required String title,
    required List<String> members,
    int effortPoints = 1,
  }) async {
    await tasksRef(groupId).add({
      'title': title,
      'members': members,
      'turn': 0,
      'completedCount': 0,
      'effortPoints': effortPoints,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTask(String groupId, String taskId) =>
      tasksRef(groupId).doc(taskId).delete();

  Future<void> skipTurn({
    required String groupId,
    required String taskId,
  }) async {
    await _db.runTransaction((tx) async {
      final ref = tasksRef(groupId).doc(taskId);
      final snap = await tx.get(ref);
      final data = snap.data() as Map<String, dynamic>?;
      if (data == null) return;
      final members = (data['members'] as List<dynamic>? ?? const []);
      if (members.isEmpty) return;
      final turn = (data['turn'] as int?) ?? 0;
      tx.update(ref, {'turn': (turn + 1) % members.length});
    });
  }

  Future<void> completeTaskTx({
    required String groupId,
    required String taskId,
    required String taskTitle,
    required String completedBy,
    required int effortPoints,
    int? rating,
  }) async {
    final taskRef = tasksRef(groupId).doc(taskId);
    final logRef = historyRef(groupId).doc();

    await _db.runTransaction((tx) async {
      final snap = await tx.get(taskRef);
      final data = snap.data() as Map<String, dynamic>?;
      if (data == null) return;
      final members = (data['members'] as List<dynamic>? ?? const []);
      if (members.isEmpty) return;
      final turn = (data['turn'] as int?) ?? 0;
      final completedCount = (data['completedCount'] as int?) ?? 0;

      tx.update(taskRef, {
        'turn': (turn + 1) % members.length,
        'completedCount': completedCount + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.set(logRef, {
        'task': taskTitle,
        'member': completedBy,
        'effortPoints': effortPoints,
        'rating': rating,
        'time': FieldValue.serverTimestamp(),
      });
    });
  }
}

class HomePage extends StatefulWidget {
  const HomePage({required this.controller, super.key});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ChoreRepository _repo = ChoreRepository();
  final GlobalKey<GroupWorkspaceViewState> _workspaceKey =
      GlobalKey<GroupWorkspaceViewState>();
  final TextEditingController _searchController = TextEditingController();
  String _taskFilter = 'all';
  String _taskSort = 'default';
  String _historyMemberFilter = 'all';
  String _teamSkillFilter = '';

  AppController get _ctrl => widget.controller;
  User? get _user => _ctrl.user;
  int get _tab => _ctrl.tabIndex;
  String? get _activeGroupId => _ctrl.activeGroupId;
  String get _searchQuery => _ctrl.searchQuery;
  String get _primaryUserName => _ctrl.primaryUserName;
  String get _activeProfileName => _ctrl.activeProfileName;
  String get _myUserCode => _ctrl.myUserCode;
  List<MemberProfile> get _members => _ctrl.members;
  List<String> get _memberNames => _ctrl.memberNames;
  List<Task> get _tasks => _ctrl.tasks;
  List<HistoryEntry> get _history => _ctrl.history;
  int get _totalCompleted => _ctrl.totalCompleted;
  MemberProfile get _activeProfile => _ctrl.activeProfile;

  @override
  void initState() {
    super.initState();
    if (_ctrl.enableFirebaseSync) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final seen = await hasSeenOnboarding();
        if (!seen && mounted) {
          await showOnboardingModal(context);
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  MemberProfile _getMemberProfile(String name) => _ctrl.getMemberProfile(name);

  Future<void> _completeTaskWithRating(Task task) async {
    if (task.members.isEmpty) return;
    final person = task.currentMember;
    final result = await showCompleteTaskSheet(
      context,
      taskTitle: task.title,
      memberName: person,
      initialEffort: task.effortPoints,
    );
    if (result == null || !mounted) return;

    final groupId = _activeGroupId;
    if (groupId != null && task.id != null) {
      await _repo.completeTaskTx(
        groupId: groupId,
        taskId: task.id!,
        taskTitle: task.title,
        completedBy: person,
        effortPoints: result.effortPoints,
        rating: result.rating,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              '$person görevi tamamladı (${result.rating}★, ${result.effortPoints} efor).',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _ctrl.completeTask(
      task,
      effortPoints: result.effortPoints,
      rating: result.rating,
      note: result.note,
      tags: result.tags,
    );

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr(
            '$person görevi tamamladı. Sıra ${task.currentMember} kişisinde!',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _fairestSuggestedMember() {
    if (_members.isEmpty) return '';
    final loads = _ctrl.memberEffortTotals();
    var best = _members.first.name;
    var bestLoad = loads[best] ?? 0;
    for (final m in _members) {
      final load = loads[m.name] ?? 0;
      if (load < bestLoad) {
        bestLoad = load;
        best = m.name;
      }
    }
    return best;
  }

  Future<void> _showAddTaskDialog() async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('Lütfen önce ekibe en az bir kişi ekleyin.'),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _AddTaskDialog(
        members: _memberNames,
        suggestedMember: _fairestSuggestedMember(),
      ),
    );

    if (result != null) {
      final order = [..._memberNames];
      final first = result['member'] as String;
      order.remove(first);
      order.insert(0, first);
      final title = result['title'] as String;
      final effort =
          (result['effortPoints'] as int?) ?? suggestTaskEffort(title);
      final category = (result['category'] as String?) ?? 'Genel';
      final note = (result['note'] as String?) ?? '';
      final dueDate = result['dueDate'] as DateTime?;
      final recurrence = (result['recurrence'] as String?) ?? 'none';

      final groupId = _activeGroupId;
      if (groupId != null) {
        await _repo.addTask(
          groupId: groupId,
          title: title,
          members: order,
          effortPoints: effort,
        );
        return;
      }

      _ctrl.addTask(
        title: title,
        firstMember: first,
        effortPoints: effort,
        category: category,
        note: note,
        dueDate: dueDate,
        recurrence: recurrence,
      );
    }
  }

  Future<void> _showAddMemberDialog() async {
    final newMember = await showDialog<MemberProfile>(
      context: context,
      builder: (context) => AddMemberByIdDialog(
        existingNames: _memberNames,
        existingMemberIds: _members
            .map((m) => m.memberId.toUpperCase())
            .toSet(),
        existingUids: _members.map((m) => m.uid).whereType<String>().toSet(),
        currentUid: _user?.uid,
        onLookupUser: _ctrl.findUserByIdOrEmail,
      ),
    );

    if (newMember != null) {
      _ctrl.addMember(newMember);
    }
  }

  void _showProfileBottomSheet(MemberProfile member) {
    final waitingTasks = _tasks
        .where((t) => t.currentMember == member.name)
        .toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _MemberProfileSheet(
        member: member,
        completedCount: _history.where((h) => h.member == member.name).length,
        activeTurnCount: waitingTasks.length,
        totalTeamMembers: _members.length,
        memberHistory: _history.where((h) => h.member == member.name).toList(),
        waitingTasks: waitingTasks,
        onTapCompleted: () => _showDemoHistorySheet(
          title: '${member.name} · Tamamlanan Görevler',
          entries: _history.where((h) => h.member == member.name).toList(),
        ),
        onTapWaiting: () => _showDemoTasksSheet(
          title: '${member.name} · Sıradaki Görevler',
          tasks: waitingTasks,
          emptyText: '${member.name} için sırada bekleyen görev yok.',
        ),
        onEdit: () async {
          Navigator.pop(context);
          _editMemberProfile(member);
        },
        onRate: member.name == _activeProfileName
            ? null
            : () {
                Navigator.pop(context);
                _showRateMemberDialog(member);
              },
        onDelete: _members.length > 1
            ? () {
                Navigator.pop(context);
                _removeMember(member.name);
              }
            : null,
        timeLabel: _timeLabel,
      ),
    );
  }

  Future<void> _showRateMemberDialog(MemberProfile member) async {
    var stars = 5;
    final selectedTags = <String>{};
    final commentCtrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('${member.name} · Performans Puanla')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctx.tr('Ekip arkadaşının görev performansını puanla:'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkSecondary(ctx),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final value = index + 1;
                    return IconButton(
                      onPressed: () => setLocal(() => stars = value),
                      icon: Icon(
                        value <= stars
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: AppColors.warning,
                        size: 32,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: performanceRatingTags.map((tag) {
                    final active = selectedTags.contains(tag);
                    return FilterChip(
                      label: Text(ctx.tr(tag)),
                      selected: active,
                      onSelected: (v) => setLocal(() {
                        if (v) {
                          selectedTags.add(tag);
                        } else {
                          selectedTags.remove(tag);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: commentCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: ctx.tr('Kısa yorum (isteğe bağlı)'),
                    hintText: ctx.tr('Örn. Görevlerini zamanında ve özenli yapıyor.'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Vazgeç')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Puanı Kaydet')),
            ),
          ],
        ),
      ),
    );

    final comment = commentCtrl.text.trim();
    commentCtrl.dispose();
    if (submitted == true && mounted) {
      final ok = _ctrl.rateMemberPerformance(
        targetMemberName: member.name,
        raterName: _activeProfileName,
        stars: stars,
        tags: selectedTags.toList(),
        comment: comment,
      );
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('${member.name} için $stars★ performans puanı kaydedildi.'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openDemoAiChatbot() {
    final efforts = _ctrl.memberEffortTotals();
    final contextData = ChatbotContextData(
      workspaceName: context.tr('Kişisel Çalışma Alanı'),
      members: _members
          .map(
            (m) => ChatbotMemberSnapshot(
              name: m.name,
              role: m.role,
              skills: m.skills,
              completedTasks: _history.where((h) => h.member == m.name).length,
              totalEffort: efforts[m.name] ?? 0,
              performanceAverage: m.averagePerformanceRating,
              performanceRatingCount: m.performanceRatingCount,
            ),
          )
          .toList(),
      tasks: _tasks
          .map(
            (t) => ChatbotTaskSnapshot(
              title: t.title,
              currentAssignee: t.currentMember,
              effortPoints: t.effortPoints,
              category: t.category,
            ),
          )
          .toList(),
      history: _history
          .map(
            (h) => ChatbotHistorySnapshot(
              taskTitle: h.task,
              memberName: h.member,
              effortPoints: h.effortPoints,
              completedAt: h.time,
              rating: h.rating,
              tags: h.tags,
              note: h.note,
            ),
          )
          .toList(),
    );
    showAiChatbotSheet(
      context,
      contextData: contextData,
      geminiApiKey: GroupSyncService.geminiApiKey.value,
      onConfigureApiKey: _configureDemoGeminiApiKey,
      onBalanceTurns: _ctrl.balanceTaskTurns,
      actions: ChatbotActionCallbacks(
        onCreateTask: ({
          required String title,
          String? assignee,
          int? effort,
          String? category,
        }) async {
          final target = (assignee != null && _memberNames.contains(assignee))
              ? assignee
              : _ctrl.suggestFairestAssignee();
          final eff = effort ?? suggestTaskEffort(title);
          final cat = category ?? analyzeTaskEffort(title).suggestedCategory;
          _ctrl.addTask(
            title: title,
            firstMember: target,
            effortPoints: eff,
            category: cat,
          );
          return 'Tamam! "$title" ($eff/5 efor · $cat) eklendi ve $target üzerine atandı.';
        },
        onReassignTask: ({
          required String taskTitle,
          required String targetMember,
          String reason = '',
        }) async {
          final lower = taskTitle.toLowerCase();
          final matches = _tasks
              .where((t) => t.title.toLowerCase().contains(lower) || lower.contains(t.title.toLowerCase()))
              .toList();
          if (matches.isEmpty) {
            return '"$taskTitle" adında aktif görev bulunamadı.';
          }
          final task = matches.first;
          final ok = _ctrl.swapTaskWith(task, targetMember, reason: reason);
          return ok
              ? 'Tamam! "${task.title}" görevi $targetMember kişisine devredildi.'
              : '"${task.title}" zaten $targetMember üzerinde.';
        },
        onCompleteTask: ({required String taskTitle}) async {
          final lower = taskTitle.toLowerCase();
          final matches = _tasks
              .where((t) => t.title.toLowerCase().contains(lower) || lower.contains(t.title.toLowerCase()))
              .toList();
          if (matches.isEmpty) {
            return '"$taskTitle" adında aktif görev bulunamadı.';
          }
          final task = matches.first;
          final whoDid = task.currentMember;
          final nextMember = _ctrl.completeTask(
            task,
            effortPoints: task.effortPoints,
          );
          return 'Tamam! "${task.title}" ($whoDid) tamamlandı; yeni sıra: ${nextMember ?? '-'}.';
        },
        onBalanceTurns: () async {
          final changed = _ctrl.balanceTaskTurns();
          return changed > 0
              ? 'Tamam! $changed görevin sırası en düşük efor yüküne göre adil şekilde dengelendi.'
              : 'Görev sıraları zaten en dengeli durumda.';
        },
        onSetMemberLeave: ({
          required String memberName,
          required bool onLeave,
          String reason = '',
        }) async {
          final profile = _getMemberProfile(memberName);
          if (profile.isOnLeave == onLeave) {
            return onLeave
                ? '$memberName zaten izinli görünüyor.'
                : '$memberName zaten aktif durumda.';
          }
          _ctrl.toggleMemberLeave(profile.name, reason: reason);
          return onLeave
              ? 'Tamam! ${profile.name} izinli olarak işaretlendi ve bekleyen sıralar yeniden dengelendi.'
              : 'Tamam! ${profile.name} tekrar aktif göreve açıldı.';
        },
      ),
    );
  }

  Future<void> _configureDemoGeminiApiKey() async {
    var draft = GroupSyncService.geminiApiKey.value;
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Gemini AI API Anahtarı')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tr(
                'Ücretsiz Google AI Studio anahtarını girersen asistan her soruna Gemini ile doğal ve kısa cevap verir. Anahtar yalnızca bu cihazda saklanır.',
              ),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: draft,
              obscureText: true,
              onChanged: (v) => draft = v,
              decoration: const InputDecoration(
                labelText: 'GEMINI_API_KEY',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tr('İptal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, draft.trim()),
            child: Text(ctx.tr('Kaydet')),
          ),
        ],
      ),
    );
    if (updated == null || !mounted) return;
    await GroupSyncService.saveGeminiApiKey(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updated.isEmpty
              ? context.tr('Gemini API anahtarı temizlendi; yerel asistan aktif.')
              : context.tr('Gemini AI anahtarı kaydedildi.'),
        ),
      ),
    );
  }

  void _showDemoTasksSheet({
    required String title,
    required List<Task> tasks,
    required String emptyText,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ctx.tr(title),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      ctx.tr(emptyText),
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: tasks.length,
                    itemBuilder: (_, index) {
                      final task = tasks[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.effortBg(
                              task.effortPoints,
                            ),
                            child: Text(
                              '${task.effortPoints}',
                              style: TextStyle(
                                color: AppColors.effortFg(task.effortPoints),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            ctx.tr(task.title),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            ctx.tr(
                              'Sıra: ${task.currentMember} · ${effortDifficultyLabel(task.effortPoints)}',
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _completeTaskWithRating(task);
                            },
                            child: Text(ctx.tr('Tamamla')),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDemoHistorySheet({
    required String title,
    required List<HistoryEntry> entries,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ctx.tr(title),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Henüz tamamlanan görev yok.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    itemBuilder: (_, index) {
                      final entry = entries[index];
                      final ratingText = entry.rating != null
                          ? ' · ${entry.rating}★'
                          : '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.secondary,
                          ),
                          title: Text(
                            entry.task,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${effortDifficultyLabel(entry.effortPoints)} (${entry.effortPoints} efor)$ratingText',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Text(
                            _timeLabel(entry.time),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDemoMembersSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Ekip Üyeleri (${_members.length})'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showAddMemberDialog();
                    },
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text(context.tr('Kişi Ekle')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _members.length,
                  itemBuilder: (_, index) {
                    final m = _members[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: m.color,
                          child: Text(
                            m.avatarText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          m.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(context.tr(m.role)),
                        trailing: Text(
                          context.tr(
                            '${_history.where((h) => h.member == m.name).length} görev',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editMemberProfile(MemberProfile member) async {
    final updated = await showDialog<MemberProfile>(
      context: context,
      builder: (context) => _EditProfileDialog(
        member: member,
        existingNames: _memberNames.where((n) => n != member.name).toList(),
      ),
    );
    if (updated != null) {
      _updateMember(member.name, updated);
    }
  }

  void _updateMember(String oldName, MemberProfile updated) {
    _ctrl.updateMember(oldName, updated);
  }

  void _removeMember(String memberName) {
    _ctrl.removeMember(memberName);
  }

  String _timeLabel(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}.${time.year} • $hour:$minute';
  }

  void _handleCenterFab() {
    if (_activeGroupId != null) {
      if (_tab != 0 && _tab != 2) {
        _ctrl.setTabIndex(0);
      }
      _workspaceKey.currentState?.openAddTaskDialog();
      return;
    }
    _showAddTaskDialog();
  }

  void _openActiveAiChatbot() {
    if (_activeGroupId != null && _workspaceKey.currentState != null) {
      _workspaceKey.currentState!.openAiChatbot();
      return;
    }
    _openDemoAiChatbot();
  }

  List<AppNotificationItem> _buildAppNotifications() {
    final items = <AppNotificationItem>[];
    for (final task in _tasks.where((t) => t.currentMember == _activeProfileName)) {
      final overdue = task.isOverdue;
      items.add(
        AppNotificationItem(
          title: overdue ? '${task.title} · Gecikti' : 'Sıra sende: ${task.title}',
          subtitle: '${effortDifficultyLabel(task.effortPoints)} (${task.effortPoints} efor)',
          icon: overdue ? Icons.schedule_rounded : Icons.assignment_turned_in_outlined,
          color: overdue ? AppColors.danger : AppColors.primary,
          actionLabel: 'Tamamla',
          onAction: () => _completeTaskWithRating(task),
        ),
      );
    }
    for (final rev in _activeProfile.performanceRatings.take(2)) {
      items.add(
        AppNotificationItem(
          title: '${rev.raterName} sana ${rev.stars}★ performans puanı verdi',
          subtitle: rev.comment.isNotEmpty
              ? rev.comment
              : (rev.tags.isNotEmpty ? rev.tags.join(' · ') : 'Profilinde görünür'),
          icon: Icons.star_outline_rounded,
          color: AppColors.warning,
        ),
      );
    }
    return items;
  }

  void _openNotificationsCenter() {
    showNotificationsSheet(context, items: _buildAppNotifications());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final user = _user;
        if (user == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final avatarChar = _primaryUserName.isNotEmpty
            ? _primaryUserName[0].toUpperCase()
            : 'S';
        final notifCount = _buildAppNotifications().length;
        return Scaffold(
          backgroundColor: AppColors.bg(context),
          body: Column(
            children: [
              SuperAppHeader(
                searchController: _searchController,
                searchHint: _tab == 4
                    ? 'Grup veya proje ara...'
                    : 'Görev, kişi veya ID ara...',
                onSearchChanged: _ctrl.setSearchQuery,
                modeLabel: _activeGroupId != null ? 'Canlı Grup' : 'Demo Modu',
                avatarText: avatarChar,
                onAvatarTap: () =>
                    _ctrl.setTabIndex(_activeGroupId != null ? 2 : 3),
                onToggleTheme: toggleAppThemeMode,
                onSignOut: _signOut,
                onSettings: _showAppSettings,
                onNotifications: _openNotificationsCenter,
                notificationCount: notifCount,
                onInfo: () => showAboutDialog(
                  context: context,
                  applicationName: 'Sıra Kimde?',
                  applicationVersion: '2.5',
                  children: [
                    Text(
                      context.tr(
                        'Ortak görevleri, projeleri ve sorumlulukları adil paylaş.',
                      ),
                    ),
                  ],
                ),
              ),
              if (_ctrl.isOffline)
                Material(
                  color: AppColors.warningSurface(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 18,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr(
                              'Çevrimdışı mod — bağlantı gelince eşitlenecek.',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink(context),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _ctrl.retrySync,
                          child: Text(context.tr('Tekrar Dene')),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _buildCurrentTab(user),
                ),
              ),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
          floatingActionButton: Tooltip(
            message: context.tr('Chatbot'),
            child: Container(
              key: const Key('ai-chatbot-fab'),
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: AppColors.violetGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.violet.withValues(alpha: .36),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _openActiveAiChatbot,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 15),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'Chatbot',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          bottomNavigationBar: SuperAppBottomNav(
            currentTab: _tab,
            thirdTabLabel: _activeGroupId != null ? 'Adalet' : 'Profil',
            thirdTabIcon: _activeGroupId != null
                ? Icons.balance_rounded
                : Icons.person_rounded,
            onSelectTab: _ctrl.setTabIndex,
            onCenterAction: _handleCenterFab,
          ),
        );
      },
    );
  }

  Widget _buildCurrentTab(User user) {
    if (_tab == 4) {
      return KeyedSubtree(
        key: const ValueKey('groups'),
        child: GroupsPage(
          user: user,
          activeGroupId: _activeGroupId,
          searchQuery: _searchQuery,
          onGroupSelected: _ctrl.selectGroup,
          onUseDemoMode: _ctrl.useDemoMode,
        ),
      );
    }

    if (_activeGroupId != null) {
      return KeyedSubtree(
        key: ValueKey('workspace_${_activeGroupId}_$_tab'),
        child: GroupWorkspaceView(
          key: _workspaceKey,
          user: user,
          groupId: _activeGroupId!,
          selectedTab: _tab,
          searchQuery: _searchQuery,
          onSwitchToTab: _ctrl.setTabIndex,
          onSwitchToGroups: () => _ctrl.setTab(AppTab.groups),
          onExitGroupMode: _ctrl.useDemoMode,
        ),
      );
    }

    if (_searchQuery.isNotEmpty) {
      return KeyedSubtree(
        key: ValueKey('demo_search_$_searchQuery'),
        child: _buildDemoSearchResults(),
      );
    }

    switch (_tab) {
      case 0:
        return KeyedSubtree(
          key: const ValueKey('tasks'),
          child: _buildTasksPage(),
        );
      case 1:
        return KeyedSubtree(
          key: const ValueKey('history'),
          child: _buildHistoryPage(),
        );
      case 2:
        return KeyedSubtree(
          key: const ValueKey('team'),
          child: _buildTeamPage(),
        );
      default:
        return KeyedSubtree(
          key: const ValueKey('profile'),
          child: _buildMyProfilePage(),
        );
    }
  }

  Widget _buildDemoSearchResults() {
    final q = _searchQuery;
    final matchedTasks = _tasks
        .where(
          (t) =>
              t.title.toLowerCase().contains(q) ||
              t.currentMember.toLowerCase().contains(q) ||
              t.members.any((m) => m.toLowerCase().contains(q)),
        )
        .toList();
    final matchedMembers = _members
        .where(
          (m) =>
              m.name.toLowerCase().contains(q) ||
              m.role.toLowerCase().contains(q) ||
              m.memberId.toLowerCase().contains(q),
        )
        .toList();
    final matchedHistory = _history
        .where(
          (h) =>
              h.task.toLowerCase().contains(q) ||
              h.member.toLowerCase().contains(q),
        )
        .toList();
    final total =
        matchedTasks.length + matchedMembers.length + matchedHistory.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                context.tr('Arama Sonuçları ($total)'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink(context),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                _searchController.clear();
                _ctrl.setSearchQuery('');
              },
              icon: const Icon(Icons.close_rounded, size: 17),
              label: Text(context.tr('Temizle')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (total == 0)
          _emptyState(
            Icons.search_off_rounded,
            context.tr('Sonuç bulunamadı'),
            context.tr(
              '"$q" ile eşleşen görev, üye, ID veya geçmiş kaydı yok.',
            ),
          )
        else ...[
          if (matchedTasks.isNotEmpty) ...[
            Text(
              context.tr('Görevler (${matchedTasks.length})'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 8),
            ...matchedTasks.map(_taskCard),
            const SizedBox(height: 12),
          ],
          if (matchedMembers.isNotEmpty) ...[
            Text(
              context.tr('Ekip Üyeleri (${matchedMembers.length})'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final m in matchedMembers)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _showProfileBottomSheet(m),
                  leading: CircleAvatar(
                    backgroundColor: m.color,
                    child: Text(
                      m.avatarText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(
                    m.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    context.tr('${context.tr(m.role)} · ID: ${m.memberId}'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            const SizedBox(height: 12),
          ],
          if (matchedHistory.isNotEmpty) ...[
            Text(
              context.tr('Geçmiş (${matchedHistory.length})'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final h in matchedHistory)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.secondary,
                  ),
                  title: Text(context.tr(h.task)),
                  subtitle: Text('${h.member} · ${_timeLabel(h.time)}'),
                ),
              ),
          ],
        ],
      ],
    );
  }

  Future<void> _signOut() async {
    try {
      await _ctrl.signOut();
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr(firebaseAuthErrorMessage(error)))),
      );
    }
  }

  void _showAppSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.tr('Ayarlar'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            ValueListenableBuilder<Locale?>(
              valueListenable: appLocale,
              builder: (context, locale, _) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.language_rounded),
                title: Text(context.tr('Dil')),
                subtitle: Text(
                  locale == null
                      ? context.tr('Cihaz dili')
                      : context.tr(
                          locale.languageCode == 'en' ? 'English' : 'Türkçe',
                        ),
                ),
                trailing: const LanguagePickerButton(),
              ),
            ),
            const Divider(height: 1),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: appThemeMode,
              builder: (context, mode, _) {
                final dark = mode == ThemeMode.dark;
                return SwitchListTile(
                  key: const Key('settings-theme-switch'),
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  ),
                  title: Text(context.tr('Tema')),
                  subtitle: Text(
                    context.tr(dark ? 'Koyu tema' : 'Açık tema'),
                  ),
                  value: dark,
                  onChanged: (value) {
                    unawaited(
                      setAppThemeMode(value ? ThemeMode.dark : ThemeMode.light),
                    );
                  },
                );
              },
            ),
            const Divider(height: 1),
            ValueListenableBuilder<bool>(
              valueListenable: PushNotificationService.instance.enabled,
              builder: (context, pushOn, _) => SwitchListTile(
                key: const Key('settings-push-switch'),
                contentPadding: EdgeInsets.zero,
                secondary: Icon(
                  pushOn
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                ),
                title: Text(context.tr('Push Bildirimleri (FCM)')),
                subtitle: Text(
                  context.tr(
                    pushOn
                        ? 'Sıra hatırlatmaları aktif'
                        : 'Push bildirimleri kapalı',
                  ),
                ),
                value: pushOn,
                onChanged: (value) {
                  unawaited(
                    PushNotificationService.instance.setEnabled(
                      value,
                      uid: _user?.uid,
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            ListTile(
              key: const Key('settings-user-id-tile'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.badge_outlined),
              title: Text(context.tr("Kullanıcı ID'm")),
              subtitle: Text(_myUserCode),
              trailing: IconButton(
                tooltip: context.tr('Kopyala'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _myUserCode));
                  Navigator.pop(context);
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(
                        this.context.tr(
                          'Kullanıcı ID kopyalandı: $_myUserCode',
                        ),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                (_user?.emailVerified ?? false)
                    ? Icons.verified_user_outlined
                    : Icons.mark_email_unread_outlined,
                color: (_user?.emailVerified ?? false)
                    ? AppColors.secondary
                    : AppColors.warning,
              ),
              title: Text(context.tr('E-posta Doğrulama')),
              subtitle: Text(
                context.tr(
                  (_user?.emailVerified ?? false)
                      ? 'E-posta adresin doğrulandı'
                      : 'Doğrulama bağlantısı gönder',
                ),
              ),
              onTap: (_user?.emailVerified ?? false)
                  ? null
                  : () async {
                      Navigator.pop(context);
                      try {
                        await _ctrl.sendEmailVerification();
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(
                            content: Text(
                              this.context.tr(
                                'Doğrulama bağlantısı e-posta adresine gönderildi.',
                              ),
                            ),
                          ),
                        );
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(content: Text('$e')),
                        );
                      }
                    },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.lock_reset_rounded),
              title: Text(context.tr('Şifre Değiştir')),
              subtitle: Text(context.tr('Hesap şifreni güncelle')),
              onTap: () {
                Navigator.pop(context);
                _showChangePasswordDialog();
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(context.tr('KVKK & Veri Gizliliği')),
              subtitle: Text(
                context.tr('Veri gizliliği, maskeleme ve dışa aktarım'),
              ),
              onTap: () {
                Navigator.pop(context);
                final efforts = _ctrl.memberEffortTotals();
                final myEffort = efforts[_primaryUserName] ?? 0;
                final myCompleted = _history
                    .where((h) => h.member == _primaryUserName)
                    .length;
                showKvkkPrivacySheet(
                  this.context,
                  displayName: _primaryUserName,
                  email: _user?.email ?? '',
                  userCode: _myUserCode,
                  completedTasks: myCompleted,
                  totalEffort: myEffort,
                  activeTaskTitles: _tasks.map((t) => t.title).toList(),
                  onDeleteAccount: _confirmDeleteAccount,
                );
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.help_outline_rounded),
              title: Text(context.tr('Yardım & Geri Bildirim')),
              subtitle: Text(context.tr('Sık sorulan sorular ve öneri gönder')),
              onTap: () {
                Navigator.pop(context);
                showFeedbackFaqSheet(this.context);
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.explore_outlined),
              title: Text(context.tr('Uygulama Turu')),
              subtitle: Text(context.tr('Temel özellikleri tekrar gör')),
              onTap: () {
                Navigator.pop(context);
                showOnboardingModal(this.context);
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: AppColors.danger,
              ),
              title: Text(
                context.tr('Hesabımı Kalıcı Sil'),
                style: const TextStyle(color: AppColors.danger),
              ),
              subtitle: Text(context.tr('KVKK kapsamında tüm verilerini siler')),
              onTap: () {
                Navigator.pop(context);
                _confirmDeleteAccount();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangePasswordDialog() async {
    var nextPass = '';
    String? err;
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('Şifre Değiştir')),
          content: TextFormField(
            obscureText: true,
            onChanged: (v) => nextPass = v,
            decoration: InputDecoration(
              labelText: ctx.tr('Yeni Şifre (en az 6 karakter)'),
              errorText: err != null ? ctx.tr(err!) : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Vazgeç')),
            ),
            FilledButton(
              onPressed: () async {
                if (nextPass.length < 6) {
                  setLocal(() => err = 'Şifre en az 6 karakter olmalı.');
                  return;
                }
                try {
                  await _ctrl.updatePassword(nextPass);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on FirebaseAuthException catch (e) {
                  setLocal(() => err = firebaseAuthErrorMessage(e));
                }
              },
              child: Text(ctx.tr('Güncelle')),
            ),
          ],
        ),
      ),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Şifren başarıyla güncellendi.'))),
      );
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Hesabımı Kalıcı Sil')),
        content: Text(
          ctx.tr(
            'Hesabın ve kişisel çalışma alanındaki tüm veriler kalıcı olarak silinecek. Bu işlem geri alınamaz.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Vazgeç')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Kalıcı Sil')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _ctrl.deleteAccountPermanently();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr(firebaseAuthErrorMessage(e)))),
      );
    }
  }

  void _showTemplatePacksSheet() {
    const packs =
        <
          ({
            String title,
            String subtitle,
            IconData icon,
            Color color,
            List<({String title, String category})> items,
          })
        >[
          (
            title: 'Ev Düzeni',
            subtitle: 'Bulaşık, çöp, mutfak ve ortak alışveriş',
            icon: Icons.home_outlined,
            color: AppColors.magenta,
            items: [
              (title: 'Çöpü çıkar', category: 'Ev İşi'),
              (title: 'Mutfak ve tezgah temizliği', category: 'Ev İşi'),
              (title: 'Market alışverişi', category: 'Alışveriş'),
              (title: 'Banyo temizliği', category: 'Ev İşi'),
            ],
          ),
          (
            title: 'Proje Ekibi',
            subtitle: 'Kod inceleme, rapor, test ve sunum',
            icon: Icons.code_rounded,
            color: AppColors.cobalt,
            items: [
              (title: 'Kod inceleme', category: 'Proje'),
              (
                title: 'Haftalık rapor güncellemesi',
                category: 'Proje',
              ),
              (title: 'Test ve hata kontrolü', category: 'Proje'),
              (title: 'Sunum hazırlığı', category: 'Proje'),
            ],
          ),
          (
            title: 'Hafta Sonu Bakımı',
            subtitle: 'Buzdolabı, fırın ve genel temizlik',
            icon: Icons.cleaning_services_outlined,
            color: AppColors.secondary,
            items: [
              (title: 'Buzdolabı temizliği', category: 'Ev İşi'),
              (title: 'Fırın temizliği', category: 'Ev İşi'),
              (title: 'Ev süpürme ve silme', category: 'Ev İşi'),
            ],
          ),
        ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                context.tr('Hazır Görev Listeleri'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Seçtiğin listedeki görevler zorluk puanına göre sıraya eklenir.',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSecondary(context),
                ),
              ),
              const SizedBox(height: 14),
              for (final pack in packs)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: pack.color.withValues(alpha: .14),
                      child: Icon(pack.icon, color: pack.color),
                    ),
                    title: Text(
                      context.tr(pack.title),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      context.tr(
                        '${pack.subtitle} (${pack.items.length} görev)',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () {
                        final added = _ctrl.addTemplateTasks(pack.items);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.tr(
                                added > 0
                                    ? '$added yeni şablon görev sıraya eklendi!'
                                    : 'Bu paketteki görevler zaten listende mevcut.',
                              ),
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      child: Text(context.tr('Ekle')),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFairnessInsightsSheet() {
    final efforts = _ctrl.memberEffortTotals();
    final ratings = _ctrl.memberAverageRatings();
    final maxEffort = efforts.values.fold<int>(1, (a, b) => a > b ? a : b);
    final fairestName = _fairestSuggestedMember();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.balance_rounded, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Adalet & Efor Panosu'),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Sıradaki görev önerisi: $fairestName (en düşük toplam efor yükü)',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 14),
              for (final m in _members) ...[
                Builder(
                  builder: (_) {
                    final e = efforts[m.name] ?? 0;
                    final avg = ratings[m.name];
                    final done = _history
                        .where((h) => h.member == m.name)
                        .length;
                    final ratio = maxEffort == 0 ? 0.0 : e / maxEffort;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: m.color,
                                child: Text(
                                  m.avatarText,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Text(
                                '${context.tr('$e efor')} · ${context.tr('$done görev')}${avg != null ? ' · ${avg.toStringAsFixed(1)}★' : ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.inkSecondary(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: ratio.clamp(0.05, 1.0),
                              minHeight: 8,
                              backgroundColor: AppColors.muted(context),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                m.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _tasks.isEmpty
                      ? null
                      : () {
                          final changed = _ctrl.balanceTaskTurns();
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr(
                                  changed > 0
                                      ? '$changed görevin sırası efor yüküne göre adil dengelendi!'
                                      : 'Görev sıraları zaten adil dağılmış durumda.',
                                ),
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(context.tr('Sıraları Efor Yüküne Göre Dengele')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showTransferTurnDialog(Task task) async {
    if (task.members.length <= 1) return;
    final candidates = task.members
        .where((m) => m != task.currentMember)
        .toList();
    if (candidates.isEmpty) return;
    var selectedMember = candidates.first;
    var reason = '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('${task.title} · Görev Devri / Takas')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.tr('Devredilecek ekip üyesi:'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSecondary(ctx),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedMember,
                items: candidates
                    .map(
                      (m) => DropdownMenuItem<String>(
                        value: m,
                        child: Text(
                          _getMemberProfile(m).isOnLeave ? '$m (İzinli)' : m,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setLocal(() => selectedMember = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                onChanged: (v) => reason = v,
                decoration: InputDecoration(
                  labelText: ctx.tr('Devir Notu / Mazeret (isteğe bağlı)'),
                  hintText: ctx.tr('Örn. Sınav haftası, vardiya değişikliği'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('İptal')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Devret')),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && _ctrl.swapTaskWith(task, selectedMember, reason: reason)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              '${task.title} görevi $selectedMember kişisine devredildi ve geçmişe kaydedildi.',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showCommentsSheet(Task task) async {
    var draft = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${task.title} · Yorumlar (${task.comments.length})',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(ctx),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (task.comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      ctx.tr('Henüz yorum yok. İlk notu sen bırakabilirsin.'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSecondary(ctx),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: task.comments.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final c = task.comments[idx];
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.muted(ctx),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.author,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink(ctx),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                c.text,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.inkSecondary(ctx),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: ValueKey('comment-input-${task.comments.length}'),
                        onChanged: (v) => draft = v,
                        decoration: InputDecoration(
                          hintText: ctx.tr('Kısa bir yorum yaz...'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        if (draft.trim().isEmpty) return;
                        _ctrl.addTaskComment(
                          task,
                          author: _primaryUserName,
                          text: draft,
                        );
                        draft = '';
                        setLocal(() {});
                      },
                      child: Text(ctx.tr('Gönder')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickProfilePhoto(MemberProfile profile) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 256,
        maxHeight: 256,
        imageQuality: 70,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      _ctrl.updateMemberPhoto(profile.name, base64Encode(bytes));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Profil fotoğrafı güncellendi.')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('Fotoğraf seçilemedi.')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showSubtasksSheet(Task task) async {
    var draftTitle = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${task.title} · Alt Adımlar',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(ctx),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (task.subtasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      ctx.tr('Henüz alt adım yok. Aşağıdan ekleyebilirsin.'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSecondary(ctx),
                      ),
                    ),
                  )
                else
                  ...List.generate(task.subtasks.length, (i) {
                    final st = task.subtasks[i];
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: st.done,
                      title: Text(
                        st.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          decoration: st.done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      onChanged: (_) {
                        _ctrl.toggleSubtask(task, i);
                        setLocal(() {});
                      },
                    );
                  }),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: ValueKey('subtask-input-${task.subtasks.length}'),
                        onChanged: (v) => draftTitle = v,
                        decoration: InputDecoration(
                          hintText: ctx.tr('Yeni alt adım ekle...'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        if (draftTitle.trim().isEmpty) return;
                        _ctrl.addSubtask(task, draftTitle);
                        draftTitle = '';
                        setLocal(() {});
                      },
                      child: Text(ctx.tr('Ekle')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showEditTaskDialog(Task task) async {
    var effort = task.effortPoints.clamp(1, 5);
    var category = task.category;
    var updatedNote = task.note;
    const categories = ['Genel', 'Ev İşi', 'Proje', 'Alışveriş'];

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr(task.title)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ctx.tr('Zorluk / Efor (${effortDifficultyLabel(effort)})'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1')),
                    ButtonSegment(value: 2, label: Text('2')),
                    ButtonSegment(value: 3, label: Text('3')),
                    ButtonSegment(value: 4, label: Text('4')),
                    ButtonSegment(value: 5, label: Text('5')),
                  ],
                  selected: {effort},
                  onSelectionChanged: (s) => setLocal(() => effort = s.first),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: categories.contains(category)
                      ? category
                      : categories.first,
                  decoration: InputDecoration(labelText: ctx.tr('Kategori')),
                  items: categories
                      .map(
                        (c) =>
                            DropdownMenuItem(value: c, child: Text(ctx.tr(c))),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: task.note,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: ctx.tr('Görev Notu'),
                    hintText: ctx.tr('Örn. Sadece haftada iki kez'),
                  ),
                  onChanged: (value) => updatedNote = value,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tr('Vazgeç')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tr('Kaydet')),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _ctrl.updateTaskDetails(
        task,
        effortPoints: effort,
        category: category,
        note: updatedNote.trim(),
      );
    }
  }

  Widget _buildTasksPage() {
    final baseTasks = _searchQuery.isEmpty
        ? _tasks
        : _tasks
              .where(
                (t) =>
                    t.title.toLowerCase().contains(_searchQuery) ||
                    t.currentMember.toLowerCase().contains(_searchQuery),
              )
              .toList();

    final filteredTasks = switch (_taskFilter) {
      'mine' =>
        baseTasks.where((t) => t.currentMember == _activeProfileName).toList(),
      'overdue' => baseTasks.where((t) => t.isOverdue).toList(),
      'easy' => baseTasks.where((t) => t.effortPoints <= 2).toList(),
      'hard' => baseTasks.where((t) => t.effortPoints >= 4).toList(),
      _ => [...baseTasks],
    };

    if (_taskSort == 'effort') {
      filteredTasks.sort((a, b) => b.effortPoints.compareTo(a.effortPoints));
    } else if (_taskSort == 'due') {
      filteredTasks.sort((a, b) {
        if (a.dueDate == null && b.dueDate == null) return 0;
        if (a.dueDate == null) return 1;
        if (b.dueDate == null) return -1;
        return a.dueDate!.compareTo(b.dueDate!);
      });
    }

    final myWaitingTasks = _tasks
        .where((t) => t.currentMember == _activeProfileName)
        .toList();
    final spotlightTask = myWaitingTasks.isNotEmpty
        ? myWaitingTasks.first
        : (_tasks.isNotEmpty ? _tasks.first : null);

    final efforts = _ctrl.memberEffortTotals();
    final totalEffort = efforts.values.fold<int>(0, (a, b) => a + b);
    final fairestName = _fairestSuggestedMember();

    final slides = <SuperAppPromoSlide>[
      SuperAppPromoSlide(
        badge: spotlightTask != null
            ? context.tr(
                'Sıradaki görev · ${context.tr(effortDifficultyLabel(spotlightTask.effortPoints)).toUpperCase()}',
              )
            : context.tr('Hazır şablonlar'),
        title: spotlightTask != null
            ? spotlightTask.title
            : 'Tüm görevler tamamlandı!',
        subtitle: spotlightTask != null
            ? 'Sıra: ${spotlightTask.currentMember} · ${spotlightTask.effortPoints} efor puanı'
            : 'Hazır şablon paketlerinden veya + butonundan görev ekle',
        ctaLabel: spotlightTask != null ? 'Tamamla ✓' : 'Şablon Aç',
        icon: Icons.bolt_rounded,
        gradient: AppColors.magentaGradient,
        onTap: () {
          if (spotlightTask != null) {
            _completeTaskWithRating(spotlightTask);
          } else {
            _showTemplatePacksSheet();
          }
        },
      ),
      SuperAppPromoSlide(
        badge: 'ADALET & EFOR DENGESİ',
        title: '$_totalCompleted görev · $totalEffort toplam efor',
        subtitle: fairestName.isNotEmpty
            ? 'En hafif yük: $fairestName · Detaylı dağılımı gör'
            : 'Üyeler arası efor ve yıldız dengesini incele',
        ctaLabel: 'Panoyu Aç →',
        icon: Icons.balance_rounded,
        gradient: AppColors.violetGradient,
        onTap: _showFairnessInsightsSheet,
      ),
    ];

    final dark = isDarkMode(context);
    final quickActions = <SuperAppQuickAction>[
      SuperAppQuickAction(
        label: 'Hazır Listeler',
        icon: Icons.playlist_add_rounded,
        color: AppColors.magenta,
        onTap: _showTemplatePacksSheet,
      ),
      SuperAppQuickAction(
        label: 'Dağılım',
        icon: Icons.bar_chart_rounded,
        color: AppColors.cobalt,
        onTap: () => showAnalyticsDashboardSheet(
          context,
          controller: _ctrl,
          workspaceName: context.tr('Kişisel Çalışma Alanı'),
        ),
      ),
      SuperAppQuickAction(
        label: 'Sıramdakiler',
        icon: Icons.assignment_turned_in_outlined,
        color: const Color(0xFFEA580C),
        badgeCount: myWaitingTasks.length,
        onTap: () => setState(() {
          _taskFilter = _taskFilter == 'mine' ? 'all' : 'mine';
        }),
      ),
      SuperAppQuickAction(
        label: dark ? 'Aydınlık' : 'Koyu Mod',
        icon: dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        color: dark ? AppColors.warning : AppColors.navy,
        onTap: toggleAppThemeMode,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.only(top: 2, bottom: 110),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('Hoş geldin, $_primaryUserName!'),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink(context),
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              if (_ctrl.currentStreakDays() > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningSurface(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        size: 14,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        context.tr('${_ctrl.currentStreakDays()}g'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  context.tr('${_tasks.length} aktif'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.magenta,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SuperAppPromoCarousel(slides: slides),
        const SizedBox(height: 18),
        SuperAppQuickGrid(title: 'Kısayollar', actions: quickActions),
        if (_members.isNotEmpty) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.tr('Ekip Efor Özeti'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink(context),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _tasks.isEmpty
                              ? null
                              : () {
                                  final changed = _ctrl.balanceTaskTurns();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        context.tr(
                                          changed > 0
                                              ? '$changed görev adil sıraya göre dengelendi.'
                                              : 'Görevler zaten dengeli dağılmış durumda.',
                                        ),
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                          icon: const Icon(
                            Icons.tune_rounded,
                            size: 16,
                          ),
                          label: Text(context.tr('Adil Dengele')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _members.map((m) {
                        final e = efforts[m.name] ?? 0;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: m.color.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            context.tr('${m.name}: $e efor'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink(context),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                context.tr('Görev Sırası (${filteredTasks.length})'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink(context),
                  letterSpacing: -0.35,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: context.tr('Takvim'),
                    onPressed: () => showTaskCalendarSheet(
                      context,
                      tasks: _tasks,
                    ),
                    icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  ),
                  PopupMenuButton<String>(
                    tooltip: context.tr('Sırala'),
                    initialValue: _taskSort,
                    onSelected: (v) => setState(() => _taskSort = v),
                    icon: const Icon(Icons.sort_rounded, size: 20),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'default',
                        child: Text(context.tr('Varsayılan Sıra')),
                      ),
                      PopupMenuItem(
                        value: 'effort',
                        child: Text(context.tr('Zorluğa Göre (5→1)')),
                      ),
                      PopupMenuItem(
                        value: 'due',
                        child: Text(context.tr('Son Tarihe Göre')),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: Text(context.tr('Tümü')),
                selected: _taskFilter == 'all',
                onSelected: (_) => setState(() => _taskFilter = 'all'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(
                  context.tr('Sıramdakiler (${myWaitingTasks.length})'),
                ),
                selected: _taskFilter == 'mine',
                onSelected: (_) => setState(() => _taskFilter = 'mine'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(context.tr('Gecikenler')),
                selected: _taskFilter == 'overdue',
                onSelected: (_) => setState(() => _taskFilter = 'overdue'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(context.tr('Kolay (1-2)')),
                selected: _taskFilter == 'easy',
                onSelected: (_) => setState(() => _taskFilter = 'easy'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(context.tr('Zor (4-5)')),
                selected: _taskFilter == 'hard',
                onSelected: (_) => setState(() => _taskFilter = 'hard'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filteredTasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              children: [
                _emptyState(
                  Icons.task_alt_rounded,
                  context.tr('Bu filtrede görev yok'),
                  context.tr(
                    'Filtreyi değiştirebilir veya + / Şablonlar ile yeni görev ekleyebilirsin.',
                  ),
                ),
                if (_taskFilter != 'all') ...[
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: () => setState(() => _taskFilter = 'all'),
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                    label: Text(context.tr('Filtreyi Temizle')),
                  ),
                ],
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(children: filteredTasks.map(_taskCard).toList()),
          ),
      ],
    );
  }

  Widget _taskCard(Task task) {
    final current = task.currentMember;
    final currentProfile = _getMemberProfile(current);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface(context),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.task_alt_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(task.title),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.secondarySurface(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              context.tr(
                                '${effortDifficultyLabel(task.effortPoints)} · ${task.effortPoints} efor',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.secondary,
                              ),
                            ),
                          ),
                          if (task.category != 'Genel')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.muted(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                task.category,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.inkSecondary(context),
                                ),
                              ),
                            ),
                          if (task.recurrence != 'none')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primarySurface(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                context.tr(
                                  task.recurrence == 'daily'
                                      ? 'Günlük'
                                      : 'Haftalık',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          if (task.dueDate != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: task.isOverdue
                                    ? AppColors.dangerSoft
                                    : AppColors.warningSurface(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                context.tr(
                                  formatTaskDueStatus(task.dueDate!),
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: task.isOverdue
                                      ? AppColors.danger
                                      : AppColors.ink(context),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'skip') {
                      final groupId = _activeGroupId;
                      if (groupId != null && task.id != null) {
                        await _repo.skipTurn(
                          groupId: groupId,
                          taskId: task.id!,
                        );
                        return;
                      }
                      _ctrl.skipTaskTurn(task);
                    } else if (value == 'transfer') {
                      await _showTransferTurnDialog(task);
                    } else if (value == 'subtasks') {
                      await _showSubtasksSheet(task);
                    } else if (value == 'comments') {
                      await _showCommentsSheet(task);
                    } else if (value == 'edit') {
                      await _showEditTaskDialog(task);
                    } else if (value == 'delete') {
                      final groupId = _activeGroupId;
                      if (groupId != null && task.id != null) {
                        await _repo.deleteTask(groupId, task.id!);
                        return;
                      }
                      final removedIdx = _tasks.indexOf(task);
                      _ctrl.deleteTask(task);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.tr('${task.title} silindi.')),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 4),
                          action: SnackBarAction(
                            label: context.tr('Geri Al'),
                            onPressed: () => _ctrl.restoreTask(task, removedIdx),
                          ),
                        ),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'skip',
                      child: Text(context.tr('Sırayı atla')),
                    ),
                    if (_activeGroupId == null && task.members.length > 1)
                      PopupMenuItem(
                        value: 'transfer',
                        child: Text(context.tr('Görev devri (Takas)')),
                      ),
                    if (_activeGroupId == null)
                      PopupMenuItem(
                        value: 'subtasks',
                        child: Text(context.tr('Alt adımlar (Checklist)')),
                      ),
                    if (_activeGroupId == null)
                      PopupMenuItem(
                        value: 'comments',
                        child: Text(
                          context.tr('Yorumlar (${task.comments.length})'),
                        ),
                      ),
                    if (_activeGroupId == null)
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(context.tr('Zorluk / Not düzenle')),
                      ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(context.tr('Görevi sil')),
                    ),
                  ],
                ),
              ],
            ),
            if (task.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                task.note,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSecondary(context),
                ),
              ),
            ],
            if (task.subtasks.isNotEmpty || task.comments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (task.subtasks.isNotEmpty)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _showSubtasksSheet(task),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.checklist_rounded,
                            size: 15,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Alt adımlar: ${task.completedSubtasksCount}/${task.subtasks.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (task.comments.isNotEmpty)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _showCommentsSheet(task),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 14,
                            color: AppColors.inkSecondary(context),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${task.comments.length} yorum',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => _showProfileBottomSheet(currentProfile),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: currentProfile.color.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: currentProfile.color,
                      child: Text(
                        currentProfile.avatarText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('ŞİMDİKİ SIRA'),
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.0,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            current,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${task.completedCount} kez',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Sıra: {members}', {
                      'members': task.members.join('  →  '),
                    }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.inkSecondary(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _completeTaskWithRating(task),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(context.tr('Tamamladım')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tipCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.secondarySurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.secondary.withValues(alpha: .25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lightbulb_outline_rounded,
            color: AppColors.secondary,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              context.tr(
                'İpucu: Profil sekmesinde kendi Kullanıcı ID\'ni görebilir, Gruplar sekmesinden arkadaşlarını ID ile gerçek ekibe ekleyebilirsin.',
              ),
              style: TextStyle(
                height: 1.4,
                fontSize: 12.5,
                color: AppColors.ink(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryPage() {
    final visibleHistory = _historyMemberFilter == 'all'
        ? _history
        : _history
              .where((h) => h.member.contains(_historyMemberFilter))
              .toList();

    return RefreshIndicator(
      onRefresh: _ctrl.retrySync,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('Görev Geçmişi'),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink(context),
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: context.tr('İş Yükü Dağılımı'),
                onPressed: () => showAnalyticsDashboardSheet(
                  context,
                  controller: _ctrl,
                  workspaceName: context.tr('Kişisel Çalışma Alanı'),
                ),
                icon: const Icon(Icons.insights_rounded, size: 19),
              ),
              const SizedBox(width: 6),
              FilledButton.tonalIcon(
                onPressed: () => showWeeklyReportSheet(
                  context,
                  controller: _ctrl,
                  workspaceName: context.tr('Kişisel Çalışma Alanı'),
                ),
                icon: const Icon(Icons.assessment_outlined, size: 17),
                label: Text(context.tr('Rapor')),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Tamamlanan görevleri ve kimin yaptığını burada görebilirsin.',
            ),
            style: TextStyle(color: AppColors.inkSecondary(context)),
          ),
          if (_members.length > 1) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(context.tr('Tümü')),
                    selected: _historyMemberFilter == 'all',
                    onSelected: (_) =>
                        setState(() => _historyMemberFilter = 'all'),
                  ),
                  for (final m in _members) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(m.name),
                      selected: _historyMemberFilter == m.name,
                      onSelected: (_) =>
                          setState(() => _historyMemberFilter = m.name),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (visibleHistory.isEmpty)
            _emptyState(
              Icons.history_rounded,
              context.tr('Henüz geçmiş yok'),
              context.tr('Bir görevi tamamladığında burada görünecek.'),
            )
          else
            ...visibleHistory.map((entry) {
            final isHandover =
                entry.effortPoints == 0 && entry.task.startsWith('[Devir]');
            final profile = _getMemberProfile(entry.member);
            final ratingText = entry.rating != null
                ? ' • ${entry.rating}★'
                : '';
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: isHandover
                          ? AppColors.primarySurface(context)
                          : profile.color,
                      child: isHandover
                          ? const Icon(
                              Icons.swap_horiz_rounded,
                              color: AppColors.primary,
                              size: 20,
                            )
                          : Text(
                              profile.avatarText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.task,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            context.tr(
                              '${entry.member} tamamladı · ${entry.effortPoints} efor$ratingText',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                          if (entry.tags.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: entry.tags
                                  .map(
                                    (tag) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySurface(
                                          context,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        tag,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (entry.note.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '"${entry.note}"',
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: AppColors.inkSecondary(context),
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            _timeLabel(entry.time),
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkMuted(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTeamPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('Ekibimiz'),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
              ),
            ),
            Row(
              children: [
                FilledButton.tonalIcon(
                  onPressed: _showAddMemberDialog,
                  icon: const Icon(Icons.person_add_alt_1, size: 17),
                  label: Text(context.tr('Kişi Ekle')),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr('${_members.length} Üye'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.tr(
            'Herkesin kendi hesabına ait benzersiz bir ID\'si vardır. Kişiyi eklemek için ID\'sini yazıp bulabilirsin.',
          ),
          style: TextStyle(color: AppColors.inkSecondary(context)),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.primarySurface(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.primary.withValues(alpha: .25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.badge_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Senin Kullanıcı ID\'n: $_myUserCode'),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                    Text(
                      context.tr(
                        'Arkadaşına bu ID\'yi vererek seni ekibine eklemesini sağlayabilirsin.',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.inkSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _myUserCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        context.tr('Kullanıcı ID kopyalandı: $_myUserCode'),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(context.tr('Kopyala')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final skill in const ['', 'Mobil', 'Backend', 'Tasarım', 'Ev']) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      skill.isEmpty ? context.tr('Tümü') : context.tr(skill),
                    ),
                    selected: _teamSkillFilter == skill,
                    onSelected: (_) => setState(() => _teamSkillFilter = skill),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Builder(
          builder: (context) {
            final efforts = _ctrl.memberEffortTotals();
            final rankedRecs = AiRecommendationService.rankTeammatesForProject(
              candidates: _members
                  .map(
                    (m) => TeammateCandidate(
                      name: m.name,
                      role: m.role,
                      skills: m.skills,
                      averageRating: m.averagePerformanceRating,
                      ratingCount: m.performanceRatingCount,
                      completedTasks:
                          _history.where((h) => h.member == m.name).length,
                      totalEffort: efforts[m.name] ?? 0,
                      isOnLeave: m.isOnLeave,
                    ),
                  )
                  .toList(),
              neededSkills: _teamSkillFilter.isEmpty
                  ? const <String>[]
                  : <String>[_teamSkillFilter],
              projectTopic: _teamSkillFilter,
            );
            final orderedMembers = rankedRecs
                .map((r) => _getMemberProfile(r.candidate.name))
                .toList();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (int i = 0; i < orderedMembers.length; i++) ...[
                      InkWell(
                        onTap: () => _showProfileBottomSheet(orderedMembers[i]),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: orderedMembers[i].color,
                                child: Text(
                                  orderedMembers[i].avatarText,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 17,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      orderedMembers[i].name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink(context),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${orderedMembers[i].role} · ID: ${orderedMembers[i].memberId}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.inkSecondary(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (orderedMembers[i]
                                          .averagePerformanceRating !=
                                      null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 14,
                                            color: AppColors.warning,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${orderedMembers[i].averagePerformanceRating!.toStringAsFixed(1)} (${orderedMembers[i].performanceRatingCount})',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.ink(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primarySurface(context),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      context.tr(
                                        '${_history.where((h) => h.member == orderedMembers[i].name).length} Görev',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.inkMuted(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i != orderedMembers.length - 1)
                        const Divider(height: 20),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 15),
        _tipCard(),
      ],
    );
  }

  Widget _buildMyProfilePage() {
    final activeProfile = _activeProfile;
    final myCompletedCount = _history
        .where((h) => h.member == activeProfile.name)
        .length;
    final myWaitingTasks = _tasks
        .where((t) => t.currentMember == activeProfile.name)
        .toList();
    final myWaitingCount = myWaitingTasks.length;
    final myRecentHistory = _history
        .where((h) => h.member == activeProfile.name)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('Profilim'),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
              ),
            ),
            PopupMenuButton<String>(
              initialValue: activeProfile.name,
              onSelected: _ctrl.setActiveProfile,
              icon: const Icon(Icons.switch_account_rounded),
              tooltip: context.tr('Profili Değiştir'),
              itemBuilder: (context) => _members
                  .map(
                    (m) => PopupMenuItem(
                      value: m.name,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: m.color,
                            child: Text(
                              m.avatarText,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(m.name),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => _pickProfilePhoto(activeProfile),
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 42,
                        backgroundColor: activeProfile.color,
                        backgroundImage:
                            activeProfile.photoBase64 != null &&
                                activeProfile.photoBase64!.isNotEmpty
                            ? MemoryImage(
                                base64Decode(activeProfile.photoBase64!),
                              )
                            : null,
                        child:
                            activeProfile.photoBase64 != null &&
                                activeProfile.photoBase64!.isNotEmpty
                            ? null
                            : Text(
                                activeProfile.avatarText,
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.card(context),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      activeProfile.name,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                    if (activeProfile.isAdmin) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySurface(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'Yönetici',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: activeProfile.color.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        context.tr(activeProfile.role),
                        style: TextStyle(
                          fontSize: 12,
                          color: activeProfile.color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (activeProfile.averagePerformanceRating != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningSurface(context),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${activeProfile.averagePerformanceRating!.toStringAsFixed(1)}★ (${activeProfile.performanceRatingCount})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        final idToCopy = activeProfile.name == _primaryUserName
                            ? _myUserCode
                            : activeProfile.memberId;
                        Clipboard.setData(ClipboardData(text: idToCopy));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.tr('Kullanıcı ID kopyalandı: $idToCopy'),
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySurface(context),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.badge_outlined,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'ID: ${activeProfile.name == _primaryUserName ? _myUserCode : activeProfile.memberId}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.copy_rounded,
                              size: 13,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  activeProfile.bio,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.inkSecondary(context),
                    fontStyle: FontStyle.italic,
                  ),
                ),
                if (activeProfile.isOnLeave) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningSurface(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.event_busy_outlined,
                          size: 15,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            activeProfile.leaveReason.isNotEmpty
                                ? 'İzinli · ${activeProfile.leaveReason}'
                                : 'İzinli (Müsait değil)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_ctrl.computeMemberBadges(activeProfile).isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: _ctrl
                        .computeMemberBadges(activeProfile)
                        .map(
                          (badge) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.secondarySurface(context),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.workspace_premium_outlined,
                                  size: 13,
                                  color: AppColors.secondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  badge,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _editMemberProfile(activeProfile),
                      icon: const Icon(Icons.edit_note_rounded, size: 20),
                      label: Text(context.tr('Profili Düzenle')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        if (activeProfile.isOnLeave) {
                          _ctrl.toggleMemberLeave(activeProfile.name);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr(
                                  '${activeProfile.name} tekrar aktif göreve açıldı.',
                                ),
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          return;
                        }
                        var draftReason = '';
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(ctx.tr('İzinli İşaretle')),
                            content: TextFormField(
                              autofocus: true,
                              onChanged: (v) => draftReason = v,
                              decoration: InputDecoration(
                                labelText: ctx.tr('İzin sebebi (isteğe bağlı)'),
                                hintText: ctx.tr(
                                  'Örn. Sınav haftası, şehir dışındayım',
                                ),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(ctx.tr('Vazgeç')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(ctx.tr('İzinli İşaretle')),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !mounted) return;
                        _ctrl.toggleMemberLeave(
                          activeProfile.name,
                          reason: draftReason,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              draftReason.trim().isNotEmpty
                                  ? '${activeProfile.name} izinli (${draftReason.trim()}); sıralar dengelendi.'
                                  : context.tr(
                                      '${activeProfile.name} izinli olarak işaretlendi; bekleyen sıralar yeniden dengelendi.',
                                    ),
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: Icon(
                        activeProfile.isOnLeave
                            ? Icons.event_available_outlined
                            : Icons.event_busy_outlined,
                        size: 18,
                      ),
                      label: Text(
                        context.tr(
                          activeProfile.isOnLeave ? 'İzinden Dön' : 'İzinli İşaretle',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: toggleAppThemeMode,
                      icon: Icon(
                        isDarkMode(context)
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        size: 18,
                      ),
                      label: Text(
                        context.tr(
                          isDarkMode(context) ? 'Aydınlık Mod' : 'Koyu Mod',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _profileStatTile(
                '$myCompletedCount',
                context.tr('Tamamlanan Görev'),
                Icons.emoji_events_rounded,
                AppColors.warning,
                onTap: () => _showDemoHistorySheet(
                  title: context.tr(
                    '${activeProfile.name} · Tamamlanan Görevler',
                  ),
                  entries: myRecentHistory,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _profileStatTile(
                '${_members.length}',
                context.tr('Ekip Üyesi Sayısı'),
                Icons.groups_rounded,
                AppColors.secondary,
                onTap: _showDemoMembersSheet,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _profileStatTile(
                '$myWaitingCount',
                context.tr('Bekleyen Sıram'),
                Icons.access_time_filled_rounded,
                AppColors.primary,
                onTap: () => _showDemoTasksSheet(
                  title: context.tr(
                    '${activeProfile.name} · Bekleyen Sıradaki Görevler',
                  ),
                  tasks: myWaitingTasks,
                  emptyText: context.tr('Şu anda sıran gelen bir görev yok.'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _profileStatTile(
                '${_tasks.length}',
                context.tr('Toplam Aktif Görev'),
                Icons.task_alt_rounded,
                const Color(0xFF0EA5E9),
                onTap: () => _showDemoTasksSheet(
                  title: context.tr('Tüm Aktif Görevler (${_tasks.length})'),
                  tasks: _tasks,
                  emptyText: context.tr('Henüz aktif görev yok.'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          context.tr('Son Etkinliklerim'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.ink(context),
          ),
        ),
        const SizedBox(height: 10),
        if (myRecentHistory.isEmpty)
          _emptyState(
            Icons.history_toggle_off_rounded,
            context.tr('Henüz aktivite yok'),
            context.tr('Tamamladığınız görevler burada listelenecektir.'),
          )
        else
          ...myRecentHistory.map(
            (h) => Card(
              margin: const EdgeInsets.only(bottom: 9),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.secondary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          h.task,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink(context),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      _timeLabel(h.time),
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.inkMuted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _profileStatTile(
    String value,
    String label,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr(label),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.inkSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.inkMuted(context),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String subtitle) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
        child: Column(
          children: [
            Icon(icon, size: 42, color: AppColors.primary),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.inkSecondary(context),
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberProfileSheet extends StatelessWidget {
  const _MemberProfileSheet({
    required this.member,
    required this.completedCount,
    required this.activeTurnCount,
    required this.totalTeamMembers,
    required this.memberHistory,
    required this.waitingTasks,
    required this.onTapCompleted,
    required this.onTapWaiting,
    required this.onEdit,
    this.onRate,
    required this.onDelete,
    required this.timeLabel,
  });

  final MemberProfile member;
  final int completedCount;
  final int activeTurnCount;
  final int totalTeamMembers;
  final List<HistoryEntry> memberHistory;
  final List<Task> waitingTasks;
  final VoidCallback onTapCompleted;
  final VoidCallback onTapWaiting;
  final VoidCallback onEdit;
  final VoidCallback? onRate;
  final VoidCallback? onDelete;
  final String Function(DateTime) timeLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.stroke(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          CircleAvatar(
            radius: 40,
            backgroundColor: member.color,
            child: Text(
              member.avatarText,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            member.name,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.ink(context),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: member.color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  member.role,
                  style: TextStyle(
                    fontSize: 12,
                    color: member.color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'ID: ${member.memberId}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            member.bio,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.inkSecondary(context),
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _sheetStatBox(
                  '$completedCount',
                  'Tamamlanan',
                  Icons.emoji_events_rounded,
                  AppColors.warning,
                  onTap: () {
                    Navigator.pop(context);
                    onTapCompleted();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _sheetStatBox(
                  member.averagePerformanceRating != null
                      ? '${member.averagePerformanceRating!.toStringAsFixed(1)}★'
                      : '—',
                  'Performans',
                  Icons.star_rounded,
                  AppColors.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _sheetStatBox(
                  '$activeTurnCount',
                  'Bekleyen Sıra',
                  Icons.access_time_filled_rounded,
                  AppColors.primary,
                  onTap: () {
                    Navigator.pop(context);
                    onTapWaiting();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (onRate != null) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onRate,
                icon: const Icon(Icons.star_rate_rounded, size: 19),
                label: Text(context.tr('Performansını Puanla')),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: Text(context.tr('Profili Düzenle')),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.dangerSoft,
                  ),
                ),
              ],
            ],
          ),
          if (member.performanceRatings.isNotEmpty) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                context.tr(
                  'Performans Değerlendirmeleri (${member.performanceRatingCount})',
                ),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink(context),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final rev in member.performanceRatings.take(3))
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.muted(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          rev.raterName,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: AppColors.ink(context),
                          ),
                        ),
                        Text(
                          '${'★' * rev.stars} (${rev.stars}/5)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                    if (rev.tags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        rev.tags.join(' · '),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                    if (rev.comment.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        rev.comment,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          if (memberHistory.isNotEmpty) ...[
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                context.tr('Son Etkinlikler (${memberHistory.length})'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: memberHistory.length,
                itemBuilder: (context, index) {
                  final h = memberHistory[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          h.task,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          timeLabel(h.time),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sheetStatBox(
    String value,
    String label,
    IconData icon,
    Color iconColor, {
    VoidCallback? onTap,
  }) {
    return Builder(
      builder: (context) => Material(
        color: AppColors.muted(context),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Icon(icon, color: iconColor, size: 24),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.inkSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AddMemberByIdDialog extends StatefulWidget {
  const AddMemberByIdDialog({
    super.key,
    required this.existingNames,
    required this.onLookupUser,
    this.existingMemberIds = const <String>{},
    this.existingUids = const <String>{},
    this.currentUid,
  });

  final List<String> existingNames;
  final Set<String> existingMemberIds;
  final Set<String> existingUids;
  final String? currentUid;
  final Future<UserDirectoryEntry?> Function(String query) onLookupUser;

  @override
  State<AddMemberByIdDialog> createState() => _AddMemberByIdDialogState();
}

class _AddMemberByIdDialogState extends State<AddMemberByIdDialog> {
  late final TextEditingController _queryController;
  UserDirectoryEntry? _foundUser;
  String? _errorText;
  bool _searching = false;
  Color _selectedColor = profileColors.first;
  String _selectedRole = 'Üye';

  final List<String> _roles = [
    'Proje Lideri',
    'Geliştirici',
    'Tasarımcı',
    'Ev Sahibi',
    'Üye',
    'Misafir',
  ];

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _lookupUser() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _foundUser = null;
        _errorText = 'Lütfen eklemek istediğin kişinin ID\'sini yaz.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _errorText = null;
      _foundUser = null;
    });

    try {
      final entry = await widget.onLookupUser(query);
      if (!mounted) return;
      if (entry == null) {
        setState(() {
          _searching = false;
          _errorText = 'Bu ID\'ye ait kayıtlı hesap bulunamadı. Kişinin uygulamaya giriş yapıp kendi WT-... ID\'sini sana vermiş olması gerekir.';
        });
        return;
      }

      if (widget.currentUid != null && entry.uid == widget.currentUid) {
        setState(() {
          _searching = false;
          _errorText = 'Bu senin kendi ID\'n! Arkadaşının ID\'sini yazmalısın.';
        });
        return;
      }

      final normalizedCode = entry.userCode.toUpperCase();
      final alreadyAdded =
          widget.existingUids.contains(entry.uid) ||
          widget.existingMemberIds.contains(normalizedCode) ||
          widget.existingNames.contains(entry.displayName);

      if (alreadyAdded) {
        setState(() {
          _searching = false;
          _errorText =
              '${entry.displayName} (${entry.userCode}) zaten ekibinde bulunuyor.';
        });
        return;
      }

      setState(() {
        _searching = false;
        _foundUser = entry;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _errorText = 'Kişi aranırken hata oluştu: $e';
      });
    }
  }

  void _submit() {
    final entry = _foundUser;
    if (entry == null) return;
    Navigator.pop(
      context,
      MemberProfile(
        name: entry.displayName,
        uid: entry.uid,
        memberId: entry.userCode,
        bio: 'Kullanıcı ID ile eklendi (${entry.userCode})',
        color: _selectedColor,
        role: _selectedRole,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final found = _foundUser;
    return AlertDialog(
      title: Text(context.tr('ID ile Kişi Bul ve Ekle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'Herkesin profilinde kendine özel bir WT-... ID\'si bulunur. Arkadaşının verdiği ID\'yi yazıp Bul\'a bas:',
              ),
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('member-lookup-input'),
                    controller: _queryController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _lookupUser(),
                    onChanged: (_) {
                      if (_foundUser != null || _errorText != null) {
                        setState(() {
                          _foundUser = null;
                          _errorText = null;
                        });
                      }
                    },
                    decoration: InputDecoration(
                      labelText: context.tr('Kullanıcı ID veya E-posta'),
                      hintText: context.tr('Örn. WT-7K9P2M'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton.tonal(
                    key: const Key('member-lookup-button'),
                    onPressed: _searching ? null : _lookupUser,
                    child: _searching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.tr('Bul')),
                  ),
                ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDarkMode(context)
                      ? AppColors.danger.withValues(alpha: .18)
                      : AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  context.tr(_errorText!),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (found != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('member-lookup-result'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.secondarySurface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.secondary.withValues(alpha: .35),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: _selectedColor,
                      child: Text(
                        found.displayName.isNotEmpty
                            ? found.displayName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            found.displayName,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: AppColors.ink(context),
                            ),
                          ),
                          Text(
                            found.email.isNotEmpty
                                ? '${found.userCode} · ${found.email}'
                                : found.userCode,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.secondary,
                      size: 20,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                decoration: InputDecoration(labelText: context.tr('Ekip Rolü')),
                items: _roles
                    .map(
                      (r) => DropdownMenuItem(
                        value: r,
                        child: Text(context.tr(r)),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedRole = val);
                },
              ),
              const SizedBox(height: 14),
              Text(
                context.tr('Profil Rengi'),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: profileColors.map((color) {
                  final isSelected = color == _selectedColor;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = color),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: color,
                      child: isSelected
                          ? const Icon(
                              Icons.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Vazgeç')),
        ),
        FilledButton(
          key: const Key('member-lookup-add-button'),
          onPressed: found == null ? null : _submit,
          child: Text(context.tr('Ekibe Ekle')),
        ),
      ],
    );
  }
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.member, required this.existingNames});

  final MemberProfile member;
  final List<String> existingNames;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  late Color _selectedColor;
  late String _selectedRole;

  final List<String> _roles = [
    'Proje Lideri',
    'Geliştirici',
    'Tasarımcı',
    'Ev Sahibi',
    'Üye',
    'Misafir',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.member.name);
    _bioController = TextEditingController(text: widget.member.bio);
    _selectedColor = widget.member.color;
    _selectedRole = _roles.contains(widget.member.role)
        ? widget.member.role
        : _roles.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final bio = _bioController.text.trim();
    if (name.isNotEmpty && !widget.existingNames.contains(name)) {
      Navigator.pop(
        context,
        MemberProfile(
          name: name,
          memberId: widget.member.memberId,
          bio: bio,
          color: _selectedColor,
          role: _selectedRole,
          joinedAt: widget.member.joinedAt,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Profili Düzenle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: InputDecoration(labelText: context.tr('İsim')),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _bioController,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('Biyografi')),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedRole,
              decoration: InputDecoration(labelText: context.tr('Rol / Unvan')),
              items: _roles
                  .map(
                    (r) =>
                        DropdownMenuItem(value: r, child: Text(context.tr(r))),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedRole = val);
              },
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('Profil Rengi'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: profileColors.map((color) {
                final isSelected = color == _selectedColor;
                return GestureDetector(
                  onTap: () => setState(() => _selectedColor = color),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: color,
                    child: isSelected
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Vazgeç')),
        ),
        FilledButton(onPressed: _submit, child: Text(context.tr('Kaydet'))),
      ],
    );
  }
}

class _AddTaskDialog extends StatefulWidget {
  const _AddTaskDialog({required this.members, this.suggestedMember});

  final List<String> members;
  final String? suggestedMember;

  @override
  State<_AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<_AddTaskDialog> {
  late final TextEditingController _controller;
  late final TextEditingController _noteController;
  late String _selectedMember;
  int _effortPoints = 2;
  bool _manualEffort = false;
  bool _manualCategory = false;
  String _effortReason = '';
  String _category = 'Ev İşi';
  String _recurrence = 'none';
  DateTime? _dueDate;
  static const List<String> _categories = [
    'Ev İşi',
    'Proje',
    'Alışveriş',
    'Genel',
  ];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _noteController = TextEditingController();
    _selectedMember =
        (widget.suggestedMember != null &&
            widget.members.contains(widget.suggestedMember))
        ? widget.suggestedMember!
        : widget.members.first;
  }

  @override
  void dispose() {
    _controller.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onTitleChanged(String value) {
    final assessment = analyzeTaskEffort(value);
    _effortReason = assessment.reason;
    if (!_manualEffort) {
      _effortPoints = assessment.effort;
    }
    if (!_manualCategory && _categories.contains(assessment.suggestedCategory)) {
      _category = assessment.suggestedCategory;
    }
    setState(() {});
  }

  void _submit() {
    final title = _controller.text.trim();
    if (title.isNotEmpty) {
      Navigator.pop(context, {
        'title': title,
        'member': _selectedMember,
        'effortPoints': _effortPoints,
        'category': _category,
        'note': _noteController.text.trim(),
        'recurrence': _recurrence,
        'dueDate': _dueDate,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Yeni görev oluştur')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _onTitleChanged,
              decoration: InputDecoration(
                labelText: context.tr('Görev adı'),
                hintText: context.tr('Örn. Mutfak temizliği veya PR inceleme'),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (_controller.text.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.insights_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Önerilen: ${effortDifficultyLabel(_effortPoints)} ($_effortPoints/5) · $_category'
                            '${widget.suggestedMember != null ? ' · ${widget.suggestedMember}' : ''}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          if (_effortReason.isNotEmpty)
                            Text(
                              _effortReason,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.inkSecondary(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedMember,
              decoration: InputDecoration(
                labelText: context.tr('İlk sıra kimde?'),
                helperText: widget.suggestedMember != null
                    ? context.tr(
                        'Önerilen (en hafif yük): ${widget.suggestedMember}',
                      )
                    : null,
              ),
              items: widget.members
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedMember = value);
                }
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: InputDecoration(labelText: context.tr('Kategori')),
              items: _categories
                  .map(
                    (c) =>
                        DropdownMenuItem(value: c, child: Text(context.tr(c))),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _category = value;
                    _manualCategory = true;
                  });
                }
              },
            ),
            const SizedBox(height: 14),
            Text(
              context.tr(
                'Otomatik Zorluk: ${effortDifficultyLabel(_effortPoints)} ($_effortPoints efor)',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1')),
                ButtonSegment(value: 2, label: Text('2')),
                ButtonSegment(value: 3, label: Text('3')),
                ButtonSegment(value: 4, label: Text('4')),
                ButtonSegment(value: 5, label: Text('5')),
              ],
              selected: {_effortPoints},
              onSelectionChanged: (s) => setState(() {
                _manualEffort = true;
                _effortPoints = s.first;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _recurrence,
              decoration: InputDecoration(labelText: context.tr('Tekrarlama')),
              items: [
                DropdownMenuItem(value: 'none', child: Text(context.tr('Tek seferlik'))),
                DropdownMenuItem(value: 'daily', child: Text(context.tr('Günlük'))),
                DropdownMenuItem(value: 'weekly', child: Text(context.tr('Haftalık'))),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _recurrence = v);
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate ?? now,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 365)),
                );
                if (picked != null && mounted) {
                  setState(() => _dueDate = picked);
                }
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(
                _dueDate == null
                    ? context.tr('Son tarih seç (isteğe bağlı)')
                    : '${_dueDate!.day.toString().padLeft(2, '0')}.${_dueDate!.month.toString().padLeft(2, '0')}.${_dueDate!.year}',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: context.tr('Not (isteğe bağlı)'),
                hintText: context.tr('Örn. Pazar akşamına kadar'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Vazgeç')),
        ),
        FilledButton(onPressed: _submit, child: Text(context.tr('Oluştur'))),
      ],
    );
  }
}
