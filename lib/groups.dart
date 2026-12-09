import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'authentication.dart';
import 'group_service.dart';
import 'member_rating.dart';
import 'task_effort.dart';

class GroupsPage extends StatefulWidget {
  const GroupsPage({required this.user, super.key});

  final User user;

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  final _service = GroupService();
  String? _selectedGroupId;
  String? _selectedGroupName;
  GroupPreview? _pendingPreview;

  void _openGroup(String groupId, String name) {
    setState(() {
      _selectedGroupId = groupId;
      _selectedGroupName = name;
    });
  }

  void _closeGroup() {
    setState(() {
      _selectedGroupId = null;
      _selectedGroupName = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.user.displayName?.trim().isEmpty ?? true) {
      return _GroupProfileSetupPage(user: widget.user);
    }

    final preview = _pendingPreview;
    if (preview != null) {
      return GroupPreviewPage(
        service: _service,
        preview: preview,
        onBack: _closePreview,
        onJoin: _joinPreview,
      );
    }

    final groupId = _selectedGroupId;
    if (groupId != null) {
      return GroupWorkspacePage(
        user: widget.user,
        groupId: groupId,
        groupName: _selectedGroupName ?? 'Grup',
        onBack: _closeGroup,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gruplarım'),
        actions: [
          IconButton(
            tooltip: 'Çıkış yap',
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _service.watchUserGroups(widget.user.uid),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _ErrorPanel(error: snapshot.error!);
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final groups = snapshot.data?.docs ?? [];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Merhaba, ${widget.user.displayName ?? 'Kullanıcı'}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Bir grup oluştur veya davet koduyla katıl.',
                style: TextStyle(color: Colors.white.withValues(alpha: .65)),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _createGroup,
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('Grup oluştur'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _joinGroup,
                icon: const Icon(Icons.input_rounded),
                label: const Text('Davet koduyla katıl'),
              ),
              const SizedBox(height: 28),
              const Text(
                'Gruplar',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (groups.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Henüz bir grubun yok. Yeni grup oluşturabilir veya davet kodu girebilirsin.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final group in groups)
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.groups_rounded),
                      ),
                      title: Text(group.data()['name'] as String? ?? 'Grup'),
                      subtitle: Text(
                        group.data()['role'] == 'owner' ? 'Grup sahibi' : 'Üye',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _openGroup(
                        group.id,
                        group.data()['name'] as String? ?? 'Grup',
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _createGroup() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _GroupNameDialog(),
    );
    if (name == null || !mounted) return;

    try {
      final groupId = await _service.createGroup(user: widget.user, name: name);
      if (mounted) _openGroup(groupId, name.trim());
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }

  Future<void> _joinGroup() async {
    final code = await showDialog<String>(
      context: context,
      builder: (context) => const _InviteCodeDialog(),
    );
    if (code == null || !mounted) return;

    try {
      final preview = await _service.previewGroup(
        user: widget.user,
        code: code,
      );
      if (!mounted) return;
      setState(() => _pendingPreview = preview);
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }

  Future<void> _joinPreview() async {
    final preview = _pendingPreview;
    if (preview == null) return;

    try {
      final group = await _service.joinGroup(
        user: widget.user,
        code: preview.inviteCode,
      );
      if (!mounted) return;
      setState(() => _pendingPreview = null);
      _openGroup(group.id, group.name);
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }

  Future<void> _closePreview() async {
    final preview = _pendingPreview;
    if (preview == null) return;

    try {
      await _service.clearGroupPreview(user: widget.user, groupId: preview.id);
      if (mounted) setState(() => _pendingPreview = null);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }
}

class _GroupProfileSetupPage extends StatefulWidget {
  const _GroupProfileSetupPage({required this.user});

  final User user;

  @override
  State<_GroupProfileSetupPage> createState() => _GroupProfileSetupPageState();
}

class _GroupProfileSetupPageState extends State<_GroupProfileSetupPage> {
  final _nameController = TextEditingController();
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || name.length > 50) {
      setState(() => _errorMessage = 'Ad 1-50 karakter olmalı.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await widget.user.updateDisplayName(name);
      await widget.user.getIdToken(true);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() => _errorMessage = firebaseAuthErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profilini tamamla')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Grup oluşturmak veya davetle katılmak için bir profil adı ekleyin.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameController,
                  autofocus: true,
                  maxLength: 50,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveName(),
                  decoration: const InputDecoration(labelText: 'Profil adı'),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _isSaving ? null : _saveName,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Kaydet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GroupPreviewPage extends StatelessWidget {
  const GroupPreviewPage({
    required this.service,
    required this.preview,
    required this.onBack,
    required this.onJoin,
    super.key,
  });

  final GroupService service;
  final GroupPreview preview;
  final VoidCallback onBack;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Geri',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Grup önizlemesi'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: service.watchMembers(preview.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) return _ErrorPanel(error: snapshot.error!);
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final members = [...?snapshot.data?.docs];
          members.sort((left, right) {
            final leftData = left.data();
            final rightData = right.data();
            return compareMemberRecommendations(
              leftName: leftData['displayName'] as String? ?? 'Üye',
              leftRating: MemberRatingSummary.fromProfileData(leftData),
              rightName: rightData['displayName'] as String? ?? 'Üye',
              rightRating: MemberRatingSummary.fromProfileData(rightData),
            );
          });
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                preview.name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Katılmadan önce ekip profillerini inceleyin. Sıralama yıldız '
                'ortalaması ve puan sayısına dayanır; kişisel uyumluluk garantisi değildir.',
                style: TextStyle(color: Colors.white.withValues(alpha: .65)),
              ),
              const SizedBox(height: 14),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Bu grupta henüz görüntülenecek profil yok.'),
                ),
              for (final member in members)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        ((member.data()['displayName'] as String? ?? '?')
                                .isEmpty
                            ? '?'
                            : (member.data()['displayName'] as String)[0]
                                  .toUpperCase()),
                      ),
                    ),
                    title: Text(
                      member.data()['displayName'] as String? ?? 'Üye',
                    ),
                    subtitle: _MemberRatingDisplay(
                      summary: MemberRatingSummary.fromProfileData(
                        member.data(),
                      ),
                      role: member.data()['role'] == 'owner'
                          ? 'Grup sahibi'
                          : 'Üye',
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: onJoin,
          icon: const Icon(Icons.group_add_rounded),
          label: const Text('Gruba katıl'),
        ),
      ),
    );
  }
}

class GroupWorkspacePage extends StatefulWidget {
  const GroupWorkspacePage({
    required this.user,
    required this.groupId,
    required this.groupName,
    required this.onBack,
    super.key,
  });

  final User user;
  final String groupId;
  final String groupName;
  final VoidCallback onBack;

  @override
  State<GroupWorkspacePage> createState() => _GroupWorkspacePageState();
}

class _GroupWorkspacePageState extends State<GroupWorkspacePage> {
  final _service = GroupService();
  int _tab = 0;
  bool _memberProfilesReady = false;
  Object? _memberProfilesError;

  @override
  void initState() {
    super.initState();
    _prepareMemberProfiles();
  }

  Future<void> _prepareMemberProfiles() async {
    try {
      await _service.ensureMemberProfiles(widget.groupId);
      if (mounted) setState(() => _memberProfilesReady = true);
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _memberProfilesError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileError = _memberProfilesError;
    if (profileError != null) {
      return Scaffold(body: _ErrorPanel(error: profileError));
    }
    if (!_memberProfilesReady) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _service.watchGroup(widget.groupId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(body: _ErrorPanel(error: snapshot.error!));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final group = snapshot.data?.data();
        if (group == null) {
          return const Scaffold(
            body: Center(child: Text('Bu grup artık bulunamıyor.')),
          );
        }

        final memberUids = List<String>.from(group['memberUids'] as List);
        final isOwner = group['ownerUid'] == widget.user.uid;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Gruplara dön',
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: Text(group['name'] as String? ?? widget.groupName),
            actions: [
              if (isOwner)
                IconButton(
                  tooltip: 'Davetleri yönet',
                  onPressed: _showInviteManager,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                ),
              IconButton(
                tooltip: 'Çıkış yap',
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: switch (_tab) {
              0 => _TasksTab(
                service: _service,
                groupId: widget.groupId,
                user: widget.user,
                memberUids: memberUids,
              ),
              1 => _MembersTab(
                service: _service,
                groupId: widget.groupId,
                user: widget.user,
              ),
              _ => _HistoryTab(service: _service, groupId: widget.groupId),
            },
          ),
          floatingActionButton: _tab == 0
              ? FloatingActionButton.extended(
                  onPressed: _addTask,
                  icon: const Icon(Icons.add),
                  label: const Text('Görev ekle'),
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
                icon: Icon(Icons.groups_rounded),
                label: 'Ekip',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_rounded),
                label: 'Geçmiş',
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addTask() async {
    final task = await showDialog<Map<String, Object>>(
      context: context,
      builder: (context) => const _TaskNameDialog(),
    );
    if (task == null || !mounted) return;
    try {
      await _service.addTask(
        groupId: widget.groupId,
        title: task['title']! as String,
        effortPoints: task['effortPoints']! as int,
      );
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }

  Future<void> _showInviteManager() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _InviteManagerSheet(
        service: _service,
        user: widget.user,
        groupId: widget.groupId,
        groupName: widget.groupName,
      ),
    );
  }
}

class _TasksTab extends StatelessWidget {
  const _TasksTab({
    required this.service,
    required this.groupId,
    required this.user,
    required this.memberUids,
  });

  final GroupService service;
  final String groupId;
  final User user;
  final List<String> memberUids;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: service.watchMembers(groupId),
      builder: (context, memberSnapshot) {
        if (memberSnapshot.hasError) {
          return _ErrorPanel(error: memberSnapshot.error!);
        }
        if (memberSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final names = {
          for (final member in memberSnapshot.data!.docs)
            member.id: member.data()['displayName'] as String? ?? 'Üye',
        };
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: service.watchTasks(groupId),
          builder: (context, taskSnapshot) {
            if (taskSnapshot.hasError) {
              return _ErrorPanel(error: taskSnapshot.error!);
            }
            if (taskSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final tasks = taskSnapshot.data?.docs ?? [];
            if (tasks.isEmpty) {
              return const Center(child: Text('Henüz görev yok.'));
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                for (final task in tasks)
                  _TaskCard(
                    taskId: task.id,
                    data: task.data(),
                    memberUids: memberUids,
                    memberNames: names,
                    onComplete: () async {
                      try {
                        final completedUid = await service.completeTask(
                          user: user,
                          groupId: groupId,
                          taskId: task.id,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${names[completedUid] ?? 'Üye'} görevi tamamladı.',
                            ),
                          ),
                        );
                      } on GroupServiceError catch (error) {
                        if (context.mounted) _showGroupError(context, error);
                      } on FirebaseException catch (error) {
                        if (context.mounted) _showGroupError(context, error);
                      }
                    },
                    onEditEffort: () async {
                      final title = task.data()['title'] as String? ?? '';
                      final effortPoints = await showDialog<int>(
                        context: context,
                        builder: (context) => _TaskEffortDialog(
                          initialValue:
                              task.data()['effortPoints'] as int? ??
                              suggestTaskEffort(title),
                        ),
                      );
                      if (effortPoints == null || !context.mounted) return;
                      try {
                        await service.updateTaskEffort(
                          groupId: groupId,
                          taskId: task.id,
                          effortPoints: effortPoints,
                        );
                      } on GroupServiceError catch (error) {
                        if (context.mounted) _showGroupError(context, error);
                      } on FirebaseException catch (error) {
                        if (context.mounted) _showGroupError(context, error);
                      }
                    },
                    onDelete: () async {
                      try {
                        await service.deleteTask(
                          groupId: groupId,
                          taskId: task.id,
                        );
                      } on FirebaseException catch (error) {
                        if (context.mounted) _showGroupError(context, error);
                      }
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.taskId,
    required this.data,
    required this.memberUids,
    required this.memberNames,
    required this.onComplete,
    required this.onEditEffort,
    required this.onDelete,
  });

  final String taskId;
  final Map<String, dynamic> data;
  final List<String> memberUids;
  final Map<String, String> memberNames;
  final VoidCallback onComplete;
  final VoidCallback onEditEffort;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final turn = data['turn'] as int? ?? 0;
    final currentUid = memberUids.isEmpty
        ? null
        : memberUids[turn % memberUids.length];
    final currentName = currentUid == null
        ? 'Üye bulunamadı'
        : memberNames[currentUid] ?? 'Üye';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.task_alt_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    data['title'] as String? ?? 'Görev',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit-effort') onEditEffort();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'edit-effort',
                      child: Text('Efor puanını düzenle'),
                    ),
                    PopupMenuItem(value: 'delete', child: Text('Görevi sil')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (data['effortPoints'] is int)
              Text(
                'Efor: ${data['effortPoints']}/5',
                style: TextStyle(color: Colors.white.withValues(alpha: .8)),
              )
            else
              Text(
                'Efor puanı belirtilmedi',
                style: TextStyle(color: Colors.white.withValues(alpha: .8)),
              ),
            const SizedBox(height: 4),
            Text('Şimdiki sıra: $currentName'),
            const SizedBox(height: 4),
            Text(
              '${data['completedCount'] as int? ?? 0} kez tamamlandı',
              style: TextStyle(color: Colors.white.withValues(alpha: .6)),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: memberUids.isEmpty ? null : onComplete,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Tamamladım'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MembersTab extends StatelessWidget {
  const _MembersTab({
    required this.service,
    required this.groupId,
    required this.user,
  });

  final GroupService service;
  final String groupId;
  final User user;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: service.watchMembers(groupId),
      builder: (context, snapshot) {
        if (snapshot.hasError) return _ErrorPanel(error: snapshot.error!);
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final members = [...?snapshot.data?.docs];
        members.sort((left, right) {
          final leftData = left.data();
          final rightData = right.data();
          return compareMemberRecommendations(
            leftName: leftData['displayName'] as String? ?? 'Üye',
            leftRating: MemberRatingSummary.fromProfileData(leftData),
            rightName: rightData['displayName'] as String? ?? 'Üye',
            rightRating: MemberRatingSummary.fromProfileData(rightData),
          );
        });
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Önerilen ekip profilleri',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Yüksek yıldız ortalaması önce gösterilir. Puan sayısı ve profil rolü '
              'karar vermenize yardımcı olur; kişisel uyumluluk garantisi değildir.',
              style: TextStyle(color: Colors.white.withValues(alpha: .65)),
            ),
            const SizedBox(height: 12),
            for (final member in members)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      ((member.data()['displayName'] as String? ?? '?').isEmpty
                          ? '?'
                          : (member.data()['displayName'] as String)[0]
                                .toUpperCase()),
                    ),
                  ),
                  title: Text(member.data()['displayName'] as String? ?? 'Üye'),
                  subtitle: _MemberRatingDisplay(
                    summary: MemberRatingSummary.fromProfileData(member.data()),
                    role: member.data()['role'] == 'owner'
                        ? 'Grup sahibi'
                        : 'Üye',
                  ),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (context) => _MemberProfileSheet(
                      service: service,
                      groupId: groupId,
                      memberUid: member.id,
                      currentUser: user,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MemberRatingDisplay extends StatelessWidget {
  const _MemberRatingDisplay({required this.summary, this.role});

  final MemberRatingSummary summary;
  final String? role;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (role != null) ...[Text(role!), const SizedBox(height: 4)],
        if (summary.count == 0)
          const Text('Henüz puan yok')
        else
          Row(
            children: [
              _RatingStars(average: summary.average, size: 16),
              const SizedBox(width: 6),
              Text(
                '${summary.average.toStringAsFixed(1)} · ${summary.count} değerlendirme',
              ),
            ],
          ),
      ],
    );
  }
}

class _MemberProfileSheet extends StatelessWidget {
  const _MemberProfileSheet({
    required this.service,
    required this.groupId,
    required this.memberUid,
    required this.currentUser,
  });

  final GroupService service;
  final String groupId;
  final String memberUid;
  final User currentUser;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: service.watchMember(groupId, memberUid),
        builder: (context, snapshot) {
          if (snapshot.hasError) return _ErrorPanel(error: snapshot.error!);
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final member = snapshot.data?.data();
          if (member == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Bu grup üyesi artık bulunamıyor.'),
            );
          }

          final displayName = member['displayName'] as String? ?? 'Üye';
          final role = member['role'] == 'owner' ? 'Grup sahibi' : 'Üye';
          final summary = MemberRatingSummary.fromProfileData(member);

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CircleAvatar(
                  radius: 34,
                  child: Text(
                    displayName.isEmpty ? '?' : displayName[0].toUpperCase(),
                    style: const TextStyle(fontSize: 26),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(role, textAlign: TextAlign.center),
                const SizedBox(height: 20),
                Text(
                  'Ekip puanı',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                _MemberRatingDisplay(summary: summary),
                if (memberUid != currentUser.uid)
                  StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: service.watchMemberRating(
                      groupId: groupId,
                      memberUid: memberUid,
                      raterUid: currentUser.uid,
                    ),
                    builder: (context, ratingSnapshot) {
                      if (ratingSnapshot.hasError) {
                        return Text(
                          'Puanınız yüklenemedi: ${ratingSnapshot.error}',
                        );
                      }
                      final storedRating = ratingSnapshot.data
                          ?.data()?['value'];
                      final ownRating = storedRating is int
                          ? storedRating
                          : null;
                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: OutlinedButton.icon(
                          onPressed:
                              ratingSnapshot.connectionState ==
                                  ConnectionState.waiting
                              ? null
                              : () => _rateMember(context, ownRating),
                          icon: const Icon(Icons.star_rate_rounded),
                          label: Text(
                            ownRating == null ? 'Puan ver' : 'Puanını güncelle',
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _rateMember(BuildContext context, int? initialRating) async {
    final rating = await showDialog<int>(
      context: context,
      builder: (context) => _RatingDialog(initialRating: initialRating),
    );
    if (rating == null) return;

    try {
      await service.rateMember(
        user: currentUser,
        groupId: groupId,
        memberUid: memberUid,
        rating: rating,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Puanınız kaydedildi.')));
      }
    } on GroupServiceError catch (error) {
      if (context.mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (context.mounted) _showGroupError(context, error);
    }
  }
}

class _RatingDialog extends StatefulWidget {
  const _RatingDialog({required this.initialRating});

  final int? initialRating;

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  late int _rating = widget.initialRating ?? 0;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Üyeyi değerlendir'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('1 en düşük, 5 en yüksek puandır.'),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var value = 1; value <= 5; value++)
                IconButton(
                  tooltip: '$value yıldız',
                  onPressed: () => setState(() => _rating = value),
                  icon: Icon(
                    value <= _rating ? Icons.star_rounded : Icons.star_border,
                    color: const Color(0xFFFFC857),
                    size: 32,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _rating == 0
              ? null
              : () => Navigator.pop(context, _rating),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _RatingStars extends StatelessWidget {
  const _RatingStars({required this.average, required this.size});

  final double average;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 1; index <= 5; index++)
          Icon(
            average >= index
                ? Icons.star_rounded
                : average >= index - 0.5
                ? Icons.star_half_rounded
                : Icons.star_border_rounded,
            color: const Color(0xFFFFC857),
            size: size,
          ),
      ],
    );
  }
}

class _HistoryTab extends StatelessWidget {
  const _HistoryTab({required this.service, required this.groupId});

  final GroupService service;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: service.watchMembers(groupId),
      builder: (context, memberSnapshot) {
        if (memberSnapshot.hasError) {
          return _ErrorPanel(error: memberSnapshot.error!);
        }
        if (memberSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final names = {
          for (final member in memberSnapshot.data!.docs)
            member.id: member.data()['displayName'] as String? ?? 'Üye',
        };
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: service.watchHistory(groupId),
          builder: (context, historySnapshot) {
            if (historySnapshot.hasError) {
              return _ErrorPanel(error: historySnapshot.error!);
            }
            if (historySnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final history = historySnapshot.data?.docs ?? [];
            if (history.isEmpty) {
              return const Center(child: Text('Henüz görev geçmişi yok.'));
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final entry in history)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.history_rounded),
                      title: Text(entry.data()['taskTitle'] as String? ?? ''),
                      subtitle: Text(
                        '${names[entry.data()['memberUid']] ?? 'Üye'} tamamladı'
                        '${_timeSuffix(entry.data()['createdAt'])}',
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  String _timeSuffix(Object? value) {
    if (value is! Timestamp) return '';
    final time = value.toDate();
    final date =
        '${time.day.toString().padLeft(2, '0')}.'
        '${time.month.toString().padLeft(2, '0')}.${time.year}';
    final clock =
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
    return ' • $date $clock';
  }
}

class _InviteManagerSheet extends StatefulWidget {
  const _InviteManagerSheet({
    required this.service,
    required this.user,
    required this.groupId,
    required this.groupName,
  });

  final GroupService service;
  final User user;
  final String groupId;
  final String groupName;

  @override
  State<_InviteManagerSheet> createState() => _InviteManagerSheetState();
}

class _InviteManagerSheetState extends State<_InviteManagerSheet> {
  bool _isCreating = false;

  Future<void> _createInvite() async {
    setState(() => _isCreating = true);
    try {
      final code = await widget.service.createInvite(
        user: widget.user,
        groupId: widget.groupId,
      );
      if (mounted) await _shareCode(code);
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  Future<void> _shareCode(String code) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: '${widget.groupName} grup daveti',
          text:
              'Sıra Kimde? uygulamasında '
              '"${widget.groupName}" grubuna katılmak için bu davet kodunu gir:\n\n'
              '$code',
        ),
      );
    } on PlatformException catch (error) {
      if (mounted) {
        _showGroupError(
          context,
          GroupServiceError(
            'Paylaşım açılamadı: ${error.message ?? error.code}',
          ),
        );
      }
    }
  }

  Future<void> _revokeInvite(String code) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Davet iptal edilsin mi?'),
        content: const Text('Bu kodla gruba artık katılınamaz.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('İptal et'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await widget.service.revokeInvite(
        user: widget.user,
        groupId: widget.groupId,
        code: code,
      );
    } on GroupServiceError catch (error) {
      if (mounted) _showGroupError(context, error);
    } on FirebaseException catch (error) {
      if (mounted) _showGroupError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Davetler · ${widget.groupName}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _isCreating ? null : _createInvite,
              icon: _isCreating
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_link_rounded),
              label: const Text('Yeni davet kodu oluştur ve paylaş'),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: widget.service.watchInvites(
                  widget.groupId,
                  widget.user.uid,
                ),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _ErrorPanel(error: snapshot.error!);
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final invites = snapshot.data?.docs ?? [];
                  if (invites.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Henüz davet kodu yok.'),
                    );
                  }
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final invite in invites)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: SelectableText(invite.id),
                          subtitle: Text(
                            invite.data()['active'] == true
                                ? 'Aktif'
                                : 'İptal edildi',
                          ),
                          trailing: invite.data()['active'] == true
                              ? PopupMenuButton<String>(
                                  onSelected: (value) {
                                    if (value == 'share') {
                                      _shareCode(invite.id);
                                    } else if (value == 'revoke') {
                                      _revokeInvite(invite.id);
                                    }
                                  },
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(
                                      value: 'share',
                                      child: Text('Paylaş'),
                                    ),
                                    PopupMenuItem(
                                      value: 'revoke',
                                      child: Text('İptal et'),
                                    ),
                                  ],
                                )
                              : null,
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupNameDialog extends StatefulWidget {
  const _GroupNameDialog();

  @override
  State<_GroupNameDialog> createState() => _GroupNameDialogState();
}

class _GroupNameDialogState extends State<_GroupNameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Grup oluştur'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 50,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Grup adı'),
        onSubmitted: (_) => _submit(context),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => _submit(context),
          child: const Text('Oluştur'),
        ),
      ],
    );
  }

  void _submit(BuildContext context) {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }
}

class _InviteCodeDialog extends StatefulWidget {
  const _InviteCodeDialog();

  @override
  State<_InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState extends State<_InviteCodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Davet koduyla katıl'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 43,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(labelText: 'Davet kodu'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            final code = _controller.text.trim();
            if (code.isNotEmpty) Navigator.pop(context, code);
          },
          child: const Text('Gruba katıl'),
        ),
      ],
    );
  }
}

class _TaskEffortDialog extends StatefulWidget {
  const _TaskEffortDialog({required this.initialValue});

  final int initialValue;

  @override
  State<_TaskEffortDialog> createState() => _TaskEffortDialogState();
}

class _TaskEffortDialogState extends State<_TaskEffortDialog> {
  late int _effortPoints = widget.initialValue;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Efor puanını düzenle'),
      content: DropdownButtonFormField<int>(
        initialValue: _effortPoints,
        decoration: const InputDecoration(
          labelText: 'Efor (1-5)',
          helperText: 'Öneri öznel bir tahmindir.',
        ),
        items: [
          for (var points = 1; points <= 5; points++)
            DropdownMenuItem(value: points, child: Text('$points / 5')),
        ],
        onChanged: (points) {
          if (points != null) setState(() => _effortPoints = points);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _effortPoints),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _TaskNameDialog extends StatefulWidget {
  const _TaskNameDialog();

  @override
  State<_TaskNameDialog> createState() => _TaskNameDialogState();
}

class _TaskNameDialogState extends State<_TaskNameDialog> {
  final _controller = TextEditingController();
  int _effortPoints = 3;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Yeni görev oluştur'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Görev adı'),
            onChanged: (title) =>
                setState(() => _effortPoints = suggestTaskEffort(title)),
            onSubmitted: (_) => _submit(context),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ValueKey(_effortPoints),
            initialValue: _effortPoints,
            decoration: const InputDecoration(
              labelText: 'Önerilen efor (1-5)',
              helperText:
                  'Başlığa göre tahmin edilir; istediğiniz gibi değiştirin.',
            ),
            items: [
              for (var points = 1; points <= 5; points++)
                DropdownMenuItem(value: points, child: Text('$points / 5')),
            ],
            onChanged: (points) {
              if (points != null) setState(() => _effortPoints = points);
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
          onPressed: () => _submit(context),
          child: const Text('Oluştur'),
        ),
      ],
    );
  }

  void _submit(BuildContext context) {
    final title = _controller.text.trim();
    if (title.isNotEmpty) {
      Navigator.pop(context, {'title': title, 'effortPoints': _effortPoints});
    }
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final message = error is FirebaseException
        ? firestoreErrorMessage(error as FirebaseException)
        : error.toString();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}

void _showGroupError(BuildContext context, Object error) {
  final message = error is FirebaseException
      ? firestoreErrorMessage(error)
      : error.toString();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _signOut(BuildContext context) async {
  try {
    await FirebaseAuth.instance.signOut();
  } on FirebaseAuthException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(firebaseAuthErrorMessage(error))));
    }
  }
}
