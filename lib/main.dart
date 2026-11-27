import 'package:flutter/material.dart';

void main() => runApp(const SiraKimdeApp());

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
      home: const HomePage(),
    );
  }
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
  final List<String> _members = ['Sinan', 'Emre'];
  final List<Task> _tasks = [
    Task(title: 'Bulaşıkları yıka', members: ['Sinan', 'Emre']),
    Task(title: 'Çöpleri çıkar', members: ['Emre', 'Sinan'], turn: 1),
    Task(title: 'Ortak alanı temizle', members: ['Sinan', 'Emre']),
  ];
  final List<HistoryEntry> _history = [];

  int get _totalCompleted => _history.length;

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
        content: Text('$person görevi tamamladı. Sıra ${task.currentMember} kişisinde!'),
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
      builder: (context) => _AddTaskDialog(members: _members),
    );

    if (result != null) {
      setState(() {
        final order = [..._members];
        final first = result['member']!;
        order.remove(first);
        order.insert(0, first);
        _tasks.add(Task(title: result['title']!, members: order));
      });
    }
  }

  Future<void> _showAddMemberDialog() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _AddMemberDialog(),
    );

    if (name != null && name.isNotEmpty && !_members.contains(name)) {
      setState(() {
        _members.add(name);
        for (final task in _tasks) {
          task.members.add(name);
        }
      });
    }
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
              child: const Icon(Icons.swap_horiz_rounded,
                  color: Color(0xFFB7ADFF)),
            ),
            const SizedBox(width: 11),
            const Text('Sıra Kimde?',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Bilgi',
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'Sıra Kimde?',
              applicationVersion: 'Demo 1.0',
              children: const [
                Text('Ortak görevleri adil ve sırayla takip etmenin kolay yolu.'),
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
        ],
      ),
    );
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
            const Text('Aktif görevler',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('${_tasks.length} görev',
                style: TextStyle(color: Colors.white.withValues(alpha: .55))),
          ],
        ),
        const SizedBox(height: 12),
        if (_tasks.isEmpty)
          _emptyState(Icons.task_alt_rounded, 'Henüz görev yok',
              'Sağ alttaki butondan ilk görevini oluştur.')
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
                child: Text('Ev İşleri',
                    style:
                        TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('●  Aktif',
                    style: TextStyle(fontSize: 12, color: Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text('${_members.length} kişi birlikte görevleri takip ediyor',
              style: TextStyle(color: Colors.white.withValues(alpha: .75))),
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
            Text(value,
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11, color: Colors.white.withValues(alpha: .72))),
          ],
        ),
      ),
    );
  }

  Widget _taskCard(Task task) {
    final current = task.currentMember;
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
                child: const Icon(Icons.task_alt_rounded,
                    color: Color(0xFFB7ADFF)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(task.title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') {
                    setState(() => _tasks.remove(task));
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                      value: 'delete',
                      child: Text('Görevi sil')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 17),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFF8B7CFF).withValues(alpha: .10),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 17,
                  backgroundColor: Color(0xFF8B7CFF),
                  child: Icon(Icons.person, size: 19, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ŞİMDİKİ SIRA',
                          style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.1,
                              color: Colors.white.withValues(alpha: .55),
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(current,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Text('${task.completedCount} kez tamamlandı',
                    style: TextStyle(
                        fontSize: 10, color: Colors.white.withValues(alpha: .55))),
              ],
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
                      fontSize: 11, color: Colors.white.withValues(alpha: .55)),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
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
          const Icon(Icons.lightbulb_outline_rounded,
              color: Color(0xFF70D6B0)),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              'İpucu: Görevi bitiren kişi “Tamamladım” butonuna bastığında sıra otomatik olarak sıradaki kişiye geçer.',
              style: TextStyle(
                  height: 1.4,
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: .78)),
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
        const Text('Görev geçmişi',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Tamamlanan görevleri ve kimin yaptığını burada görebilirsin.',
            style: TextStyle(color: Colors.white.withValues(alpha: .58))),
        const SizedBox(height: 20),
        if (_history.isEmpty)
          _emptyState(Icons.history_rounded, 'Henüz geçmiş yok',
              'Bir görevi tamamladığında burada görünecek.')
        else
          ..._history.map(
            (entry) => Container(
              margin: const EdgeInsets.only(bottom: 11),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1F2C),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFF1E5949),
                    child: Icon(Icons.check, color: Color(0xFF70D6B0)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.task,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('${entry.member} tamamladı',
                            style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: .65))),
                        const SizedBox(height: 3),
                        Text(_timeLabel(entry.time),
                            style: TextStyle(
                                fontSize: 10,
                                color: Colors.white.withValues(alpha: .42))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTeamPage() {
    return ListView(
      key: const ValueKey('team'),
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Ekibimiz',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Bu gruptaki kişileri buradan yönetebilirsin.',
            style: TextStyle(color: Colors.white.withValues(alpha: .58))),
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
                Row(
                  children: [
                    CircleAvatar(
                      radius: 23,
                      backgroundColor: i % 2 == 0
                          ? const Color(0xFF5146A8)
                          : const Color(0xFF236B62),
                      child: Text(
                        _members[i].isNotEmpty
                            ? _members[i][0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Text(_members[i],
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    if (i == 0)
                      const Icon(Icons.verified_rounded,
                          color: Color(0xFF8B7CFF), size: 19),
                    if (_members.length > 1)
                      IconButton(
                        tooltip: 'Kişiyi kaldır',
                        onPressed: () => _removeMember(_members[i]),
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                  ],
                ),
                if (i != _members.length - 1)
                  Divider(height: 22, color: Colors.white.withValues(alpha: .07)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 15),
        _tipCard(),
      ],
    );
  }

  void _removeMember(String member) {
    if (_members.length <= 1) return;
    setState(() {
      _members.remove(member);
      for (final task in _tasks) {
        task.members.remove(member);
        if (task.members.isNotEmpty) {
          task.turn = task.turn % task.members.length;
        }
      }
      _tasks.removeWhere((task) => task.members.isEmpty);
    });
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
          Text(title,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: .55), fontSize: 12)),
        ],
      ),
    );
  }
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog();

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      Navigator.pop(context, text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ekibe kişi ekle'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'İsim',
          hintText: 'Örn. Ahmet',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Ekle'),
        ),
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
      Navigator.pop(context, {
        'title': title,
        'member': _selectedMember,
      });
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
        FilledButton(
          onPressed: _submit,
          child: const Text('Oluştur'),
        ),
      ],
    );
  }
}
