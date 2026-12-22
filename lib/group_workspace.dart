import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'ai_chatbot_service.dart';
import 'ai_chatbot_sheet.dart';
import 'app_localization.dart';
import 'app_theme.dart';
import 'availability.dart';
import 'availability_card.dart';
import 'complete_task_sheet.dart';
import 'fairness_service.dart';
import 'fairness_tab.dart';
import 'group_category.dart';
import 'group_service.dart';
import 'group_sync_service.dart';
import 'member_rating.dart';
import 'superapp_widgets.dart';
import 'task_effort.dart';
import 'workload_summary_card.dart';

class GroupWorkspaceView extends StatefulWidget {
  const GroupWorkspaceView({
    required this.user,
    required this.groupId,
    required this.selectedTab,
    required this.onSwitchToGroups,
    required this.onExitGroupMode,
    this.onSwitchToTab,
    this.searchQuery = '',
    super.key,
  });

  final User user;
  final String groupId;
  final int selectedTab;
  final VoidCallback onSwitchToGroups;
  final VoidCallback onExitGroupMode;
  final ValueChanged<int>? onSwitchToTab;
  final String searchQuery;

  @override
  State<GroupWorkspaceView> createState() => GroupWorkspaceViewState();
}

class GroupWorkspaceViewState extends State<GroupWorkspaceView> {
  final GroupService _service = GroupService();
  final FairnessService _fairnessService = FairnessService();

  String _taskFilter = 'all'; // all | turn | open
  String? _historyMemberFilter;
  bool _savingAvailability = false;
  bool _uploadingTask = false;
  String? _ensuredGroupId;
  GroupSyncState? _latestSyncState;
  List<QueryDocumentSnapshot> _latestTasks = const <QueryDocumentSnapshot>[];
  List<QueryDocumentSnapshot> _latestHistory = const <QueryDocumentSnapshot>[];

  void openAiChatbot() {
    final state = _latestSyncState;
    if (state == null) return;
    _openLiveAiChatbot(state, _latestTasks, _latestHistory);
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr(msg)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _ensureMemberInitialized(GroupSyncState state) {
    if (_ensuredGroupId == widget.groupId) return;
    _ensuredGroupId = widget.groupId;
    final hasDoc =
        state.memberProfiles.containsKey(widget.user.uid) &&
        state.memberProfiles[widget.user.uid]?.containsKey('availability') ==
            true;
    if (!hasDoc) {
      _service.ensureGroupMember(
        user: widget.user,
        groupId: widget.groupId,
        isOwner: state.ownerUid == widget.user.uid,
      );
    }
    _service.cleanupExpiredProofs(groupId: widget.groupId).catchError((_) => 0);
  }

  Future<void> openAddTaskDialog() async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GroupTaskDialog(
        fairnessService: _fairnessService,
        geminiApiKey: GroupSyncService.geminiApiKey.value,
      ),
    );
    if (res == null || !mounted) return;
    try {
      await _service.addTask(
        user: widget.user,
        groupId: widget.groupId,
        title: res['title'] as String,
        effortPoints: res['effortPoints'] as int,
        mode: res['mode'] as String,
        preferredSlot: res['preferredSlot'] as String,
        recurrence: res['recurrence'] as String,
      );
      _showMsg('Görev gruba eklendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _editTask(
    String taskId,
    String title,
    int effort,
    String mode,
    String preferredSlot,
    String recurrence,
  ) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GroupTaskDialog(
        fairnessService: _fairnessService,
        geminiApiKey: GroupSyncService.geminiApiKey.value,
        initialTitle: title,
        initialEffort: effort,
        initialMode: mode,
        initialPreferredSlot: preferredSlot,
        initialRecurrence: recurrence,
      ),
    );
    if (res == null || !mounted) return;
    try {
      await _service.updateTask(
        groupId: widget.groupId,
        taskId: taskId,
        title: res['title'] as String,
        effortPoints: res['effortPoints'] as int,
        mode: res['mode'] as String,
        preferredSlot: res['preferredSlot'] as String,
        recurrence: res['recurrence'] as String,
      );
      _showMsg('Görev güncellendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _completeTask({
    required GroupSyncState state,
    required String taskId,
    required String title,
    required int effort,
    required String mode,
    required String preferredSlot,
    required String assignedName,
  }) async {
    if (_uploadingTask) return;
    final res = await showCompleteTaskSheet(
      context,
      taskTitle: title,
      memberName: mode == 'open'
          ? (state.memberNames[widget.user.uid] ?? 'Sen')
          : assignedName,
      initialEffort: effort,
      showRating: false,
      showNoteAndPhoto: true,
    );
    if (res == null || !mounted) return;

    setState(() => _uploadingTask = true);
    try {
      UploadedProof? proof;
      if (res.photoBytes != null) {
        proof = await _service.uploadTaskProof(
          groupId: widget.groupId,
          taskId: taskId,
          bytes: res.photoBytes!,
          extension: res.photoExtension,
        );
      }

      await _service.completeTaskTurn(
        user: widget.user,
        groupId: widget.groupId,
        taskId: taskId,
        note: res.note,
        proofImageUrl: proof?.url,
        proofStoragePath: proof?.storagePath,
        effortPointsOverride: res.effortPoints,
        completedEffortByUid: state.completedEffortByUid,
        availableUids: state.availableUidsFor(preferredSlot: preferredSlot),
      );
      _showMsg(
        proof != null
            ? 'Görev fotoğraflı kanıtla tamamlandı (7 gün saklanır).'
            : 'Görev tamamlandı.',
      );
    } catch (e) {
      _showMsg('Tamamlama hatası: $e');
    } finally {
      if (mounted) setState(() => _uploadingTask = false);
    }
  }

