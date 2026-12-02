import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'authentication.dart';
import 'firebase_options.dart';
import 'groups.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const SiraKimdeApp());
}

class SiraKimdeApp extends StatelessWidget {
  const SiraKimdeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Sıra Kimde?',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF10131C),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CFF),
          brightness: Brightness.dark,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _profileKey;
  Future<void>? _profileTokenRefresh;

  Future<void> _refreshProfileToken(User user) {
    final key = '${user.uid}:${user.displayName}';
    if (_profileKey != key || _profileTokenRefresh == null) {
      _profileKey = key;
      _profileTokenRefresh = user.getIdToken(true).then<void>((_) {});
    }
    return _profileTokenRefresh!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Oturum durumu alınamadı: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) {
          return AuthPage(
            onSignIn: (email, password) async {
              await FirebaseAuth.instance.signInWithEmailAndPassword(
                email: email,
                password: password,
              );
            },
            onRegister: (displayName, email, password) async {
              final credential = await FirebaseAuth.instance
                  .createUserWithEmailAndPassword(
                    email: email,
                    password: password,
                  );
              final createdUser = credential.user!;
              await createdUser.updateDisplayName(displayName);
            },
          );
        }
        if (user.displayName?.trim().isNotEmpty != true) {
          return CompleteProfilePage(user: user);
        }
        return FutureBuilder<void>(
          future: _refreshProfileToken(user),
          builder: (context, tokenSnapshot) {
            if (tokenSnapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Profil doğrulanamadı: ${tokenSnapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () {
                            setState(() => _profileTokenRefresh = null);
                          },
                          child: const Text('Tekrar dene'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            if (tokenSnapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return GroupsPage(user: user);
          },
        );
      },
    );
  }
}

const List<Color> profileColors = [
  Color(0xFF5146A8),
  Color(0xFF236B62),
  Color(0xFFB74E4E),
  Color(0xFFB7814E),
  Color(0xFF4E8DB7),
  Color(0xFF8B7CFF),
  Color(0xFF70D6B0),
];

class MemberProfile {
  MemberProfile({
    required this.name,
    required this.color,
    this.role = 'Üye',
    this.bio = 'Ev işlerinde düzenli ve sorumluluk sahibiyim.',
    DateTime? joinedAt,
  }) : joinedAt = joinedAt ?? DateTime.now();

  String name;
  Color color;
  String role;
  String bio;
  DateTime joinedAt;

  String get avatarText => name.isNotEmpty ? name[0].toUpperCase() : '?';
}

class Task {
  Task({
    required this.title,
    required this.members,
    this.turn = 0,
    this.completedCount = 0,
  });

  final String title;
  final List<String> members;
  int turn;
  int completedCount;

  String get currentMember =>
      members.isEmpty ? '' : members[turn % members.length];
}

class HistoryEntry {
  HistoryEntry(this.task, this.member, this.time);
  final String task;
  final String member;
  final DateTime time;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  late String _activeProfileName;

  final List<MemberProfile> _members = [
    MemberProfile(
      name: 'Sinan',
      color: const Color(0xFF5146A8),
      role: 'Ev Sahibi',
      bio: 'Ev düzenine önem veririm. Görevleri zamanında tamamlarım.',
      joinedAt: DateTime.now().subtract(const Duration(days: 30)),
    ),
    MemberProfile(
      name: 'Emre',
      color: const Color(0xFF236B62),
      role: 'Üye',
      bio: 'Sorumluluklarımı aksatmam, temizliğe özen gösteririm.',
      joinedAt: DateTime.now().subtract(const Duration(days: 15)),
    ),
  ];

  late final List<Task> _tasks = [
    Task(title: 'Bulaşıkları yıka', members: _memberNames),
    Task(
      title: 'Çöpleri çıkar',
      members: _memberNames.reversed.toList(),
      turn: 1,
    ),
    Task(title: 'Ortak alanı temizle', members: _memberNames),
  ];

  final List<HistoryEntry> _history = [];

  @override
  void initState() {
    super.initState();
    _activeProfileName = _members.first.name;
  }

  List<String> get _memberNames => _members.map((m) => m.name).toList();

  int get _totalCompleted => _history.length;

  MemberProfile get _activeProfile => _getMemberProfile(_activeProfileName);

  MemberProfile _getMemberProfile(String name) {
    return _members.firstWhere(
      (m) => m.name == name,
      orElse: () => _members.isNotEmpty
          ? _members.first
          : MemberProfile(name: name, color: const Color(0xFF8B7CFF)),
    );
  }

