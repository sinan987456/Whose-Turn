import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../group_service.dart';
import '../models/chore_models.dart';
import '../task_effort.dart';

enum AppTab {
  tasks(0, '/'),
  history(1, '/history'),
  team(2, '/team'),
  profileOrFairness(3, '/profile'),
  groups(4, '/groups');

  const AppTab(this.tabIndex, this.routePath);

  final int tabIndex;
  final String routePath;

  static AppTab fromIndex(int index) {
    for (final tab in values) {
      if (tab.tabIndex == index) return tab;
    }
    return AppTab.tasks;
  }

  static AppTab fromPath(String path) {
    switch (path) {
      case '/history':
        return AppTab.history;
      case '/team':
        return AppTab.team;
      case '/profile':
      case '/fairness':
        return AppTab.profileOrFairness;
      case '/groups':
        return AppTab.groups;
      default:
        return AppTab.tasks;
    }
  }
}

String resolveUserDisplayName(User? user) {
  if (user == null) return 'Sen';
  final dn = user.displayName?.trim() ?? '';
  if (dn.isNotEmpty) return dn;
  final emailLocal = (user.email ?? '').split('@').first.trim();
  if (emailLocal.isEmpty) return 'Sen';
  final clean = emailLocal.replaceAll(RegExp(r'[._-]+'), ' ').trim();
  if (clean.isEmpty) return 'Sen';
  return clean
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
}

/// Central ChangeNotifier state controller managing authentication session,
/// active tab/group routing state, search query, and Firestore-backed personal
/// workspace state so state is decoupled from Widgets.
class AppController extends ChangeNotifier {
  AppController({
    this.enableFirebaseSync = true,
    GroupService? groupService,
    FirebaseFirestore? firestore,
  }) : _groupServiceOverride = groupService,
       _firestoreOverride = firestore {
    _seedDefaultPersonalState(null);
    if (enableFirebaseSync) {
      _bindAuth();
    } else {
      _authReady = true;
    }
  }

  final bool enableFirebaseSync;
  final GroupService? _groupServiceOverride;
  final FirebaseFirestore? _firestoreOverride;

  GroupService? _lazyGroupService;
  GroupService get groupService => _lazyGroupService ??=
      _groupServiceOverride ?? GroupService(firestore: _firestoreOverride);

  FirebaseFirestore get _db =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<dynamic>? _userGroupsSub;

  User? _user;
  bool _authReady = false;
  Object? _authError;
  bool _isOffline = false;
  AppTab _currentTab = AppTab.tasks;
  String? _activeGroupId;
  bool _userExplicitlyPickedDemo = false;
  String _searchQuery = '';
  String _primaryUserName = 'Sen';
  String _activeProfileName = 'Sen';
  List<MemberProfile> _members = <MemberProfile>[];
  List<Task> _tasks = <Task>[];
  List<HistoryEntry> _history = <HistoryEntry>[];

  User? get user => _user;
  bool get isSignedIn => _user != null;
  bool get authReady => _authReady;
  Object? get authError => _authError;
  bool get isOffline => _isOffline;
  AppTab get currentTab => _currentTab;
  int get tabIndex => _currentTab.tabIndex;
  String? get activeGroupId => _activeGroupId;
  bool get isGroupMode => _activeGroupId != null;
  String get searchQuery => _searchQuery;
  String get primaryUserName => _primaryUserName;
  String get activeProfileName => _activeProfileName;
  String get myUserCode =>
      _user != null ? GroupService.generateUserCode(_user!.uid) : 'WT-DEMO01';

  List<MemberProfile> get members => List.unmodifiable(_members);
  List<String> get memberNames => _members.map((m) => m.name).toList();
  List<Task> get tasks => List.unmodifiable(_tasks);
  List<HistoryEntry> get history => List.unmodifiable(_history);

  static bool _isCompletionEntry(HistoryEntry h) =>
      h.effortPoints > 0 && !h.task.startsWith('[Devir]');

  int get totalCompleted => _history.where(_isCompletionEntry).length;

  MemberProfile get activeProfile => getMemberProfile(_activeProfileName);

  MemberProfile getMemberProfile(String name) {
    return _members.firstWhere(
      (m) => m.name == name,
      orElse: () => _members.isNotEmpty
          ? _members.first
          : MemberProfile(name: name, color: const Color(0xFF8B7CFF)),
    );
  }