  Future<void> _claimTask(String taskId) async {
    try {
      await _service.claimTask(
        user: widget.user,
        groupId: widget.groupId,
        taskId: taskId,
      );
      _showMsg('Görevi sahiplendin.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _unclaimTask(String taskId) async {
    try {
      await _service.unclaimTask(
        user: widget.user,
        groupId: widget.groupId,
        taskId: taskId,
      );
      _showMsg('Görev tekrar açığa bırakıldı.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _skipTaskTurn(String taskId) async {
    try {
      await _service.skipTaskTurn(groupId: widget.groupId, taskId: taskId);
      _showMsg('Sıra bir sonraki üyeye geçirildi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _deleteTask(String taskId) async {
    try {
      await _service.deleteTask(groupId: widget.groupId, taskId: taskId);
      _showMsg('Görev silindi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _openPeerReviewDialog({
    required String historyId,
    required String taskTitle,
    required String performerName,
  }) async {
    final result = await showDialog<_PeerReviewResult>(
      context: context,
      builder: (_) =>
          _PeerReviewDialog(taskTitle: taskTitle, performerName: performerName),
    );
    if (result == null || !mounted) return;
    try {
      await _service.submitTaskReview(
        user: widget.user,
        groupId: widget.groupId,
        historyId: historyId,
        rating: result.rating,
        tags: result.tags,
        comment: result.comment,
      );
      _showMsg('Akran değerlendirmesi kaydedildi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  void _openReviewsSheet({
    required String historyId,
    required String taskTitle,
    required Map<String, String> memberNames,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        builder: (context, scrollCtrl) {
          return StreamBuilder(
            stream: _service.watchTaskReviews(widget.groupId, historyId),
            builder: (context, snapshot) {
              final docs =
                  (snapshot.data as QuerySnapshot?)?.docs ??
                  const <QueryDocumentSnapshot>[];
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('$taskTitle · Değerlendirmeler'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (docs.isEmpty)
                      Expanded(
                        child: Center(
                          child: Text(
                            context.tr('Henüz akran değerlendirmesi yok.'),
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ListView.builder(
                          controller: scrollCtrl,
                          itemCount: docs.length,
                          itemBuilder: (_, index) {
                            final data =
                                (docs[index].data() as Map<String, dynamic>?) ??
                                const {};
                            final raterUid =
                                data['reviewerUid']?.toString() ??
                                docs[index].id;
                            final raterName = memberNames[raterUid] ?? 'Üye';
                            final rating =
                                (data['rating'] as num?)?.toInt() ?? 0;
                            final tags = ((data['tags'] as List?) ?? const [])
                                .map((e) => e.toString())
                                .toList();
                            final comment =
                                (data['comment'] as String?)?.trim() ?? '';

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          raterName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              color: Colors.amber,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 4),
                                            Text('$rating/5'),
                                          ],
                                        ),
                                      ],
                                    ),
                                    if (tags.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          for (final tag in tags)
                                            Chip(
                                              label: Text(
                                                context.tr(tag),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                ),
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                        ],
                                      ),
                                    ],
                                    if (comment.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(comment),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildProofImage(
    String url, {
    double? height,
    BoxFit fit = BoxFit.cover,
  }) {
    Widget fallback([String message = 'Fotoğraf kanıtı yüklenemedi']) =>
        Container(
          height: height ?? 64,
          color: AppColors.surfaceMuted,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(16),
          child: Text(
            context.tr(message),
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        );

    if (url.startsWith('data:image')) {
      final commaIdx = url.indexOf(',');
      if (commaIdx != -1) {
        try {
          final bytes = base64Decode(url.substring(commaIdx + 1));
          return Image.memory(
            bytes,
            height: height,
            width: height != null ? double.infinity : null,
            fit: fit,
            errorBuilder: (_, _, _) => fallback(),
          );
        } catch (_) {
          return fallback();
        }
      }
      return fallback();
    }

    return Image.network(
      url,
      height: height,
      width: height != null ? double.infinity : null,
      fit: fit,
      errorBuilder: (_, _, _) => fallback(),
    );
  }

  void _openPhotoDialog(String url, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      ctx.tr('$title · Fotoğraf Kanıtı'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: _buildProofImage(url, fit: BoxFit.contain),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _rateMember(String memberUid, String memberName) async {
    final rating = await showDialog<int>(
      context: context,
      builder: (_) => _RateMemberDialog(memberName: memberName),
    );
    if (rating == null || !mounted) return;
    try {
      await _service.rateMember(
        user: widget.user,
        groupId: widget.groupId,
        memberUid: memberUid,
        rating: rating,
      );
      _showMsg('$memberName için $rating yıldız kaydedildi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _editMyProfile(GroupSyncState state) async {
    final profile = state.memberProfiles[widget.user.uid] ?? const {};
    final initialName =
        state.memberNames[widget.user.uid] ??
        widget.user.displayName ??
        widget.user.email?.split('@').first ??
        'Üye';
    final initialRole =
        profile['role']?.toString() ?? state.category.rolePresets.last;
    final initialBio = profile['bio']?.toString() ?? '';
    final initialSkills = ((profile['skills'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _EditGroupProfileDialog(
        initialName: initialName,
        initialRole: initialRole,
        initialBio: initialBio,
        initialSkills: initialSkills,
        roleOptions: state.category.rolePresets,
      ),
    );
    if (result == null || !mounted) return;
    try {
      await _service.updateMemberProfile(
        groupId: widget.groupId,
        uid: widget.user.uid,
        displayName: result['displayName'] as String,
        role: result['role'] as String,
        bio: result['bio'] as String,
        skills: (result['skills'] as List<String>?) ?? const <String>[],
      );
      _showMsg('Ekip profilin güncellendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _openInviteDialog(GroupSyncState state) async {
    try {
      final code = state.inviteCode.isNotEmpty
          ? state.inviteCode
          : await _service.createInvite(
              user: widget.user,
              groupId: widget.groupId,
            );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.tr('Grup Davet Kodu')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  '${state.groupName} grubuna katılmak için bu kodu paylaş:',
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                code,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 3,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final newCode = await _service.createInvite(
                  user: widget.user,
                  groupId: widget.groupId,
                  forceRegenerate: true,
                );
                _showMsg('Yeni davet kodu oluşturuldu: $newCode');
              },
              child: Text(ctx.tr('Yenile')),
            ),
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                _showMsg('Davet kodu kopyalandı.');
              },
              child: Text(ctx.tr('Kopyala')),
            ),
            FilledButton.icon(
              onPressed: () {
                SharePlus.instance.share(
                  ShareParams(
                    text: context.tr(
                      'Sıra Kimde? "{group}" grubuna katıl! Davet kodu: {code}',
                      {'group': state.groupName, 'code': code},
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.share_rounded, size: 18),
              label: Text(ctx.tr('Paylaş')),
            ),
          ],
        ),
      );
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _openGroupSettings(GroupSyncState state) async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GroupSettingsDialog(state: state),
    );
    if (res == null || !mounted) return;
    try {
      await _service.updateGroupSettings(
        groupId: widget.groupId,
        name: res['name'] as String,
        category: res['category'] as GroupCategory,
        description: res['description'] as String,
        lookingFor: res['lookingFor'] as List<String>,
        isPublic: res['isPublic'] as bool,
      );
      _showMsg('Grup ayarları güncellendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Geçmişi Temizle')),
        content: Text(ctx.tr('Tüm tamamlanan görev geçmişi silinsin mi?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('İptal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Temizle')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _service.clearHistory(groupId: widget.groupId);
      setState(() => _historyMemberFilter = null);
      _showMsg('Geçmiş temizlendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _leaveGroup(String groupName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Gruptan Ayrıl')),
        content: Text(ctx.tr('"$groupName" grubundan ayrılmak istiyor musun?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('İptal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Ayrıl')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _service.leaveGroup(user: widget.user, groupId: widget.groupId);
      widget.onExitGroupMode();
      _showMsg('Gruptan ayrıldın.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  void _openLiveAiChatbot(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    List<QueryDocumentSnapshot> history,
  ) {
    final completedByUid = <String, int>{};
    final historySnapshots = <ChatbotHistorySnapshot>[];

    for (final doc in history) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final uid = (data['completedByUid'] as String?) ?? '';
      final memberName =
          (data['completedByName'] as String?) ??
          state.memberNames[uid] ??
          'Üye';
      if (uid.isNotEmpty) {
        completedByUid[uid] = (completedByUid[uid] ?? 0) + 1;
      }
      final rawTime = data['completedAt'];
      final completedAt = rawTime is Timestamp
          ? rawTime.toDate()
          : DateTime.now();
      final reviewCount = (data['reviewCount'] as num?)?.toInt() ?? 0;
      final reviewTotal = (data['reviewTotal'] as num?)?.toInt() ?? 0;
      final avgRating = reviewCount > 0 ? (reviewTotal / reviewCount).round() : null;
      final tagCounts =
          (data['reviewTagCounts'] as Map<String, dynamic>?) ?? const {};

      historySnapshots.add(
        ChatbotHistorySnapshot(
          taskTitle: (data['title'] as String?) ?? 'Görev',
          memberName: memberName,
          effortPoints: ((data['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5),
          completedAt: completedAt,
          rating: avgRating,
          tags: tagCounts.keys.map((e) => e.toString()).toList(),
          note: (data['note'] as String?) ?? '',
        ),
      );
    }

    final memberSnapshots = state.memberUids.map((uid) {
      final profile = state.memberProfiles[uid] ?? const <String, dynamic>{};
      final ratingTotal = (profile['ratingTotal'] as num?)?.toInt() ?? 0;
      final ratingCount = (profile['ratingCount'] as num?)?.toInt() ?? 0;
      final skills = ((profile['skills'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList();
      return ChatbotMemberSnapshot(
        name: state.memberNames[uid] ?? 'Üye',
        role: (profile['role'] as String?) ?? 'Üye',
        skills: skills,
        completedTasks: completedByUid[uid] ?? 0,
        totalEffort: state.completedEffortByUid[uid] ?? 0,
        performanceAverage: ratingCount > 0 ? ratingTotal / ratingCount : null,
        performanceRatingCount: ratingCount,
      );
    }).toList();

    final taskSnapshots = tasks.map((doc) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final turn = (data['turn'] as num?)?.toInt() ?? 0;
      final assigneeUid = state.memberUids.isEmpty
          ? ''
          : state.memberUids[turn % state.memberUids.length];
      return ChatbotTaskSnapshot(
        title: (data['title'] as String?) ?? 'Görev',
        currentAssignee: state.memberNames[assigneeUid] ?? 'Üye',
        effortPoints: ((data['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5),
        category: state.category.label,
      );
    }).toList();

    showAiChatbotSheet(
      context,
      contextData: ChatbotContextData(
        workspaceName: state.groupName,
        members: memberSnapshots,
        tasks: taskSnapshots,
        history: historySnapshots,
      ),
      geminiApiKey: GroupSyncService.geminiApiKey.value,
      onConfigureApiKey: _configureGeminiApiKey,
    );
  }

  Future<void> _configureGeminiApiKey() async {
    final ctrl = TextEditingController(
      text: GroupSyncService.geminiApiKey.value,
    );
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
                'Gemini 2.5 Flash ile yapay zeka memnuniyet analizi ve akıllı zorluk sınıflandırması için Google AI Studio anahtarını girebilirsin. Boş bırakırsan deterministik motor kullanılır.',
              ),
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'GEMINI_API_KEY',
                border: const OutlineInputBorder(),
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
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(ctx.tr('Kaydet')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || !mounted) return;
    await GroupSyncService.saveGeminiApiKey(updated);
    if (!mounted) return;
    setState(() {});
    _showMsg(
      updated.isEmpty
          ? context.tr(
              'Gemini API anahtarı temizlendi; deterministik motor aktif.',
            )
          : context.tr('Gemini AI anahtarı kaydedildi.'),
    );
  }

  String _timeLabel(Object? rawTimestamp) {
    if (rawTimestamp is! Timestamp) return context.tr('Az önce');
    final time = rawTimestamp.toDate();
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '${time.day.toString().padLeft(2, '0')}.${time.month.toString().padLeft(2, '0')}.${time.year} • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _service.watchGroup(widget.groupId),
      builder: (context, groupSnap) {
        if (groupSnap.hasError) {
          return Center(
            child: Text(context.tr('Grup yüklenemedi: ${groupSnap.error}')),
          );
        }
        if (!groupSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final groupDoc = groupSnap.data as DocumentSnapshot;
        final groupData = groupDoc.data() as Map<String, dynamic>?;
        if (groupData == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.tr('Bu grup artık mevcut değil.')),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: widget.onExitGroupMode,
                  child: Text(context.tr('Gruplara Dön')),
                ),
              ],
            ),
          );
        }

        return StreamBuilder(
          stream: _service.watchMembers(widget.groupId),
          builder: (context, memberSnap) {
            final memberDocs =
                (memberSnap.data as QuerySnapshot?)?.docs ??
                const <QueryDocumentSnapshot>[];
            return StreamBuilder(
              stream: _service.watchTasks(widget.groupId),
              builder: (context, taskSnap) {
                final tasks =
                    (taskSnap.data as QuerySnapshot?)?.docs ??
                    const <QueryDocumentSnapshot>[];
                return StreamBuilder(
                  stream: _service.watchHistory(widget.groupId),
                  builder: (context, historySnap) {
                    final history =
                        (historySnap.data as QuerySnapshot?)?.docs ??
                        const <QueryDocumentSnapshot>[];

                    final syncState = GroupSyncService.buildState(
                      groupData: groupData,
                      memberDocs: memberDocs,
                      historyDocs: history,
                    );
                    _latestSyncState = syncState;
                    _latestTasks = tasks;
                    _latestHistory = history;
                    _ensureMemberInitialized(syncState);

                    if (widget.searchQuery.trim().isNotEmpty) {
                      return _buildLiveSearchResults(syncState, tasks, history);
                    }

                    switch (widget.selectedTab) {
                      case 0:
                        return _buildTasksTab(syncState, tasks, history);
                      case 1:
                        return _buildHistoryTab(syncState, history);
                      case 2:
                        return _buildTeamTab(syncState, tasks, history);
                      case 3:
                      default:
                        return ValueListenableBuilder<String>(
                          valueListenable: GroupSyncService.geminiApiKey,
                          builder: (context, apiKey, _) {
                            return FairnessTab(
                              memberUids: syncState.memberUids,
                              memberNames: syncState.memberNames,
                              memberProfiles: syncState.memberProfiles,
                              historyDocs: history,
                              geminiApiKey: apiKey,
                              onConfigureApiKey: _configureGeminiApiKey,
                            );
                          },
                        );
                    }
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  String _memberCodeFor(GroupSyncState state, String uid) {
    final profile = state.memberProfiles[uid];
    final stored = (profile?['userCode'] as String?)?.trim() ?? '';
    if (stored.isNotEmpty) return stored;
    if (uid.startsWith('guest_')) return 'Misafir';
    return GroupService.generateUserCode(uid);
  }

  Widget _buildLiveSearchResults(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    List<QueryDocumentSnapshot> history,
  ) {
    final q = widget.searchQuery.trim().toLowerCase();
    final matchedTasks = tasks.where((doc) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final title = (data['title'] as String?)?.toLowerCase() ?? '';
      return title.contains(q);
    }).toList();

    final matchedMemberUids = state.memberUids.where((uid) {
      final name = (state.memberNames[uid] ?? uid).toLowerCase();
      final role = (state.memberProfiles[uid]?['role']?.toString() ?? '')
          .toLowerCase();
      final code = _memberCodeFor(state, uid).toLowerCase();
      return name.contains(q) || role.contains(q) || code.contains(q);
    }).toList();

    final matchedHistory = history.where((doc) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final title = (data['taskTitle'] as String?)?.toLowerCase() ?? '';
      final note = (data['note'] as String?)?.toLowerCase() ?? '';
      final uid = data['memberUid']?.toString() ?? '';
      final name = (state.memberNames[uid] ?? '').toLowerCase();
      return title.contains(q) || note.contains(q) || name.contains(q);
    }).toList();

    final total =
        matchedTasks.length + matchedMemberUids.length + matchedHistory.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
      children: [
        Text(
          context.tr('Arama Sonuçları ($total)'),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: AppColors.ink(context),
          ),
        ),
        const SizedBox(height: 8),
        if (total == 0)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr(
                  '"$q" ile eşleşen görev, üye, Kullanıcı ID veya geçmiş kaydı bulunamadı.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.inkSecondary(context)),
              ),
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
            for (final doc in matchedTasks) _buildTaskCard(state, doc),
            const SizedBox(height: 12),
          ],
          if (matchedMemberUids.isNotEmpty) ...[
            Text(
              context.tr('Üyeler (${matchedMemberUids.length})'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final uid in matchedMemberUids)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _openLiveMemberDetailSheet(
                    state: state,
                    memberUid: uid,
                    tasks: tasks,
                    history: history,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySurface(context),
                    child: Text(
                      (state.memberNames[uid] ?? '?')
                          .substring(0, 1)
                          .toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(
                    state.memberNames[uid] ?? uid,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    context.tr(
                      '${context.tr(state.memberProfiles[uid]?['role']?.toString() ?? 'Üye')} · ID: ${_memberCodeFor(state, uid)}',
                    ),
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
            for (final doc in matchedHistory) _buildHistoryCard(state, doc),
          ],
        ],
      ],
    );
  }

  Widget _buildTasksTab(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    List<QueryDocumentSnapshot> history,
  ) {
    final q = widget.searchQuery.trim().toLowerCase();
    final filteredTasks = tasks.where((doc) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final mode = (data['mode'] as String?) ?? 'turn';
      if (_taskFilter != 'all' && mode != _taskFilter) return false;
      if (q.isNotEmpty) {
        final title = (data['title'] as String?)?.toLowerCase() ?? '';
        if (!title.contains(q)) return false;
      }
      return true;
    }).toList();

    final mySpotlightTask = _findMySpotlightTask(state, tasks);
    final reminders = _buildReminders(state, tasks, history);
    final myName =
        state.memberNames[widget.user.uid] ??
        widget.user.displayName ??
        widget.user.email?.split('@').first ??
        'Üye';

    final sData =
        (mySpotlightTask?.data() as Map<String, dynamic>?) ?? const {};
    final sTitle = (sData['title'] as String?) ?? 'Tüm işler güncel!';
    final sEffort = ((sData['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5);
    final sMode = (sData['mode'] as String?) ?? 'turn';
    final sSlot = (sData['preferredSlot'] as String?) ?? 'Herhangi';

    final slides = <SuperAppPromoSlide>[
      SuperAppPromoSlide(
        badge:
            '${context.tr(state.category.label).toUpperCase()} · ${state.groupName.toUpperCase()}',
        title: context.tr(
          mySpotlightTask != null
              ? 'Sıradaki görevin:\n${context.tr(sTitle)}'
              : '${state.groupName} ekibinde\nsıra sende görev yok!',
        ),
        subtitle: mySpotlightTask != null
            ? context.tr(
                '${effortDifficultyLabel(sEffort)} ($sEffort efor) · Dokun ve tamamla',
              )
            : context.tr(
                '${state.memberUids.length} üye · ${history.length} tamamlanan görev',
              ),
        ctaLabel: context.tr(
          mySpotlightTask != null ? 'Tamamla ✓' : 'Görev Ekle',
        ),
        icon: state.category.icon,
        gradient: AppColors.magentaGradient,
        onTap: mySpotlightTask == null || _uploadingTask
            ? openAddTaskDialog
            : () => _completeTask(
                state: state,
                taskId: mySpotlightTask.id,
                title: sTitle,
                effort: sEffort,
                mode: sMode,
                preferredSlot: sSlot,
                assignedName: myName,
              ),
      ),
      SuperAppPromoSlide(
        badge: context.tr('ADALET & PERFORMANS'),
        title: context.tr(
          reminders.isNotEmpty
              ? '${reminders.length} bekleyen bildirim var'
              : 'Ekip yükü ve yıldız puanları canlı',
        ),
        subtitle: context.tr(
          reminders.isNotEmpty
              ? '24 saati aşan değerlendirmeleri ve aktif sıraları gör'
              : 'Gemini AI + 7 gün kanıt + KVKK koruması',
        ),
        ctaLabel: context.tr(
          reminders.isNotEmpty ? 'Hatırlatmalar →' : 'Adalet Panosu →',
        ),
        icon: reminders.isNotEmpty
            ? Icons.notifications_active_rounded
            : Icons.balance_rounded,
        gradient: AppColors.violetGradient,
        onTap: reminders.isNotEmpty
            ? () => _openRemindersSheet(state, reminders)
            : () => widget.onSwitchToTab?.call(3),
      ),
    ];

    final quickActions = <SuperAppQuickAction>[
      SuperAppQuickAction(
        label: 'Açık İşler',
        icon: Icons.pan_tool_alt_rounded,
        color: AppColors.magenta,
        onTap: () => setState(() {
          _taskFilter = _taskFilter == 'open' ? 'all' : 'open';
        }),
      ),
      SuperAppQuickAction(
        label: 'Hatırlatma',
        icon: Icons.notifications_active_rounded,
        color: const Color(0xFFEA580C),
        badgeCount: reminders.length,
        onTap: () => _openRemindersSheet(state, reminders),
      ),
      SuperAppQuickAction(
        label: 'Ayarlar',
        icon: Icons.tune_rounded,
        color: AppColors.cobalt,
        onTap: () => _openGroupSettings(state),
      ),
      SuperAppQuickAction(
        label: isDarkMode(context) ? 'Aydınlık' : 'Koyu Mod',
        icon: isDarkMode(context)
            ? Icons.light_mode_rounded
            : Icons.dark_mode_rounded,
        color: isDarkMode(context) ? AppColors.warning : AppColors.navy,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Hoş geldin, $myName!'),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink(context),
                        letterSpacing: -0.6,
                      ),
                    ),
                    Text(
                      context.tr(
                        '${state.groupName} · ${state.memberUids.length} üye',
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: AppColors.ink(context),
                ),
                tooltip: context.tr('Grup Seçenekleri'),
                onSelected: (value) {
                  if (value == 'settings') {
                    _openGroupSettings(state);
                  } else if (value == 'groups') {
                    widget.onSwitchToGroups();
                  } else if (value == 'demo') {
                    widget.onExitGroupMode();
                  } else if (value == 'leave') {
                    _leaveGroup(state.groupName);
                  }
                },
                itemBuilder: (menuContext) => [
                  PopupMenuItem(
                    value: 'settings',
                    child: Text(menuContext.tr('Grup / Proje Ayarları')),
                  ),
                  PopupMenuItem(
                    value: 'groups',
                    child: Text(menuContext.tr('Grup veya Proje Değiştir')),
                  ),
                  PopupMenuItem(
                    value: 'demo',
                    child: Text(menuContext.tr('Yerel demo moduna dön')),
                  ),
                  PopupMenuItem(
                    value: 'leave',
                    child: Text(menuContext.tr('Gruptan ayrıl')),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SuperAppPromoCarousel(slides: slides),
        const SizedBox(height: 18),
        SuperAppQuickGrid(
          title: context.tr('Hızlı Araçlar'),
          actions: quickActions,
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: WorkloadSummaryCard(
            memberNames: state.memberNames,
            tasks: tasks,
            history: history,
          ),
        ),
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
              if (_uploadingTask)
                Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 6),
                    Text(
                      context.tr('Kaydediliyor...'),
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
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
                label: Text(context.tr('Sıralı')),
                selected: _taskFilter == 'turn',
                onSelected: (_) => setState(() => _taskFilter = 'turn'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(context.tr('Açık (Seçilebilir)')),
                selected: _taskFilter == 'open',
                onSelected: (_) => setState(() => _taskFilter = 'open'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: filteredTasks.isEmpty
              ? Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.tr(
                        tasks.isEmpty
                            ? 'Bu grupta henüz görev yok. Alttaki + butonundan yeni görev ekleyebilirsin.'
                            : 'Seçili filtrede görev yok.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (final doc in filteredTasks) _buildTaskCard(state, doc),
                  ],
                ),
        ),
      ],
    );
  }

  QueryDocumentSnapshot? _findMySpotlightTask(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
  ) {
    for (final doc in tasks) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final mode = (data['mode'] as String?) ?? 'turn';
      if (mode == 'open') {
        if ((data['claimedByUid'] as String?) == widget.user.uid) return doc;
      } else {
        final turn = (data['turn'] as num?)?.toInt() ?? 0;
        final preferredSlot = (data['preferredSlot'] as String?) ?? 'Herhangi';
        final nextUid = pickNextMemberUid(
          memberUids: state.memberUids,
          turn: turn,
          completedEffortByUid: state.completedEffortByUid,
          availableUids: state.availableUidsFor(preferredSlot: preferredSlot),
        );
        if (nextUid == widget.user.uid) return doc;
      }
    }
    return null;
  }

  List<_WorkspaceReminder> _buildReminders(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    List<QueryDocumentSnapshot> history,
  ) {
    final reminders = <_WorkspaceReminder>[];
    final now = DateTime.now();

    for (final doc in tasks) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final title = (data['title'] as String?) ?? 'Görev';
      final mode = (data['mode'] as String?) ?? 'turn';
      final turn = (data['turn'] as num?)?.toInt() ?? 0;
      final preferredSlot = (data['preferredSlot'] as String?) ?? 'Herhangi';
      final claimedBy = (data['claimedByUid'] as String?) ?? '';

      if (mode == 'open' && claimedBy == widget.user.uid) {
        reminders.add(
          _WorkspaceReminder(
            icon: Icons.pan_tool_alt_rounded,
            title: 'Sahiplendiğin görev: $title',
            subtitle: 'Tamamlayınca fotoğraf/not ekleyerek kapatabilirsin.',
          ),
        );
      } else if (mode == 'turn') {
        final nextUid = pickNextMemberUid(
          memberUids: state.memberUids,
          turn: turn,
          completedEffortByUid: state.completedEffortByUid,
          availableUids: state.availableUidsFor(preferredSlot: preferredSlot),
        );
        if (nextUid == widget.user.uid) {
          reminders.add(
            _WorkspaceReminder(
              icon: Icons.assignment_turned_in_outlined,
              title: 'Sıra sende: $title',
              subtitle: preferredSlot == 'Herhangi'
                  ? 'Adil sıra hesaplamasına göre sıradaki üye sensin.'
                  : 'Tercih edilen zaman: $preferredSlot',
            ),
          );
        }
      }
    }

    for (final doc in history) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final title = (data['taskTitle'] as String?) ?? 'Görev';
      final uid = data['memberUid']?.toString() ?? '';
      final completedBy = data['completedBy']?.toString() ?? uid;
      if (uid == widget.user.uid || completedBy == widget.user.uid) continue;

      final reviewerRatings = data['reviewerRatings'];
      final alreadyReviewed =
          reviewerRatings is Map &&
          reviewerRatings.containsKey(widget.user.uid);
      if (alreadyReviewed) continue;

      final completedAt = data['completedAt'] is Timestamp
          ? (data['completedAt'] as Timestamp).toDate()
          : null;
      final past24h =
          completedAt != null &&
          now.difference(completedAt) >= const Duration(hours: 24);
      final performer = state.memberNames[uid] ?? 'Üye';

      reminders.add(
        _WorkspaceReminder(
          icon: past24h ? Icons.schedule_rounded : Icons.rate_review_outlined,
          title: '$title değerlendirme bekliyor',
          subtitle: past24h
              ? '$performer tamamladı · 24 saat geçti (varsayılan 4★ uygulandı), yine de oy verebilirsin.'
              : '$performer tamamladı · Akran değerlendirmesi bırak.',
          historyDoc: doc,
          performerName: performer,
        ),
      );
    }

    return reminders;
  }

  void _openRemindersSheet(
    GroupSyncState state,
    List<_WorkspaceReminder> reminders,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  ctx.tr('Hatırlatmalar (${reminders.length})'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (reminders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  ctx.tr('Bekleyen sıra veya değerlendirme hatırlatman yok.'),
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: reminders.length,
                  itemBuilder: (_, index) {
                    final item = reminders[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Icon(item.icon, color: AppColors.secondary),
                        title: Text(
                          ctx.tr(item.title),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          ctx.tr(item.subtitle),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        trailing: item.historyDoc != null
                            ? TextButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  final hData =
                                      (item.historyDoc!.data()
                                          as Map<String, dynamic>?) ??
                                      const {};
                                  _openPeerReviewDialog(
                                    historyId: item.historyDoc!.id,
                                    taskTitle:
                                        (hData['taskTitle'] as String?) ??
                                        'Görev',
                                    performerName: item.performerName ?? 'Üye',
                                  );
                                },
                                child: Text(context.tr('Puanla')),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskCard(GroupSyncState state, QueryDocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    final title = (data['title'] as String?) ?? context.tr('Görev');
    final effort = ((data['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5);
    final mode = (data['mode'] as String?) ?? 'turn';
    final preferredSlot = (data['preferredSlot'] as String?) ?? 'Herhangi';
    final recurrence = (data['recurrence'] as String?) ?? 'none';
    final turn = (data['turn'] as num?)?.toInt() ?? 0;
    final doneCount = (data['completedCount'] as num?)?.toInt() ?? 0;
    final claimedByUid = (data['claimedByUid'] as String?) ?? '';
    final lastByUid = data['lastCompletedByUid']?.toString() ?? '';
    final lastByName = state.memberNames[lastByUid] ?? lastByUid;
    final lastCompletedAt = data['lastCompletedAt'] is Timestamp
        ? (data['lastCompletedAt'] as Timestamp).toDate()
        : null;
    final needsRepeat =
        (recurrence == 'daily' &&
            (lastCompletedAt == null ||
                DateTime.now().difference(lastCompletedAt) >=
                    const Duration(hours: 24))) ||
        (recurrence == 'weekly' &&
            (lastCompletedAt == null ||
                DateTime.now().difference(lastCompletedAt) >=
                    const Duration(days: 7)));

    final availableUids = state.availableUidsFor(preferredSlot: preferredSlot);
    final nextUid = pickNextMemberUid(
      memberUids: state.memberUids,
      turn: turn,
      completedEffortByUid: state.completedEffortByUid,
      availableUids: availableUids,
    );
    final nextName = state.memberNames[nextUid] ?? nextUid;
    final isNextAvailable = availableUids.contains(nextUid);
    final claimerName = claimedByUid.isNotEmpty
        ? (state.memberNames[claimedByUid] ?? claimedByUid)
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(title),
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink(context),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.effortBg(effort),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr(
                      '${context.tr(effortDifficultyLabel(effort))} · $effort Efor',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.effortFg(effort),
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'skip') {
                      _skipTaskTurn(doc.id);
                    } else if (v == 'edit') {
                      _editTask(
                        doc.id,
                        title,
                        effort,
                        mode,
                        context.tr(preferredSlot),
                        recurrence,
                      );
                    } else if (v == 'delete') {
                      _deleteTask(doc.id);
                    }
                  },
                  itemBuilder: (menuContext) => [
                    if (mode == 'turn')
                      PopupMenuItem(
                        value: 'skip',
                        child: Text(menuContext.tr('Sırayı atla')),
                      ),
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(menuContext.tr('Düzenle')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(menuContext.tr('Sil')),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Chip(
                  avatar: Icon(
                    mode == 'open'
                        ? Icons.pan_tool_alt_outlined
                        : Icons.loop_rounded,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  label: Text(
                    context.tr(mode == 'open' ? 'Açık Görev' : 'Sıralı Görev'),
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                if (preferredSlot != 'Herhangi')
                  Chip(
                    avatar: const Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color: AppColors.textSecondary,
                    ),
                    label: Text(
                      preferredSlot,
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                if (recurrence != 'none')
                  Chip(
                    avatar: Icon(
                      Icons.repeat_rounded,
                      size: 15,
                      color: needsRepeat
                          ? const Color(0xFFD97706)
                          : AppColors.textSecondary,
                    ),
                    label: Text(
                      context.tr(
                        recurrence == 'daily'
                            ? (needsRepeat
                                  ? 'Günlük · Tekrar zamanı'
                                  : 'Günlük')
                            : (needsRepeat
                                  ? 'Haftalık · Tekrar zamanı'
                                  : 'Haftalık'),
                      ),
                      style: const TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                if (mode == 'turn' && isNextAvailable)
                  Chip(
                    avatar: Icon(
                      Icons.event_available_rounded,
                      size: 15,
                      color: AppColors.secondary,
                    ),
                    label: Text(
                      context.tr('Müsaitliğe uygun'),
                      style: TextStyle(fontSize: 11),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: mode == 'open' && claimedByUid.isEmpty
                    ? AppColors.warningSoft
                    : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: mode == 'open' && claimedByUid.isEmpty
                        ? AppColors.warning
                        : AppColors.primary,
                    child: Text(
                      (mode == 'open'
                              ? (claimerName.isNotEmpty ? claimerName : '?')
                              : nextName)
                          .substring(0, 1)
                          .toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(
                            mode == 'open'
                                ? (claimedByUid.isEmpty
                                      ? 'SAHİPLENİLEBİLİR'
                                      : 'SAHİPLENEN')
                                : 'ŞİMDİKİ SIRA',
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          mode == 'open'
                              ? (claimedByUid.isEmpty
                                    ? context.tr('Boşta — isteyen alabilir')
                                    : claimerName)
                              : nextName,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    context.tr('$doneCount kez'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (lastByUid.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                context.tr('Son tamamlayan: $lastByName'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (mode == 'open' && claimedByUid.isEmpty) ...[
                  OutlinedButton.icon(
                    onPressed: () => _claimTask(doc.id),
                    icon: const Icon(Icons.front_hand_outlined, size: 17),
                    label: Text(context.tr('Sahiplen')),
                  ),
                  const SizedBox(width: 8),
                ] else if (mode == 'open' &&
                    claimedByUid == widget.user.uid) ...[
                  TextButton(
                    onPressed: () => _unclaimTask(doc.id),
                    child: Text(context.tr('Bırak')),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: _uploadingTask
                      ? null
                      : () => _completeTask(
                          state: state,
                          taskId: doc.id,
                          title: title,
                          effort: effort,
                          mode: mode,
                          preferredSlot: preferredSlot,
                          assignedName: mode == 'open'
                              ? (claimerName.isNotEmpty
                                    ? claimerName
                                    : (state.memberNames[widget.user.uid] ??
                                          'Sen'))
                              : nextName,
                        ),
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

  Widget _buildHistoryTab(
    GroupSyncState state,
    List<QueryDocumentSnapshot> history,
  ) {
    final filtered = _historyMemberFilter == null
        ? history
        : history.where((doc) {
            final data = (doc.data() as Map<String, dynamic>?) ?? const {};
            return data['memberUid']?.toString() == _historyMemberFilter;
          }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr('Görev Geçmişi & Akran Yorumları'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (history.isNotEmpty)
              TextButton.icon(
                onPressed: _clearHistory,
                icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                label: Text(context.tr('Temizle')),
              ),
          ],
        ),
        if (state.memberUids.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(context.tr('Tümü')),
                selected: _historyMemberFilter == null,
                onSelected: (_) => setState(() => _historyMemberFilter = null),
              ),
              for (final uid in state.memberUids)
                ChoiceChip(
                  label: Text(state.memberNames[uid] ?? uid),
                  selected: _historyMemberFilter == uid,
                  onSelected: (_) => setState(
                    () => _historyMemberFilter = _historyMemberFilter == uid
                        ? null
                        : uid,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr('Henüz geçmiş yok.'),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final doc in filtered) _buildHistoryCard(state, doc),
      ],
    );
  }

  Widget _buildHistoryCard(GroupSyncState state, QueryDocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    final title = (data['taskTitle'] as String?) ?? context.tr('Görev');
    final uid = data['memberUid']?.toString() ?? '';
    final completedBy = data['completedBy']?.toString() ?? uid;
    final name = state.memberNames[uid] ?? uid;
    final note = (data['note'] as String?)?.trim() ?? '';
    final effort = (data['effortPoints'] as num?)?.toInt() ?? 1;
    final proofUrl = (data['proofImageUrl'] as String?)?.trim() ?? '';
    final reviewTotal = (data['reviewTotal'] as num?)?.toInt() ?? 0;
    final reviewCount = (data['reviewCount'] as num?)?.toInt() ?? 0;
    final rawTags = data['reviewTagCounts'];
    final tagEntries = <MapEntry<String, int>>[];
    if (rawTags is Map) {
      for (final entry in rawTags.entries) {
        final count = (entry.value as num?)?.toInt() ?? 0;
        if (count > 0) {
          tagEntries.add(MapEntry(entry.key.toString(), count));
        }
      }
      tagEntries.sort((a, b) => b.value.compareTo(a.value));
    }

    final isSelf = uid == widget.user.uid || completedBy == widget.user.uid;
    final reviewLabel = reviewCount > 0
        ? '${(reviewTotal / reviewCount).toStringAsFixed(1)} ★ ($reviewCount)'
        : 'Henüz yorum yok';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primarySoft,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: AppColors.primary,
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
                        context.tr(
                          '$title · ${context.tr(effortDifficultyLabel(effort))} ($effort efor)',
                        ),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$name · ${_timeLabel(data['completedAt'])}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr(reviewLabel),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.muted(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  note,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.ink(context),
                  ),
                ),
              ),
            ],
            if (proofUrl.isNotEmpty) ...[
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => _openPhotoDialog(proofUrl, title),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      _buildProofImage(proofUrl, height: 140),
                      Container(
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .65),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.zoom_in_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              context.tr('Kanıt'),
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (tagEntries.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in tagEntries)
                    Chip(
                      label: Text(
                        '${context.tr(entry.key)} (${entry.value})',
                        style: const TextStyle(fontSize: 11),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _openReviewsSheet(
                    historyId: doc.id,
                    taskTitle: title,
                    memberNames: state.memberNames,
                  ),
                  icon: const Icon(Icons.comment_outlined, size: 17),
                  label: Text(context.tr('Yorumlar ($reviewCount)')),
                ),
                if (!isSelf) ...[
                  const SizedBox(width: 6),
                  FilledButton.tonalIcon(
                    onPressed: () => _openPeerReviewDialog(
                      historyId: doc.id,
                      taskTitle: title,
                      performerName: name,
                    ),
                    icon: const Icon(Icons.rate_review_outlined, size: 17),
                    label: Text(context.tr('Değerlendir')),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddOrInviteMemberSheet(GroupSyncState state) async {
    final myCode = _memberCodeFor(state, widget.user.uid);
    await showModalBottomSheet<void>(
      context: context,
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
                    color: AppColors.stroke(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                ctx.tr('Ekibe Kişi Ekle'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ctx.tr('Senin Kullanıcı ID\'n: $myCode'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 14),
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySurface(context),
                    child: const Icon(
                      Icons.badge_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  title: Text(
                    ctx.tr('Kullanıcı ID veya E-posta ile Ekle'),
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    ctx.tr(
                      'Arkadaşının WT-... ID\'sini veya e-postasını girip doğrudan ekle',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAddByUserIdDialog(state);
                  },
                ),
              ),
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.secondarySurface(context),
                    child: const Icon(
                      Icons.qr_code_2_rounded,
                      color: AppColors.secondary,
                    ),
                  ),
                  title: Text(
                    ctx.tr('Grup Davet Koduyla Çağır'),
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    ctx.tr('6 haneli grup davet kodunu kopyala veya paylaş'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openInviteDialog(state);
                  },
                ),
              ),
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.warningSurface(context),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: AppColors.warning,
                    ),
                  ),
                  title: Text(
                    ctx.tr('Hesapsız (İsimle) Ekle'),
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    ctx.tr(
                      'Henüz uygulaması olmayan arkadaşını misafir olarak sıraya kat',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openAddGuestMemberDialog(state);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddByUserIdDialog(GroupSyncState state) async {
    final idCtrl = TextEditingController();
    final roleOptions = state.category.rolePresets;
    var selectedRole = roleOptions.isNotEmpty ? roleOptions.last : 'Üye';
    UserDirectoryEntry? foundUser;
    String? errorText;
    var searching = false;

    final confirmed = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> lookup() async {
            final clean = idCtrl.text.trim();
            if (clean.isEmpty) {
              setLocal(() {
                foundUser = null;
                errorText = 'Lütfen arkadaşının WT-... ID\'sini yaz.';
              });
              return;
            }
            setLocal(() {
              searching = true;
              errorText = null;
              foundUser = null;
            });
            try {
              final entry = await _service.findUserByIdOrEmail(clean);
              if (!ctx.mounted) return;
              if (entry == null) {
                setLocal(() {
                  searching = false;
                  errorText = 'Bu ID\'ye ait kullanıcı bulunamadı. Arkadaşının uygulamaya giriş yapmış olması gerekir.';
                });
                return;
              }
              if (state.memberUids.contains(entry.uid)) {
                setLocal(() {
                  searching = false;
                  errorText =
                      '${entry.displayName} (${entry.userCode}) zaten bu grupta.';
                });
                return;
              }
              setLocal(() {
                searching = false;
                foundUser = entry;
              });
            } catch (e) {
              if (!ctx.mounted) return;
              setLocal(() {
                searching = false;
                errorText = 'Arama sırasında hata oluştu: $e';
              });
            }
          }

          return AlertDialog(
            title: Text(ctx.tr('Kullanıcı ID ile Bul ve Ekle')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ctx.tr(
                      'Arkadaşının Profil ekranındaki WT-... ID\'sini yazıp Bul\'a dokun:',
                    ),
                    style: TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: idCtrl,
                          autofocus: true,
                          textCapitalization: TextCapitalization.characters,
                          onSubmitted: (_) => lookup(),
                          onChanged: (_) {
                            if (foundUser != null || errorText != null) {
                              setLocal(() {
                                foundUser = null;
                                errorText = null;
                              });
                            }
                          },
                          decoration: InputDecoration(
                            labelText: ctx.tr('Kullanıcı ID veya E-posta'),
                            hintText: ctx.tr('Örn. WT-7K9P2M'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: FilledButton.tonal(
                          onPressed: searching ? null : lookup,
                          child: searching
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(ctx.tr('Bul')),
                        ),
                      ),
                    ],
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      ctx.tr(errorText!),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (foundUser != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.secondarySurface(ctx),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: AppColors.primary,
                            child: Text(
                              foundUser!.displayName.isNotEmpty
                                  ? foundUser!.displayName[0].toUpperCase()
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
                                  foundUser!.displayName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  foundUser!.email.isNotEmpty
                                      ? '${foundUser!.userCode} · ${foundUser!.email}'
                                      : foundUser!.userCode,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.verified_rounded,
                            color: AppColors.secondary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRole,
                      decoration: InputDecoration(
                        labelText: ctx.tr('Ekip Rolü'),
                      ),
                      items: roleOptions
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(ctx.tr(r)),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setLocal(() => selectedRole = val);
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr('Vazgeç')),
              ),
              FilledButton(
                onPressed: foundUser == null
                    ? null
                    : () => Navigator.pop(ctx, {
                        'query': foundUser!.uid,
                        'role': selectedRole,
                      }),
                child: Text(ctx.tr('Ekibe Ekle')),
              ),
            ],
          );
        },
      ),
    );
    idCtrl.dispose();
    if (confirmed == null || !mounted) return;
    try {
      final entry = await _service.addMemberByUserId(
        groupId: widget.groupId,
        idOrEmail: confirmed['query']!,
        role: confirmed['role']!,
      );
      _showMsg('${entry.displayName} (${entry.userCode}) ekibe eklendi!');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  Future<void> _openAddGuestMemberDialog(GroupSyncState state) async {
    final nameCtrl = TextEditingController();
    final roleOptions = state.category.rolePresets;
    var selectedRole = roleOptions.isNotEmpty ? roleOptions.last : 'Üye';
    final confirmed = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(ctx.tr('Ekibe Kişi Ekle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: ctx.tr('Ad Soyad'),
                  hintText: ctx.tr('Örn. Sinan, Zeynep'),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                decoration: InputDecoration(labelText: ctx.tr('Rol / Görev')),
                items: roleOptions
                    .map(
                      (r) => DropdownMenuItem(value: r, child: Text(ctx.tr(r))),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setLocal(() => selectedRole = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('Vazgeç')),
            ),
            FilledButton(
              onPressed: () {
                final clean = nameCtrl.text.trim();
                if (clean.isEmpty) return;
                Navigator.pop(ctx, {'name': clean, 'role': selectedRole});
              },
              child: Text(ctx.tr('Ekle')),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    if (confirmed == null || !mounted) return;
    try {
      await _service.addManagedMember(
        groupId: widget.groupId,
        displayName: confirmed['name']!,
        role: confirmed['role']!,
      );
      _showMsg('${confirmed['name']} ekibe eklendi.');
    } catch (e) {
      _showMsg(e.toString());
    }
  }

  List<QueryDocumentSnapshot> _assignedTasksForMember(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    String memberUid,
  ) {
    return tasks.where((doc) {
      final data = (doc.data() as Map<String, dynamic>?) ?? const {};
      final mode = (data['mode'] as String?) ?? 'turn';
      final claimedByUid = data['claimedByUid']?.toString() ?? '';
      if (mode == 'open') {
        return claimedByUid == memberUid;
      }
      final preferredSlot = (data['preferredSlot'] as String?) ?? 'Herhangi';
      final turn = (data['turn'] as num?)?.toInt() ?? 0;
      final availableUids = state.availableUidsFor(
        preferredSlot: preferredSlot,
      );
      final nextUid = pickNextMemberUid(
        memberUids: state.memberUids,
        turn: turn,
        completedEffortByUid: state.completedEffortByUid,
        availableUids: availableUids,
      );
      return nextUid == memberUid;
    }).toList();
  }

  void _openLiveTaskBucketSheet({
    required String title,
    required List<QueryDocumentSnapshot> docs,
    required GroupSyncState state,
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
                    color: AppColors.stroke(context),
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
              if (docs.isEmpty)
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
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: docs.length,
                    itemBuilder: (_, index) {
                      final doc = docs[index];
                      final data =
                          (doc.data() as Map<String, dynamic>?) ?? const {};
                      final taskTitle = (data['title'] as String?) ?? 'Görev';
                      final effort =
                          (data['effortPoints'] as num?)?.toInt() ?? 1;
                      final mode = (data['mode'] as String?) ?? 'turn';
                      final preferredSlot =
                          (data['preferredSlot'] as String?) ?? 'Herhangi';
                      final turn = (data['turn'] as num?)?.toInt() ?? 0;
                      final claimedByUid =
                          data['claimedByUid']?.toString() ?? '';
                      final availableUids = state.availableUidsFor(
                        preferredSlot: preferredSlot,
                      );
                      final nextUid = pickNextMemberUid(
                        memberUids: state.memberUids,
                        turn: turn,
                        completedEffortByUid: state.completedEffortByUid,
                        availableUids: availableUids,
                      );
                      final assignee = mode == 'open'
                          ? (claimedByUid.isNotEmpty
                                ? (state.memberNames[claimedByUid] ??
                                      claimedByUid)
                                : context.tr('Boşta (Sahiplenilebilir)'))
                          : (state.memberNames[nextUid] ?? nextUid);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.effortBg(effort),
                            child: Text(
                              '$effort',
                              style: TextStyle(
                                color: AppColors.effortFg(effort),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            ctx.tr(taskTitle),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            ctx.tr(
                              '$assignee · ${context.tr(effortDifficultyLabel(effort))} ($effort efor)',
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _completeTask(
                                state: state,
                                taskId: doc.id,
                                title: taskTitle,
                                effort: effort,
                                mode: mode,
                                preferredSlot: preferredSlot,
                                assignedName: assignee,
                              );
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

  void _openLiveHistoryBucketSheet({
    required String title,
    required List<QueryDocumentSnapshot> docs,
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
                    color: AppColors.stroke(context),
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
              if (docs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      ctx.tr('Henüz tamamlanan görev yok.'),
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: docs.length,
                    itemBuilder: (_, index) {
                      final data =
                          (docs[index].data() as Map<String, dynamic>?) ??
                          const {};
                      final taskTitle =
                          (data['taskTitle'] as String?) ?? 'Görev';
                      final effort =
                          (data['effortPoints'] as num?)?.toInt() ?? 1;
                      final note = (data['note'] as String?)?.trim() ?? '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.secondary,
                          ),
                          title: Text(
                            ctx.tr(taskTitle),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            note.isNotEmpty
                                ? ctx.tr(
                                    '${ctx.tr(effortDifficultyLabel(effort))} ($effort efor) · $note',
                                  )
                                : ctx.tr(
                                    '${ctx.tr(effortDifficultyLabel(effort))} ($effort efor)',
                                  ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Text(
                            _timeLabel(data['completedAt']),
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

  void _openLiveMemberDetailSheet({
    required GroupSyncState state,
    required String memberUid,
    required List<QueryDocumentSnapshot> tasks,
    required List<QueryDocumentSnapshot> history,
  }) {
    final name = state.memberNames[memberUid] ?? memberUid;
    final profile = state.memberProfiles[memberUid];
    final role = context.tr(profile?['role']?.toString() ?? 'Üye');
    final bio = profile?['bio']?.toString().trim() ?? '';
    final isGuest =
        profile?['isGuest'] == true || memberUid.startsWith('guest_');
    final skills = ((profile?['skills'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final summary = MemberRatingSummary.fromProfileData(profile);
    final completedDocs = history
        .where(
          (d) => (d.data() as Map<String, dynamic>?)?['memberUid'] == memberUid,
        )
        .toList();
    final assignedDocs = _assignedTasksForMember(state, tasks, memberUid);

    final memberCode = _memberCodeFor(state, memberUid);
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
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.stroke(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.primarySurface(context),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                summary.count > 0
                    ? ctx.tr(
                        '$role · ID: $memberCode · ${summary.average.toStringAsFixed(1)} ★ (${summary.count})',
                      )
                    : ctx.tr('$role · ID: $memberCode · Henüz puan yok'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.inkSecondary(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  bio,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: AppColors.inkSecondary(context),
                  ),
                ),
              ],
              if (skills.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final skill in skills)
                      Chip(
                        label: Text(
                          skill,
                          style: const TextStyle(fontSize: 11),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _liveMemberStatBox(
                      value: '${completedDocs.length}',
                      label: 'Tamamlanan',
                      icon: Icons.emoji_events_rounded,
                      color: AppColors.warning,
                      onTap: () {
                        Navigator.pop(ctx);
                        _openLiveHistoryBucketSheet(
                          title: ctx.tr('$name · Tamamlanan Görevler'),
                          docs: completedDocs,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _liveMemberStatBox(
                      value: '${assignedDocs.length}',
                      label: 'Sıradaki Görev',
                      icon: Icons.access_time_filled_rounded,
                      color: AppColors.primary,
                      onTap: () {
                        Navigator.pop(ctx);
                        _openLiveTaskBucketSheet(
                          title: ctx.tr(
                            '$name · Sıradaki / Sahiplenilen Görevler',
                          ),
                          docs: assignedDocs,
                          state: state,
                          emptyText: ctx.tr(
                            '$name için bekleyen sıradaki görev yok.',
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _liveMemberStatBox(
                      value: '${tasks.length}',
                      label: 'Tüm Görevler',
                      icon: Icons.task_alt_rounded,
                      color: AppColors.secondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        _openLiveTaskBucketSheet(
                          title: ctx.tr('Tüm Grup Görevleri (${tasks.length})'),
                          docs: tasks,
                          state: state,
                          emptyText: ctx.tr('Grupta aktif görev yok.'),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (memberUid == widget.user.uid)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _editMyProfile(state);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: Text(ctx.tr('Profilimi Düzenle')),
                      ),
                    )
                  else ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _rateMember(memberUid, name);
                        },
                        icon: const Icon(
                          Icons.star_outline_rounded,
                          size: 18,
                          color: AppColors.warning,
                        ),
                        label: Text(ctx.tr('Üyeyi Puanla')),
                      ),
                    ),
                    if (isGuest) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: ctx.tr('Misafir üyeyi çıkar'),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await _service.removeManagedMember(
                              groupId: widget.groupId,
                              memberUid: memberUid,
                            );
                            _showMsg('$name ekipten çıkarıldı.');
                          } catch (e) {
                            _showMsg(e.toString());
                          }
                        },
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _liveMemberStatBox({
    required String value,
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.muted(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 5),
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
                context.tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  color: AppColors.inkSecondary(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTeamTab(
    GroupSyncState state,
    List<QueryDocumentSnapshot> tasks,
    List<QueryDocumentSnapshot> history,
  ) {
    final sorted = [...state.memberUids]
      ..sort(
        (a, b) => compareMemberRecommendations(
          leftName: state.memberNames[a] ?? a,
          leftRating: MemberRatingSummary.fromProfileData(
            state.memberProfiles[a],
          ),
          rightName: state.memberNames[b] ?? b,
          rightRating: MemberRatingSummary.fromProfileData(
            state.memberProfiles[b],
          ),
        ),
      );

    final myAvailability = state.availabilityFor(widget.user.uid);
    final todayKey = WeeklyAvailability.dayKeyForDateTime(DateTime.now());
    final myCode = _memberCodeFor(state, widget.user.uid);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.primarySurface(context),
                  child: const Icon(
                    Icons.badge_outlined,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Senin Kullanıcı ID\'n'),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkSecondary(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        myCode,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1,
                          color: AppColors.ink(context),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: myCode));
                    _showMsg('Kullanıcı ID kopyalandı: $myCode');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(context.tr('Kopyala')),
                ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                context.tr('Üyeler & Puanlar'),
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _openAddOrInviteMemberSheet(state),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: Text(context.tr('Kişi Ekle')),
            ),
            const SizedBox(width: 6),
            TextButton.icon(
              onPressed: () => _editMyProfile(state),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(context.tr('Bilgilerim')),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.tr(
            'Üyenin üzerine dokunarak tamamladığı ve sıradaki görevlerini görebilirsin.',
          ),
          style: TextStyle(
            fontSize: 12,
            color: AppColors.inkSecondary(context),
          ),
        ),
        const SizedBox(height: 10),
        for (final uid in sorted)
          Builder(
            builder: (context) {
              final name = state.memberNames[uid] ?? uid;
              final profile = state.memberProfiles[uid];
              final role = context.tr(profile?['role']?.toString() ?? 'Üye');
              final memberCode = _memberCodeFor(state, uid);
              final bio = profile?['bio']?.toString().trim() ?? '';
              final skills = ((profile?['skills'] as List?) ?? const [])
                  .map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toList();
              final summary = MemberRatingSummary.fromProfileData(profile);
              final ratingLabel = summary.count > 0
                  ? '${summary.average.toStringAsFixed(1)} ★ (${summary.count})'
                  : 'Puan yok';
              final avail = state.availabilityFor(uid);
              final todaySlots =
                  (avail.slotsByDay[todayKey] ?? const <String>{})
                      .map(context.tr)
                      .toList();
              final todayLabel = todaySlots.isEmpty
                  ? context.tr('Bugün müsaitlik girilmedi')
                  : context.tr(
                      'Bugün (${context.tr(todayKey)}): ${todaySlots.join(', ')}',
                    );
              final memberCompletedCount = history
                  .where(
                    (d) =>
                        (d.data() as Map<String, dynamic>?)?['memberUid'] ==
                        uid,
                  )
                  .length;
              final memberAssignedCount = _assignedTasksForMember(
                state,
                tasks,
                uid,
              ).length;

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openLiveMemberDetailSheet(
                    state: state,
                    memberUid: uid,
                    tasks: tasks,
                    history: history,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: AppColors.primarySurface(
                                context,
                              ),
                              child: Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: const TextStyle(
                                  color: AppColors.primary,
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
                                    name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink(context),
                                    ),
                                  ),
                                  Text(
                                    context.tr(
                                      '$role · ID: $memberCode · $ratingLabel',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.inkSecondary(context),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    context.tr(
                                      '$todayLabel · $memberCompletedCount bitti · $memberAssignedCount sırada',
                                    ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.inkMuted(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (uid == widget.user.uid)
                              Chip(label: Text(context.tr('Sen')))
                            else
                              OutlinedButton.icon(
                                onPressed: () => _rateMember(uid, name),
                                icon: const Icon(
                                  Icons.star_outline_rounded,
                                  size: 17,
                                  color: AppColors.warning,
                                ),
                                label: Text(context.tr('Puanla')),
                              ),
                          ],
                        ),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            bio,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        if (skills.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final skill in skills)
                                Chip(
                                  label: Text(
                                    context.tr(skill),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 14),
        AvailabilityCard(
          availability: myAvailability,
          isSaving: _savingAvailability,
          onChanged: (updated) async {
            setState(() => _savingAvailability = true);
            try {
              await _service.updateMemberAvailability(
                groupId: widget.groupId,
                uid: widget.user.uid,
                availability: updated,
              );
              _showMsg('Haftalık müsaitliğin kaydedildi.');
            } catch (e) {
              _showMsg('Müsaitlik kaydedilemedi: $e');
            } finally {
              if (mounted) setState(() => _savingAvailability = false);
            }
          },
        ),
      ],
    );
  }
}

class _WorkspaceReminder {
  const _WorkspaceReminder({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.historyDoc,
    this.performerName,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final QueryDocumentSnapshot? historyDoc;
  final String? performerName;
}

class _GroupTaskDialog extends StatefulWidget {
  const _GroupTaskDialog({
    required this.fairnessService,
    required this.geminiApiKey,
    this.initialTitle = '',
    this.initialEffort = 3,
    this.initialMode = 'turn',
    this.initialPreferredSlot = 'Herhangi',
    this.initialRecurrence = 'none',
  });

  final FairnessService fairnessService;
  final String geminiApiKey;
  final String initialTitle;
  final int initialEffort;
  final String initialMode;
  final String initialPreferredSlot;
  final String initialRecurrence;

  @override
  State<_GroupTaskDialog> createState() => _GroupTaskDialogState();
}

class _GroupTaskDialogState extends State<_GroupTaskDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialTitle,
  );
  late int _effort = widget.initialEffort.clamp(1, 5);
  late String _mode = widget.initialMode == 'open' ? 'open' : 'turn';
  late String _preferredSlot = widget.initialPreferredSlot;
  late String _recurrence = widget.initialRecurrence;
  bool _manualEffort = false;
  bool _loadingAi = false;

  static const List<String> _slots = ['Herhangi', 'Sabah', 'Öğle', 'Akşam'];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _estimateWithGemini() async {
    final title = _ctrl.text.trim();
    if (title.isEmpty || _loadingAi) return;
    setState(() => _loadingAi = true);
    try {
      final score = await widget.fairnessService
          .suggestTaskDifficultyWithGemini(
            title: title,
            apiKey: widget.geminiApiKey,
          );
      if (!mounted) return;
      setState(() {
        _effort = score;
        _manualEffort = true;
      });
    } finally {
      if (mounted) setState(() => _loadingAi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialTitle.isNotEmpty;
    final hasGemini = widget.geminiApiKey.trim().isNotEmpty;

    return AlertDialog(
      title: Text(context.tr(isEdit ? 'Görevi Düzenle' : 'Yeni Grup Görevi')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: (val) {
                if (!_manualEffort) {
                  setState(() => _effort = suggestTaskEffort(val));
                }
              },
              decoration: InputDecoration(
                labelText: context.tr('Görev adı'),
                hintText: context.tr('Örn. Fırın ve buzdolabı temizliği'),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _mode,
              decoration: InputDecoration(labelText: context.tr('Atama türü')),
              items: [
                DropdownMenuItem(
                  value: 'turn',
                  child: Text(context.tr('Sıralı (Adil Rotasyon)')),
                ),
                DropdownMenuItem(
                  value: 'open',
                  child: Text(context.tr('Açık Görev (Üyeler Sahiplenir)')),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _mode = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _slots.contains(_preferredSlot)
                  ? _preferredSlot
                  : 'Herhangi',
              decoration: InputDecoration(
                labelText: context.tr('Tercih edilen zaman'),
              ),
              items: _slots
                  .map(
                    (s) =>
                        DropdownMenuItem(value: s, child: Text(context.tr(s))),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _preferredSlot = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: (_recurrence == 'daily' || _recurrence == 'weekly')
                  ? _recurrence
                  : 'none',
              decoration: InputDecoration(labelText: context.tr('Tekrarlama')),
              items: [
                DropdownMenuItem(
                  value: 'none',
                  child: Text(context.tr('Sürekli / Tek Sefer')),
                ),
                DropdownMenuItem(
                  value: 'daily',
                  child: Text(context.tr('Günlük')),
                ),
                DropdownMenuItem(
                  value: 'weekly',
                  child: Text(context.tr('Haftalık')),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _recurrence = v);
              },
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.tr(
                    'Zorluk: ${effortDifficultyLabel(_effort)} ($_effort / 5)',
                  ),
                ),
                if (hasGemini)
                  TextButton.icon(
                    onPressed: _loadingAi ? null : _estimateWithGemini,
                    icon: _loadingAi
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome, size: 16),
                    label: Text(context.tr('AI Tahmin')),
                  ),
              ],
            ),
            Slider(
              value: _effort.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              label: '$_effort',
              onChanged: (v) => setState(() {
                _effort = v.round();
                _manualEffort = true;
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('İptal')),
        ),
        FilledButton(
          onPressed: () {
            final t = _ctrl.text.trim();
            if (t.isEmpty) return;
            Navigator.pop(context, <String, dynamic>{
              'title': t,
              'effortPoints': _effort,
              'mode': _mode,
              'preferredSlot': _preferredSlot,
              'recurrence': _recurrence,
            });
          },
          child: Text(context.tr(isEdit ? 'Kaydet' : 'Ekle')),
        ),
      ],
    );
  }
}

class _PeerReviewResult {
  const _PeerReviewResult({
    required this.rating,
    required this.tags,
    required this.comment,
  });

  final int rating;
  final List<String> tags;
  final String comment;
}

class _PeerReviewDialog extends StatefulWidget {
  const _PeerReviewDialog({
    required this.taskTitle,
    required this.performerName,
  });

  final String taskTitle;
  final String performerName;

  @override
  State<_PeerReviewDialog> createState() => _PeerReviewDialogState();
}

class _PeerReviewDialogState extends State<_PeerReviewDialog> {
  final TextEditingController _commentCtrl = TextEditingController();
  final Set<String> _selectedTags = <String>{};
  int _rating = 5;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('${widget.taskTitle} Değerlendir')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('Yapan: ${widget.performerName}')),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 1; i <= 5; i++)
                  IconButton(
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(
                      i <= _rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: Colors.amber,
                      size: 30,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('Hızlı Etiketler'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in peerReviewTags)
                  FilterChip(
                    label: Text(context.tr(tag)),
                    selected: _selectedTags.contains(tag),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedTags.add(tag);
                        } else {
                          _selectedTags.remove(tag);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('Geri bildirim (isteğe bağlı)'),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('İptal')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _PeerReviewResult(
              rating: _rating,
              tags: _selectedTags.toList(),
              comment: _commentCtrl.text.trim(),
            ),
          ),
          child: Text(context.tr('Gönder')),
        ),
      ],
    );
  }
}

class _RateMemberDialog extends StatefulWidget {
  const _RateMemberDialog({required this.memberName});

  final String memberName;

  @override
  State<_RateMemberDialog> createState() => _RateMemberDialogState();
}

class _RateMemberDialogState extends State<_RateMemberDialog> {
  int _rating = 5;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('${widget.memberName} Puanla')),
      content: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 1; i <= 5; i++)
            IconButton(
              onPressed: () => setState(() => _rating = i),
              icon: Icon(
                i <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                color: Colors.amber,
                size: 30,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('İptal')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _rating),
          child: Text(context.tr('Gönder')),
        ),
      ],
    );
  }
}

class _EditGroupProfileDialog extends StatefulWidget {
  const _EditGroupProfileDialog({
    required this.initialName,
    required this.initialRole,
    required this.initialBio,
    required this.initialSkills,
    required this.roleOptions,
  });

  final String initialName;
  final String initialRole;
  final String initialBio;
  final List<String> initialSkills;
  final List<String> roleOptions;

  @override
  State<_EditGroupProfileDialog> createState() =>
      _EditGroupProfileDialogState();
}

class _EditGroupProfileDialogState extends State<_EditGroupProfileDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.initialName,
  );
  late final TextEditingController _bioCtrl = TextEditingController(
    text: widget.initialBio,
  );
  late final TextEditingController _skillsCtrl = TextEditingController(
    text: widget.initialSkills.join(', '),
  );
  late String _role = widget.initialRole;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _skillsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = {
      ...widget.roleOptions,
      if (_role.isNotEmpty) _role,
    }.toList();
    final safeRole = options.contains(_role) ? _role : options.first;

    return AlertDialog(
      title: Text(context.tr('Ekip Profilini Düzenle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(labelText: context.tr('Görünen Ad')),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: safeRole,
              decoration: InputDecoration(labelText: context.tr('Rol')),
              items: options
                  .map(
                    (r) =>
                        DropdownMenuItem(value: r, child: Text(context.tr(r))),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _role = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _skillsCtrl,
              decoration: InputDecoration(
                labelText: context.tr('Beceriler / Alanlar (virgülle)'),
                hintText: context.tr('Örn. Flutter, Sunum, Araştırma'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bioCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('Kısa Biyografi'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('İptal')),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            final skills = _skillsCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            Navigator.pop(context, <String, dynamic>{
              'displayName': name,
              'role': safeRole,
              'bio': _bioCtrl.text.trim(),
              'skills': skills,
            });
          },
          child: Text(context.tr('Kaydet')),
        ),
      ],
    );
  }
}

class _GroupSettingsDialog extends StatefulWidget {
  const _GroupSettingsDialog({required this.state});

  final GroupSyncState state;

  @override
  State<_GroupSettingsDialog> createState() => _GroupSettingsDialogState();
}

class _GroupSettingsDialogState extends State<_GroupSettingsDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.state.groupName,
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.state.description,
  );
  late final TextEditingController _lookingCtrl = TextEditingController(
    text: widget.state.lookingFor.join(', '),
  );
  late GroupCategory _category = widget.state.category;
  late bool _isPublic = widget.state.isPublic;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _lookingCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Grup / Proje Ayarları')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: context.tr('Grup / Proje Adı'),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<GroupCategory>(
              initialValue: _category,
              decoration: InputDecoration(labelText: context.tr('Kategori')),
              items: GroupCategory.values
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(context.tr(c.label)),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('Açıklama')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _lookingCtrl,
              decoration: InputDecoration(
                labelText: context.tr('Aranan Beceriler (virgülle)'),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPublic,
              onChanged: (v) => setState(() => _isPublic = v),
              title: Text(
                context.tr('Keşfet\'te açık olsun'),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('İptal')),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            final lookingFor = _lookingCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            Navigator.pop(context, <String, dynamic>{
              'name': name,
              'category': _category,
              'description': _descCtrl.text.trim(),
              'lookingFor': lookingFor,
              'isPublic': _isPublic,
            });
          },
          child: Text(context.tr('Kaydet')),
        ),
      ],
    );
  }
}