  void _completeTask(Task task) {
    if (task.members.isEmpty) return;
    final person = task.currentMember;
    setState(() {
      _history.insert(0, HistoryEntry(task.title, person, DateTime.now()));
      task.turn = (task.turn + 1) % task.members.length;
      task.completedCount++;
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$person görevi tamamladı. Sıra ${task.currentMember} kişisinde!',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showAddTaskDialog() async {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lütfen önce ekibe en az bir kişi ekleyin.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => _AddTaskDialog(members: _memberNames),
    );

    if (result != null) {
      setState(() {
        final order = [..._memberNames];
        final first = result['member']!;
        order.remove(first);
        order.insert(0, first);
        _tasks.add(Task(title: result['title']!, members: order));
      });
    }
  }

  Future<void> _showAddMemberDialog() async {
    final newMember = await showDialog<MemberProfile>(
      context: context,
      builder: (context) => _AddMemberDialog(existingNames: _memberNames),
    );

    if (newMember != null && !_memberNames.contains(newMember.name)) {
      setState(() {
        _members.add(newMember);
        for (final task in _tasks) {
          task.members.add(newMember.name);
        }
      });
    }
  }

  void _showProfileBottomSheet(MemberProfile member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _MemberProfileSheet(
        member: member,
        completedCount: _history.where((h) => h.member == member.name).length,
        activeTurnCount: _tasks
            .where((t) => t.currentMember == member.name)
            .length,
        totalTeamMembers: _members.length,
        memberHistory: _history.where((h) => h.member == member.name).toList(),
        onEdit: () async {
          Navigator.pop(context);
          _editMemberProfile(member);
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
    setState(() {
      final index = _members.indexWhere((m) => m.name == oldName);
      if (index != -1) {
        _members[index] = updated;
      }
      if (_activeProfileName == oldName) {
        _activeProfileName = updated.name;
      }
      // Update member name across all active tasks and history records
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
            );
          }
        }
      }
    });
  }

  void _removeMember(String memberName) {
    if (_members.length <= 1) return;
    setState(() {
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
    });
  }