  void _bindAuth() {
    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.userChanges().listen(
      (nextUser) {
        _authReady = true;
        _authError = null;
        _onAuthUserChanged(nextUser);
      },
      onError: (Object err) {
        _authReady = true;
        _authError = err;
        notifyListeners();
      },
    );
  }

  void _onAuthUserChanged(User? nextUser) {
    final prevUid = _user?.uid;
    _user = nextUser;
    if (nextUser == null) {
      _userGroupsSub?.cancel();
      _activeGroupId = null;
      _userExplicitlyPickedDemo = false;
      _searchQuery = '';
      _currentTab = AppTab.tasks;
      _seedDefaultPersonalState(null);
      notifyListeners();
      return;
    }

    if (prevUid != nextUser.uid) {
      _activeGroupId = null;
      _userExplicitlyPickedDemo = false;
      _searchQuery = '';
      _currentTab = AppTab.tasks;
      _seedDefaultPersonalState(nextUser);
      _bindUserGroups(nextUser.uid);
      _loadOrInitializePersonalFirestore(nextUser);
      groupService.ensureUserDirectoryProfile(nextUser).catchError((_) => '');
    } else {
      final latestName = resolveUserDisplayName(nextUser);
      if (latestName != _primaryUserName) {
        final oldName = _primaryUserName;
        _primaryUserName = latestName;
        groupService.ensureUserDirectoryProfile(nextUser).catchError((_) => '');
        final idx = _members.indexWhere((m) => m.name == oldName);
        if (idx != -1) {
          final cur = _members[idx];
          updateMember(
            oldName,
            MemberProfile(
              name: latestName,
              uid: cur.uid,
              memberId: cur.memberId,
              color: cur.color,
              role: cur.role,
              bio: cur.bio,
              joinedAt: cur.joinedAt,
            ),
          );
          return;
        }
      }
    }
    notifyListeners();
  }

  void _seedDefaultPersonalState(User? user) {
    _primaryUserName = resolveUserDisplayName(user);
    _activeProfileName = _primaryUserName;
    final code = user != null
        ? GroupService.generateUserCode(user.uid)
        : 'WT-DEMO01';
    _members = [
      MemberProfile(
        name: _primaryUserName,
        uid: user?.uid,
        memberId: code,
        color: const Color(0xFF5146A8),
        role: 'Proje Lideri',
        bio: 'Görevleri ve ekip sıralamasını düzenli takip ederim.',
        joinedAt: DateTime.now().subtract(const Duration(days: 7)),
      ),
      MemberProfile(
        name: 'Örnek Üye',
        memberId: 'WT-ORNK02',
        color: const Color(0xFF236B62),
        role: 'Üye',
        bio: 'Ortak işlerde sıramı aksatmam.',
        joinedAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    ];
    final names = _members.map((m) => m.name).toList();
    _tasks = [
      Task(title: 'Bulaşıkları yıka', members: [...names]),
      Task(
        title: 'Haftalık planlama & kontrol',
        members: names.reversed.toList(),
        turn: 1,
      ),
      Task(title: 'Ortak alanı düzenle', members: [...names]),
    ];
    _history = [];
  }

  void _bindUserGroups(String uid) {
    _userGroupsSub?.cancel();
    _userGroupsSub = groupService.watchUserGroups(uid).listen((snap) {
      final docs = (snap as QuerySnapshot).docs;
      final groupIds = docs.map((d) => d.id).toSet();
      if (_activeGroupId != null && !groupIds.contains(_activeGroupId)) {
        _activeGroupId = docs.isNotEmpty ? docs.first.id : null;
        notifyListeners();
        return;
      }
      if (!_userExplicitlyPickedDemo &&
          _activeGroupId == null &&
          docs.isNotEmpty) {
        _activeGroupId = docs.first.id;
        notifyListeners();
      }
    }, onError: (_) {});
  }

  DocumentReference<Map<String, dynamic>>? _personalDocRef(User? user) {
    if (!enableFirebaseSync || user == null) return null;
    return _db
        .collection('users')
        .doc(user.uid)
        .collection('personal_workspace')
        .doc('state');
  }

  Future<void> _loadOrInitializePersonalFirestore(User user) async {
    final docRef = _personalDocRef(user);
    if (docRef == null) return;
    try {
      final snap = await docRef.get();
      if (!snap.exists || snap.data() == null) {
        await _persistPersonalFirestore();
        return;
      }
      final data = snap.data()!;
      final rawMembers = data['members'];
      if (rawMembers is List && rawMembers.isNotEmpty) {
        _members = rawMembers
            .whereType<Map>()
            .map((m) => MemberProfile.fromMap(Map<String, dynamic>.from(m)))
            .toList();
      }
      final rawTasks = data['tasks'];
      if (rawTasks is List) {
        _tasks = [
          for (int i = 0; i < rawTasks.length; i++)
            if (rawTasks[i] is Map)
              Task.fromMap(
                'personal_$i',
                Map<String, dynamic>.from(rawTasks[i] as Map),
              ),
        ];
      }
      final rawHistory = data['history'];
      if (rawHistory is List) {
        _history = rawHistory
            .whereType<Map>()
            .map((h) => HistoryEntry.fromMap(Map<String, dynamic>.from(h)))
            .toList();
      }
      if (_members.isNotEmpty &&
          !_members.any((m) => m.name == _activeProfileName)) {
        _activeProfileName = _members.first.name;
      }
      notifyListeners();
    } catch (_) {
      // Offline / rule fallback keeps local workspace interactive.
    }
  }

  Future<void> _persistPersonalFirestore() async {
    final docRef = _personalDocRef(_user);
    if (docRef == null) return;
    try {
      await docRef.set({
        'ownerUid': _user!.uid,
        'members': _members.map((m) => m.toMap()).toList(),
        'tasks': _tasks.map((t) => t.toMap()).toList(),
        'history': _history.take(50).map((h) => h.toMap()).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Ignore transient offline write failures.
    }
  }

  void setTab(AppTab tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    notifyListeners();
  }

  void setTabIndex(int index) => setTab(AppTab.fromIndex(index));

  void setSearchQuery(String value) {
    final normalized = value.trim().toLowerCase();
    if (_searchQuery == normalized) return;
    _searchQuery = normalized;
    notifyListeners();
  }

  void selectGroup(String groupId) {
    _userExplicitlyPickedDemo = false;
    _activeGroupId = groupId;
    _currentTab = AppTab.tasks;
    notifyListeners();
  }

  void useDemoMode() {
    _userExplicitlyPickedDemo = true;
    _activeGroupId = null;
    _currentTab = AppTab.tasks;
    notifyListeners();
  }

  void setActiveProfile(String name) {
    _activeProfileName = name;
    notifyListeners();
  }

  void addTask({
    required String title,
    required String firstMember,
    int? effortPoints,
    String category = 'Genel',
    String note = '',
    DateTime? dueDate,
    String recurrence = 'none',
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || _members.isEmpty) return;
    final order = [...memberNames];
    order.remove(firstMember);
    order.insert(0, firstMember);
    final effort = (effortPoints ?? suggestTaskEffort(cleanTitle)).clamp(1, 5);
    _tasks.add(
      Task(
        title: cleanTitle,
        members: order,
        effortPoints: effort,
        category: category.trim().isEmpty ? 'Genel' : category.trim(),
        note: note.trim(),
        dueDate: dueDate,
        recurrence: recurrence,
      ),
    );
    notifyListeners();
    _persistPersonalFirestore();
  }

  /// Adds multiple preset template tasks and rotates starting turns fairly.
  int addTemplateTasks(List<({String title, String category})> presets) {
    if (presets.isEmpty || _members.isEmpty) return 0;
    final existingTitles = _tasks.map((t) => t.title.toLowerCase()).toSet();
    final names = memberNames;
    var addedCount = 0;
    for (final preset in presets) {
      final clean = preset.title.trim();
      if (clean.isEmpty || existingTitles.contains(clean.toLowerCase())) {
        continue;
      }
      final offset = (_tasks.length + addedCount) % names.length;
      final ordered = <String>[
        ...names.skip(offset),
        ...names.take(offset),
      ];
      _tasks.add(
        Task(
          title: clean,
          members: ordered,
          effortPoints: suggestTaskEffort(clean),
          category: preset.category,
        ),
      );
      existingTitles.add(clean.toLowerCase());
      addedCount++;
    }
    if (addedCount > 0) {
      notifyListeners();
      _persistPersonalFirestore();
    }
    return addedCount;
  }

  int _nextEligibleTurnIndex(Task task) {
    final len = task.members.length;
    if (len <= 1) return 0;
    final onLeave = _members
        .where((m) => m.isOnLeave)
        .map((m) => m.name)
        .toSet();
    for (var step = 1; step <= len; step++) {
      final idx = (task.turn + step) % len;
      if (!onLeave.contains(task.members[idx])) {
        return idx;
      }
    }
    return (task.turn + 1) % len;
  }

  String? completeTask(
    Task task, {
    required int effortPoints,
    int? rating,
    String note = '',
    List<String> tags = const <String>[],
  }) {
    if (task.members.isEmpty) return null;
    final person = task.currentMember;
    _history.insert(
      0,
      HistoryEntry(
        task.title,
        person,
        DateTime.now(),
        effortPoints: effortPoints,
        rating: rating,
        note: note.trim(),
        tags: List<String>.from(tags),
      ),
    );
    task.turn = _nextEligibleTurnIndex(task);
    task.completedCount++;
    if (task.recurrence == 'daily') {
      final base = task.dueDate ?? DateTime.now();
      task.dueDate = base.add(const Duration(days: 1));
    } else if (task.recurrence == 'weekly') {
      final base = task.dueDate ?? DateTime.now();
      task.dueDate = base.add(const Duration(days: 7));
    }
    notifyListeners();
    _persistPersonalFirestore();
    return task.currentMember;
  }

  /// Counts consecutive days (ending today or yesterday) with >=1 completed task.
  int currentStreakDays([DateTime? now]) {
    final completions = _history.where(_isCompletionEntry).toList();
    if (completions.isEmpty) return 0;
    final ref = now ?? DateTime.now();
    final daySet = <DateTime>{
      for (final h in completions) DateTime(h.time.year, h.time.month, h.time.day),
    };
    var cursor = DateTime(ref.year, ref.month, ref.day);
    if (!daySet.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!daySet.contains(cursor)) return 0;
    }
    var streak = 0;
    while (daySet.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Number of tasks completed in the last 7 days.
  int weeklyCompletedCount([DateTime? now]) {
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 7));
    return _history
        .where((h) => _isCompletionEntry(h) && h.time.isAfter(cutoff))
        .length;
  }

  void skipTaskTurn(Task task) {
    if (task.members.isEmpty) return;
    task.turn = _nextEligibleTurnIndex(task);
    notifyListeners();
    _persistPersonalFirestore();
  }

  void assignTaskTurn(Task task, String memberName) {
    final idx = task.members.indexOf(memberName);
    if (idx == -1) return;
    task.turn = idx;
    notifyListeners();
    _persistPersonalFirestore();
  }

  void updateTaskDetails(
    Task task, {
    int? effortPoints,
    String? category,
    String? note,
  }) {
    if (effortPoints != null) {
      task.effortPoints = effortPoints.clamp(1, 5);
    }
    if (category != null && category.trim().isNotEmpty) {
      task.category = category.trim();
    }
    if (note != null) {
      task.note = note.trim();
    }
    notifyListeners();
    _persistPersonalFirestore();
  }

  /// Total effort points earned per member from completion history.
  Map<String, int> memberEffortTotals() {
    final totals = <String, int>{for (final m in _members) m.name: 0};
    for (final h in _history) {
      totals[h.member] = (totals[h.member] ?? 0) + h.effortPoints;
    }
    return totals;
  }

  /// Average peer rating per member (null when unrated).
  Map<String, double?> memberAverageRatings() {
    final sum = <String, int>{};
    final count = <String, int>{};
    for (final h in _history) {
      if (h.rating != null) {
        sum[h.member] = (sum[h.member] ?? 0) + h.rating!;
        count[h.member] = (count[h.member] ?? 0) + 1;
      }
    }
    return {
      for (final m in _members)
        m.name: count[m.name] == null ? null : sum[m.name]! / count[m.name]!,
    };
  }

  /// Reassigns pending task turns in order of lowest cumulative effort load,
  /// automatically skipping members marked as on leave when active members exist.
  int balanceTaskTurns() {
    if (_members.isEmpty || _tasks.isEmpty) return 0;
    final runningEffort = memberEffortTotals();
    final onLeaveNames = _members
        .where((m) => m.isOnLeave)
        .map((m) => m.name)
        .toSet();
    var updated = 0;
    final sortedTasks = [..._tasks]
      ..sort((a, b) => b.effortPoints.compareTo(a.effortPoints));
    for (final task in sortedTasks) {
      if (task.members.isEmpty) continue;
      final eligible = task.members
          .where((m) => !onLeaveNames.contains(m))
          .toList();
      final pool = eligible.isNotEmpty ? eligible : task.members;
      var bestMember = pool.first;
      var bestLoad = runningEffort[bestMember] ?? 0;
      for (final m in pool) {
        final load = runningEffort[m] ?? 0;
        if (load < bestLoad) {
          bestLoad = load;
          bestMember = m;
        }
      }
      final idx = task.members.indexOf(bestMember);
      if (idx != -1 && task.turn != idx) {
        task.turn = idx;
        updated++;
      }
      runningEffort[bestMember] =
          (runningEffort[bestMember] ?? 0) + task.effortPoints;
    }
    notifyListeners();
    _persistPersonalFirestore();
    return updated;
  }

  /// Returns the active (not on-leave) member with the lowest cumulative effort.
  String suggestFairestAssignee() {
    if (_members.isEmpty) return '';
    final efforts = memberEffortTotals();
    final active = _members.where((m) => !m.isOnLeave).toList();
    final pool = active.isNotEmpty ? active : _members;
    pool.sort((a, b) => (efforts[a.name] ?? 0).compareTo(efforts[b.name] ?? 0));
    return pool.first.name;
  }

  /// Toggles out-of-office / leave mode for a member and rebalances tasks if needed.
  bool toggleMemberLeave(String memberName) {
    final idx = _members.indexWhere((m) => m.name == memberName);
    if (idx == -1) return false;
    final nextState = !_members[idx].isOnLeave;
    _members[idx].isOnLeave = nextState;
    if (nextState) {
      balanceTaskTurns();
    } else {
      notifyListeners();
      _persistPersonalFirestore();
    }
    return nextState;
  }

  /// Formally hands over / swaps a task to another teammate with an audit trail entry.
  bool swapTaskWith(
    Task task,
    String targetMember, {
    String reason = '',
  }) {
    final idx = task.members.indexOf(targetMember);
    if (idx == -1 || task.currentMember == targetMember) return false;
    final fromMember = task.currentMember;
    task.turn = idx;
    final cleanReason = reason.trim();
    _history.insert(
      0,
      HistoryEntry(
        '[Devir] ${task.title}',
        '$fromMember → $targetMember',
        DateTime.now(),
        effortPoints: 0,
        note: cleanReason.isEmpty ? 'Görev devri gerçekleştirildi.' : cleanReason,
        tags: const ['Devir'],
      ),
    );
    notifyListeners();
    _persistPersonalFirestore();
    return true;
  }

  void addSubtask(Task task, String title) {
    final clean = title.trim();
    if (clean.isEmpty) return;
    task.subtasks.add(TaskSubtask(title: clean));
    notifyListeners();
    _persistPersonalFirestore();
  }

  void toggleSubtask(Task task, int index) {
    if (index < 0 || index >= task.subtasks.length) return;
    task.subtasks[index].done = !task.subtasks[index].done;
    notifyListeners();
    _persistPersonalFirestore();
  }

  /// Computes group workload fairness balance score (0-100%).
  int computeGroupBalanceScore() {
    if (_members.length <= 1) return 100;
    final efforts = memberEffortTotals();
    final total = efforts.values.fold<int>(0, (acc, v) => acc + v);
    if (total == 0) return 100;
    final expected = 100.0 / _members.length;
    var deviation = 0.0;
    for (final m in _members) {
      final share = ((efforts[m.name] ?? 0) / total) * 100.0;
      deviation += (share - expected).abs();
    }
    return (100 - (deviation / 2.0)).round().clamp(0, 100);
  }

  /// Returns formal recognition badges earned by a member.
  List<String> computeMemberBadges(MemberProfile member) {
    final badges = <String>[];
    final avg = member.averagePerformanceRating;
    if (avg != null && avg >= 4.5 && member.performanceRatingCount >= 1) {
      badges.add('Yüksek Güvenilirlik');
    }
    final memberHistory = _history.where((h) => h.member == member.name).toList();
    final hardCount = memberHistory.where((h) => h.effortPoints >= 4).length;
    if (hardCount >= 1) {
      badges.add('Kritik Görev Uzmanı');
    }
    if (memberHistory.length >= 3) {
      badges.add('Düzenli Katkı');
    }
    if (!member.isOnLeave && currentStreakDays() >= 2 && memberHistory.isNotEmpty) {
      badges.add('Aktif Seri');
    }
    return badges;
  }

  /// Builds a formal weekly executive summary text suitable for sharing.
  String buildWeeklySummaryReport({String workspaceName = 'Whose Turn'}) {
    final balance = computeGroupBalanceScore();
    final efforts = memberEffortTotals();
    final totalEffort = efforts.values.fold<int>(0, (acc, v) => acc + v);
    final weeklyDone = weeklyCompletedCount();
    final streak = currentStreakDays();
    final sorted = [..._members]
      ..sort((a, b) => (efforts[b.name] ?? 0).compareTo(efforts[a.name] ?? 0));

    final buf = StringBuffer()
      ..writeln('WHOSE TURN — HAFTALIK ADALET & PERFORMANS RAPORU')
      ..writeln('Alan: $workspaceName')
      ..writeln('Denge Skoru: %$balance | Son 7 Gün: $weeklyDone görev | Toplam Efor: $totalEffort | Seri: $streak gün')
      ..writeln('--- Üye Dağılımı ---');
    for (final m in sorted) {
      final ef = efforts[m.name] ?? 0;
      final avg = m.averagePerformanceRating;
      final ratingStr = avg != null ? '${avg.toStringAsFixed(1)}★' : '-';
      final leaveTag = m.isOnLeave ? ' [İzinli]' : '';
      buf.writeln('• ${m.name}$leaveTag (${m.role}): $ef efor | Performans: $ratingStr');
    }
    if (_tasks.isNotEmpty) {
      buf.writeln('--- Aktif Sıradaki Görevler ---');
      for (final t in _tasks.take(6)) {
        buf.writeln('• ${t.title} (${t.effortPoints}/5 efor) → ${t.currentMember}');
      }
    }
    return buf.toString().trim();
  }

  /// Exports completion & handover history as a formal CSV table.
  String buildHistoryCsvExport() {
    String esc(String s) => '"${s.replaceAll('"', '""')}"';
    final buf = StringBuffer()..writeln('Tarih,Gorev,Uye,Efor,Puan,Etiketler,Not');
    for (final h in _history) {
      buf.writeln(
        '${esc(h.time.toIso8601String())},'
        '${esc(h.task)},'
        '${esc(h.member)},'
        '${h.effortPoints},'
        '${h.rating ?? ''},'
        '${esc(h.tags.join('; '))},'
        '${esc(h.note)}',
      );
    }
    return buf.toString().trim();
  }

  void deleteTask(Task task) {
    _tasks.remove(task);
    notifyListeners();
    _persistPersonalFirestore();
  }

  /// Restores a deleted task at [index] (used by Undo SnackBar).
  void restoreTask(Task task, [int? index]) {
    if (_tasks.contains(task)) return;
    if (index != null && index >= 0 && index <= _tasks.length) {
      _tasks.insert(index, task);
    } else {
      _tasks.add(task);
    }
    notifyListeners();
    _persistPersonalFirestore();
  }

  void addTaskComment(Task task, {required String author, required String text}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    task.comments.add(TaskComment(author: author, text: clean));
    notifyListeners();
    _persistPersonalFirestore();
  }

  void updateMemberPhoto(String memberName, String? base64Photo) {
    final idx = _members.indexWhere((m) => m.name == memberName);
    if (idx == -1) return;
    _members[idx].photoBase64 = base64Photo;
    notifyListeners();
    _persistPersonalFirestore();
  }

  bool toggleMemberAdmin(String memberName) {
    final idx = _members.indexWhere((m) => m.name == memberName);
    if (idx == -1) return false;
    final next = !_members[idx].isAdmin;
    _members[idx].isAdmin = next;
    notifyListeners();
    _persistPersonalFirestore();
    return next;
  }

  void addMember(MemberProfile member) {
    final alreadyExists = _members.any(
      (m) =>
          m.name == member.name ||
          m.memberId.toUpperCase() == member.memberId.toUpperCase() ||
          (member.uid != null && m.uid == member.uid),
    );
    if (alreadyExists) return;
    _members.add(member);
    for (final task in _tasks) {
      task.members.add(member.name);
    }
    notifyListeners();
    _persistPersonalFirestore();
  }

  /// Submits or updates a 1-5 star performance rating for a teammate.
  /// Returns false if self-rating is attempted or target is not found.
  bool rateMemberPerformance({
    required String targetMemberName,
    required String raterName,
    required int stars,
    List<String> tags = const <String>[],
    String comment = '',
  }) {
    if (targetMemberName.trim().toLowerCase() ==
        raterName.trim().toLowerCase()) {
      return false;
    }
    final idx = _members.indexWhere((m) => m.name == targetMemberName);
    if (idx == -1) return false;
    final member = _members[idx];
    final clampedStars = stars.clamp(1, 5);
    final updatedRatings = List<MemberPerformanceRating>.from(
      member.performanceRatings,
    );
    updatedRatings.removeWhere((r) => r.raterName == raterName);
    updatedRatings.insert(
      0,
      MemberPerformanceRating(
        raterName: raterName,
        stars: clampedStars,
        tags: List<String>.from(tags),
        comment: comment.trim(),
      ),
    );
    member.performanceRatings = updatedRatings;
    notifyListeners();
    _persistPersonalFirestore();
    return true;
  }

  Future<UserDirectoryEntry?> findUserByIdOrEmail(String query) {
    return groupService.findUserByIdOrEmail(query);
  }

  void updateMember(String oldName, MemberProfile updated) {
    final index = _members.indexWhere((m) => m.name == oldName);
    if (index != -1) {
      _members[index] = updated;
    }
    if (_activeProfileName == oldName) {
      _activeProfileName = updated.name;
    }
    if (oldName != updated.name) {
      for (final task in _tasks) {
        for (int i = 0; i < task.members.length; i++) {
          if (task.members[i] == oldName) {
            task.members[i] = updated.name;
          }
        }
      }
      for (int i = 0; i < _history.length; i++) {
        if (_history[i].member == oldName) {
          _history[i] = HistoryEntry(
            _history[i].task,
            updated.name,
            _history[i].time,
            effortPoints: _history[i].effortPoints,
            rating: _history[i].rating,
          );
        }
      }
    }
    notifyListeners();
    _persistPersonalFirestore();
  }

  void removeMember(String memberName) {
    if (_members.length <= 1) return;
    _members.removeWhere((m) => m.name == memberName);
    if (_activeProfileName == memberName) {
      _activeProfileName = _members.first.name;
    }
    for (final task in _tasks) {
      task.members.remove(memberName);
      if (task.members.isNotEmpty) {
        task.turn = task.turn % task.members.length;
      }
    }
    _tasks.removeWhere((task) => task.members.isEmpty);
    notifyListeners();
    _persistPersonalFirestore();
  }

  Future<void> signInWithEmail(String email, String password) async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider();
    final cred = await FirebaseAuth.instance.signInWithProvider(provider);
    final user = cred.user;
    if (user != null) {
      await groupService
          .ensureUserDirectoryProfile(user)
          .catchError((_) => '');
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> registerWithEmail(
    String email,
    String password, {
    String? displayName,
  }) async {
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final clean = displayName?.trim() ?? '';
    final user = cred.user;
    if (user != null) {
      if (clean.isNotEmpty) {
        await user.updateDisplayName(clean);
        await user.reload();
      }
      final latestUser = FirebaseAuth.instance.currentUser ?? user;
      await groupService
          .ensureUserDirectoryProfile(latestUser)
          .catchError((_) => '');
    }
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }

  Future<void> sendEmailVerification() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current != null && !current.emailVerified) {
      await current.sendEmailVerification();
    }
  }

  Future<void> updatePassword(String newPassword) async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null) return;
    await current.updatePassword(newPassword);
  }

  Future<void> deleteAccountPermanently() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null) return;
    final personalRef = _personalDocRef(current);
    if (personalRef != null) {
      await personalRef.delete().catchError((_) {});
    }
    await current.delete();
  }

  Future<void> retrySync() async {
    final current = _user;
    if (current == null || !enableFirebaseSync) return;
    try {
      await _loadOrInitializePersonalFirestore(current);
      if (_isOffline) {
        _isOffline = false;
        notifyListeners();
      }
    } catch (_) {
      if (!_isOffline) {
        _isOffline = true;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userGroupsSub?.cancel();
    super.dispose();
  }
}