  String _timeLabel(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}.${time.year} • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildTasksPage(),
      _buildHistoryPage(),
      _buildTeamPage(),
      _buildMyProfilePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF8B7CFF).withValues(alpha: .18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.swap_horiz_rounded,
                color: Color(0xFFB7ADFF),
              ),
            ),
            const SizedBox(width: 11),
            const Text(
              'Sıra Kimde?',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Çıkış yap',
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
          IconButton(
            tooltip: 'Bilgi',
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'Sıra Kimde?',
              applicationVersion: '2.1',
              children: const [
                Text(
                  'Ortak görevleri adil ve sırayla takip etmenin kolay yolu.',
                ),
              ],
            ),
            icon: const Icon(Icons.info_outline_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: pages[_tab],
        ),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _showAddTaskDialog,
              icon: const Icon(Icons.add),
              label: const Text('Görev ekle'),
            )
          : _tab == 2
          ? FloatingActionButton.extended(
              onPressed: _showAddMemberDialog,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Kişi ekle'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            label: 'Görevler',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'Geçmiş',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_rounded),
            label: 'Ekip',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  Future<void> _signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(firebaseAuthErrorMessage(error))));
    }
  }

  Widget _buildTasksPage() {
    return ListView(
      key: const ValueKey('tasks'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        _welcomeCard(),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Aktif görevler',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Text(
              '${_tasks.length} görev',
              style: TextStyle(color: Colors.white.withValues(alpha: .55)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_tasks.isEmpty)
          _emptyState(
            Icons.task_alt_rounded,
            'Henüz görev yok',
            'Sağ alttaki butondan ilk görevini oluştur.',
          )
        else
          ..._tasks.map(_taskCard),
        const SizedBox(height: 12),
        _tipCard(),
      ],
    );
  }

  Widget _welcomeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF5146A8), Color(0xFF292B58)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ev İşleri',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '●  Aktif',
                  style: TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${_members.length} kişi birlikte görevleri takip ediyor',
            style: TextStyle(color: Colors.white.withValues(alpha: .75)),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _statBox('${_tasks.length}', 'Aktif görev'),
              const SizedBox(width: 10),
              _statBox('$_totalCompleted', 'Tamamlanan'),
              const SizedBox(width: 10),
              _statBox('${_members.length}', 'Ekip üyesi'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: .72),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskCard(Task task) {
    final current = task.currentMember;
    final currentProfile = _getMemberProfile(current);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1F2C),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: Colors.white.withValues(alpha: .06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFF8B7CFF).withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.task_alt_rounded,
                  color: Color(0xFFB7ADFF),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') {
                    setState(() => _tasks.remove(task));
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'delete', child: Text('Görevi sil')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 17),
          GestureDetector(
            onTap: () => _showProfileBottomSheet(currentProfile),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: currentProfile.color.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: currentProfile.color,
                    child: Text(
                      currentProfile.avatarText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ŞİMDİKİ SIRA',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.1,
                            color: Colors.white.withValues(alpha: .55),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          current,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${task.completedCount} kez tamamlandı',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: .55),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sıra: ${task.members.join('  →  ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _completeTask(task),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Tamamladım'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7567E8),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tipCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF182A2B),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline_rounded, color: Color(0xFF70D6B0)),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              'İpucu: Alt menüdeki Profil sekmesinden isminizi, biyografinizi ve istatistiklerinizi görüntüleyebilir, profili düzenleyebilirsiniz.',
              style: TextStyle(
                height: 1.4,
                fontSize: 12,
                color: Colors.white.withValues(alpha: .78),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryPage() {
    return ListView(
      key: const ValueKey('history'),
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Görev geçmişi',
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Tamamlanan görevleri ve kimin yaptığını burada görebilirsin.',
          style: TextStyle(color: Colors.white.withValues(alpha: .58)),
        ),
        const SizedBox(height: 20),
        if (_history.isEmpty)
          _emptyState(
            Icons.history_rounded,
            'Henüz geçmiş yok',
            'Bir görevi tamamladığında burada görünecek.',
          )
        else
          ..._history.map((entry) {
            final profile = _getMemberProfile(entry.member);
            return Container(
              margin: const EdgeInsets.only(bottom: 11),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1F2C),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: profile.color,
                    child: Text(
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
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.member} tamamladı',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: .65),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _timeLabel(entry.time),
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: .42),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildTeamPage() {
    return ListView(
      key: const ValueKey('team'),
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Ekibimiz',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
            ),
            Text(
              '${_members.length} Üye',
              style: TextStyle(color: Colors.white.withValues(alpha: .58)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Kişilerin üzerine tıklayarak profillerini görüntüleyebilirsiniz.',
          style: TextStyle(color: Colors.white.withValues(alpha: .58)),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1F2C),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              for (int i = 0; i < _members.length; i++) ...[
                InkWell(
                  onTap: () => _showProfileBottomSheet(_members[i]),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: _members[i].color,
                          child: Text(
                            _members[i].avatarText,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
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
                                _members[i].name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _members[i].role,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: .55),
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
                            color: const Color(0xFF8B7CFF)
                                .withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_history.where((h) => h.member == _members[i].name).length} Görev',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFB7ADFF),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white38,
                        ),
                      ],
                    ),
                  ),
                ),
                if (i != _members.length - 1)
                  Divider(
                    height: 22,
                    color: Colors.white.withValues(alpha: .07),
                  ),
              ],
            ],
          ),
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
    final myWaitingCount = _tasks
        .where((t) => t.currentMember == activeProfile.name)
        .length;
    final myRecentHistory = _history
        .where((h) => h.member == activeProfile.name)
        .toList();

    return ListView(
      key: const ValueKey('profile'),
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Profilim',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
            ),
            PopupMenuButton<String>(
              initialValue: activeProfile.name,
              onSelected: (name) => setState(() => _activeProfileName = name),
              icon: const Icon(Icons.switch_account_rounded),
              tooltip: 'Profili Değiştir',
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
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1F2C),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: .06)),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: activeProfile.color,
                child: Text(
                  activeProfile.avatarText,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                activeProfile.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: activeProfile.color.withValues(alpha: .2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  activeProfile.role,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: .9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                activeProfile.bio,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: .75),
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => _editMemberProfile(activeProfile),
                icon: const Icon(Icons.edit_note_rounded, size: 20),
                label: const Text('İsim & Biyografi Düzenle'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _profileStatTile(
                '$myCompletedCount',
                'Tamamlanan Görev',
                Icons.emoji_events_rounded,
                const Color(0xFFFFB800),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _profileStatTile(
                '${_members.length}',
                'Ekip Üyesi Sayısı',
                Icons.groups_rounded,
                const Color(0xFF70D6B0),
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
                'Bekleyen Sıram',
                Icons.access_time_filled_rounded,
                const Color(0xFF8B7CFF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _profileStatTile(
                '${_tasks.length}',
                'Toplam Aktif Görev',
                Icons.task_alt_rounded,
                const Color(0xFFB7ADFF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Son Etkinliklerim',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (myRecentHistory.isEmpty)
          _emptyState(
            Icons.history_toggle_off_rounded,
            'Henüz aktivite yok',
            'Tamamladığınız görevler burada listelenecektir.',
          )
        else
          ...myRecentHistory.map(
            (h) => Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1F2C),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF70D6B0),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        h.task,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Text(
                    _timeLabel(h.time),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: .45),
                    ),
                  ),
                ],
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
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1F2C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .04)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .15),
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
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: .6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1F2C),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: const Color(0xFF8B7CFF)),
          const SizedBox(height: 13),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .55),
              fontSize: 12,
            ),
          ),
        ],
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
    required this.onEdit,
    required this.onDelete,
    required this.timeLabel,
  });

  final MemberProfile member;
  final int completedCount;
  final int activeTurnCount;
  final int totalTeamMembers;
  final List<HistoryEntry> memberHistory;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;
  final String Function(DateTime) timeLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF161B26),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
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
              color: Colors.white.withValues(alpha: .2),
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
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: member.color.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              member.role,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: .9),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            member.bio,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: .7),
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
                  const Color(0xFFFFB800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _sheetStatBox(
                  '$totalTeamMembers',
                  'Ekip Üyesi',
                  Icons.groups_rounded,
                  const Color(0xFF70D6B0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _sheetStatBox(
                  '$activeTurnCount',
                  'Bekleyen Sıra',
                  Icons.access_time_filled_rounded,
                  const Color(0xFF8B7CFF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Profili Düzenle'),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.redAccent.withValues(alpha: .12),
                  ),
                ),
              ],
            ],
          ),
          if (memberHistory.isNotEmpty) ...[
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Son Etkinlikler (${memberHistory.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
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
                      color: const Color(0xFF1E2433),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          h.task,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          timeLabel(h.time),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: .45),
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
    Color iconColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2433),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: .6),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog({required this.existingNames});

  final List<String> existingNames;

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  Color _selectedColor = profileColors.first;
  String _selectedRole = 'Üye';

  final List<String> _roles = ['Ev Sahibi', 'Üye', 'Misafir'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _bioController = TextEditingController();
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
          bio: bio.isNotEmpty
              ? bio
              : 'Ev işlerinde düzenli ve sorumluluk sahibiyim.',
          color: _selectedColor,
          role: _selectedRole,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ekibe kişi ekle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'İsim',
                hintText: 'Örn. Ahmet',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _bioController,
              decoration: const InputDecoration(
                labelText: 'Biyografi / Not',
                hintText: 'Örn. Temizlik ve düzen konusunda titizim.',
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedRole,
              decoration: const InputDecoration(labelText: 'Rol / Unvan'),
              items: _roles
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedRole = val);
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Profil Rengi',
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
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Ekle')),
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

  final List<String> _roles = ['Ev Sahibi', 'Üye', 'Misafir'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.member.name);
    _bioController = TextEditingController(text: widget.member.bio);
    _selectedColor = widget.member.color;
    _selectedRole = widget.member.role;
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
      title: const Text('Profili Düzenle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'İsim'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _bioController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Biyografi'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedRole,
              decoration: const InputDecoration(labelText: 'Rol / Unvan'),
              items: _roles
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedRole = val);
              },
            ),
            const SizedBox(height: 16),
            const Text(
              'Profil Rengi',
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
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Kaydet')),
      ],
    );
  }
}

class _AddTaskDialog extends StatefulWidget {
  const _AddTaskDialog({required this.members});

  final List<String> members;

  @override
  State<_AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<_AddTaskDialog> {
  late final TextEditingController _controller;
  late String _selectedMember;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _selectedMember = widget.members.first;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _controller.text.trim();
    if (title.isNotEmpty) {
      Navigator.pop(context, {'title': title, 'member': _selectedMember});
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni görev oluştur'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Görev adı',
              hintText: 'Örn. Market alışverişi',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            initialValue: _selectedMember,
            decoration: const InputDecoration(labelText: 'İlk sıra kimde?'),
            items: widget.members
                .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _selectedMember = value);
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Oluştur')),
      ],
    );
  }
}
