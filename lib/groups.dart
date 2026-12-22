import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'ai_recommendation_service.dart';
import 'app_localization.dart';
import 'app_theme.dart';
import 'group_category.dart';
import 'group_service.dart';
import 'member_rating.dart';

class GroupsPage extends StatefulWidget {
  const GroupsPage({
    required this.user,
    this.activeGroupId,
    this.searchQuery = '',
    this.onGroupSelected,
    this.onUseDemoMode,
    super.key,
  });

  final User user;
  final String? activeGroupId;
  final String searchQuery;
  final ValueChanged<String>? onGroupSelected;
  final VoidCallback? onUseDemoMode;

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  final GroupService _service = GroupService();
  final TextEditingController _inviteCodeController = TextEditingController();
  String _section = 'mine'; // mine | discover
  String _categoryFilter = 'all';
  bool _busy = false;

  @override
  void dispose() {
    _inviteCodeController.dispose();
    super.dispose();
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr(msg))),
    );
  }

  Future<void> _confirmDeleteGroup(String groupId, String groupName) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Grup kalıcı olarak silinsin mi?')),
        content: Text(
          ctx.tr(
            '"$groupName" grubu; üyeleri, görevleri, geçmişi, puanlamaları ve kanıt fotoğraflarıyla birlikte silinecek. Bu işlem geri alınamaz.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Vazgeç')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('Kalıcı sil')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await _service.deleteGroup(user: widget.user, groupId: groupId);
      if (!mounted) return;
      if (widget.activeGroupId == groupId) {
        widget.onUseDemoMode?.call();
      }
      _showMsg('"$groupName" grubu kalıcı olarak silindi.');
    } catch (error) {
      _showMsg('Grup silinemedi: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shareInviteCode(String groupName, GroupCategory category, String code) {
    SharePlus.instance.share(
      ShareParams(
        text: context.tr(
          'Sıra Kimde? "{name}" ({category}) ekibine katıl! Davet kodu: {code}',
          {
            'name': groupName,
            'category': context.tr(category.label),
            'code': code,
          },
        ),
      ),
    );
  }
  Future<void> _openCreateGroupSheet({GroupCategory? initialCategory}) async {
    if (_busy) return;
    final res = await showModalBottomSheet<_CreateGroupData>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _CreateGroupSheet(
        initialCategory: initialCategory ?? GroupCategory.project,
      ),
    );
    if (res == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final groupId = await _service.createGroup(
        user: widget.user,
        name: res.name,
        category: res.category,
        description: res.description,
        lookingFor: res.lookingFor,
        isPublic: res.isPublic,
        seedStarterTasks: res.seedStarterTasks,
      );
      if (!mounted) return;
      widget.onGroupSelected?.call(groupId);
      _showMsg(
        context.tr('{name} ({category}) oluşturuldu!', {
          'name': res.name,
          'category': context.tr(res.category.label),
        }),
      );
    } catch (e) {
      _showMsg(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openJoinDialog() async {
    if (_busy) return;
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Davet Koduyla Katıl')),
        content: TextField(
          controller: _inviteCodeController,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: context.tr('Davet Kodu'),
            hintText: context.tr('Örn. 7K9P2M'),
            prefixIcon: const Icon(Icons.vpn_key_outlined),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('İptal')),
          ),
          FilledButton(
            onPressed: () {
              final val = _inviteCodeController.text.trim().toUpperCase();
              if (val.isNotEmpty) Navigator.pop(ctx, val);
            },
            child: Text(context.tr('Önizle')),
          ),
        ],
      ),
    );
    if (code == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final preview = await _service.previewGroupByCode(code: code);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _InvitePreviewDialog(preview: preview),
      );
      if (confirmed != true || !mounted) return;

      final groupId = await _service.joinGroupByCode(
        user: widget.user,
        code: code,
      );
      if (!mounted) return;
      _inviteCodeController.clear();
      widget.onGroupSelected?.call(groupId);
      _showMsg(
        context.tr('"{group}" grubuna katıldın.', {'group': preview.groupName}),
      );
    } catch (e) {
      _showMsg(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _previewAndJoinPublic(String groupId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final preview = await _service.previewPublicGroup(groupId: groupId);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _InvitePreviewDialog(preview: preview),
      );
      if (confirmed != true || !mounted) return;

      await _service.joinPublicGroup(user: widget.user, groupId: groupId);
      if (!mounted) return;
      widget.onGroupSelected?.call(groupId);
      _showMsg(
        context.tr('"{group}" ekibine katıldın!', {'group': preview.groupName}),
      );
    } catch (e) {
      _showMsg(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _matchesCategory(Map<String, dynamic> data) {
    final query = widget.searchQuery.trim().toLowerCase();
    if (query.isNotEmpty) {
      final name = (data['name'] as String?)?.toLowerCase() ?? '';
      final desc = (data['description'] as String?)?.toLowerCase() ?? '';
      if (!name.contains(query) && !desc.contains(query)) return false;
    }
    if (_categoryFilter == 'all') return true;
    final cat = GroupCategory.fromId(data['category']?.toString());
    return cat.id == _categoryFilter;
  }

  @override
  Widget build(BuildContext context) {
    final searching = widget.searchQuery.trim().isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      children: [
        if (!searching) ...[
          _buildBentoActionDeck(),
          const SizedBox(height: 16),
        ],
        SizedBox(
          height: 82,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _categoryBubble(
                id: 'all',
                label: 'Tümü',
                icon: Icons.apps_rounded,
                gradient: AppColors.heroGradient,
              ),
              for (final cat in GroupCategory.values)
                _categoryBubble(
                  id: cat.id,
                  label: cat.label,
                  icon: cat.icon,
                  gradient: AppColors.gradientForCategory(cat.id),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.stroke(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: _segmentPill(
                  active: _section == 'mine',
                  icon: Icons.groups_rounded,
                  label: 'Gruplarım',
                  onTap: () => setState(() => _section = 'mine'),
                ),
              ),
              Expanded(
                child: _segmentPill(
                  active: _section == 'discover',
                  icon: Icons.explore_rounded,
                  label: 'Keşfet (Açık)',
                  onTap: () => setState(() => _section = 'discover'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_section == 'mine')
          _buildMyGroupsSection()
        else
          _buildDiscoverSection(),
      ],
    );
  }

  Widget _buildBentoActionDeck() {
    return SizedBox(
      height: 186,
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: _busy ? null : () => _openCreateGroupSheet(),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: AppColors.magentaGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.magenta.withValues(alpha: .28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -24,
                      bottom: -24,
                      child: Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: .1),
                        ),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .2),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.rocket_launch_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.tr('Yeni Ekip\nveya Proje'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                context.tr('+ Oluştur'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 10,
            child: Column(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: _busy ? null : _openJoinDialog,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: AppColors.mintGradient,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.turquoise.withValues(alpha: .22),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .22),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.vpn_key_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  context.tr('Kodla Katıl'),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  context.tr('Davet kodu gir'),
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () {
                      if (widget.activeGroupId != null &&
                          widget.onUseDemoMode != null) {
                        widget.onUseDemoMode!();
                      } else {
                        setState(() => _section = 'discover');
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: widget.activeGroupId != null
                            ? AppColors.amberGradient
                            : AppColors.coralGradient,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.coral.withValues(alpha: .22),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .22),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              widget.activeGroupId != null
                                  ? Icons.science_rounded
                                  : Icons.explore_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  context.tr(
                                    widget.activeGroupId != null
                                        ? 'Demo Modu'
                                        : 'Açık Projeler',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  context.tr(
                                    widget.activeGroupId != null
                                        ? 'Yerel alana geç'
                                        : 'Ekip bul & katıl',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryBubble({
    required String id,
    required String label,
    required IconData icon,
    required LinearGradient gradient,
  }) {
    final selected = _categoryFilter == id;
    return GestureDetector(
      onTap: () => setState(() => _categoryFilter = id),
      child: Container(
        width: 82,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? null : AppColors.card(context),
          gradient: selected ? gradient : null,
          borderRadius: BorderRadius.circular(18),
          border: selected
              ? null
              : Border.all(color: AppColors.stroke(context)),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: .18),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? Colors.white : AppColors.accentForCategory(id),
            ),
            const SizedBox(height: 5),
            Text(
              context.tr(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppColors.ink(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmentPill({
    required bool active,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: active ? AppColors.navy : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? Colors.white : AppColors.inkSecondary(context),
            ),
            const SizedBox(width: 6),
            Text(
              context.tr(label),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: active ? Colors.white : AppColors.inkSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyGroupsSection() {
    return StreamBuilder(
      stream: _service.watchUserGroups(widget.user.uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(context.tr('Gruplar alınamadı: ${snapshot.error}')),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final docs =
            ((snapshot.data as QuerySnapshot?)?.docs ??
                    const <QueryDocumentSnapshot>[])
                .where(
                  (d) => _matchesCategory(
                    (d.data() as Map<String, dynamic>?) ?? const {},
                  ),
                )
                .toList();

        if (docs.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(
                    Icons.groups_2_outlined,
                    size: 42,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('Bu kategoride henüz grubun yok.'),
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Yukarıdan yeni bir ekip oluşturabilir veya Keşfet sekmesinden açık projelere katılabilirsin.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _section = 'discover'),
                    icon: const Icon(Icons.explore_outlined, size: 18),
                    label: Text(context.tr('Açık Projeleri Keşfet')),
                  ),
                ],
              ),
            ),
          );
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.94,
          ),
          itemBuilder: (_, index) => _buildGroupTile(docs[index]),
        );
      },
    );
  }

  Widget _buildDiscoverSection() {
    return StreamBuilder(
      stream: _service.watchPublicGroups(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                context.tr('Açık projeler alınamadı: ${snapshot.error}'),
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final docs =
            ((snapshot.data as QuerySnapshot?)?.docs ??
                    const <QueryDocumentSnapshot>[])
                .where((d) {
                  final data = (d.data() as Map<String, dynamic>?) ?? const {};
                  final members = ((data['memberUids'] as List?) ?? const [])
                      .map((e) => e.toString())
                      .toSet();
                  return !members.contains(widget.user.uid) &&
                      _matchesCategory(data);
                })
                .toList();

        if (docs.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(
                    Icons.explore_outlined,
                    size: 40,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('Şu an katılabileceğin açık proje yok.'),
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Yeni bir ekip kurarken "Keşfet\'te açık olsun" seçeneğini açarak başkalarının seni bulmasını sağlayabilirsin.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _openCreateGroupSheet(
                      initialCategory: GroupCategory.project,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.tr('İlk Açık Ekibi Kur')),
                  ),
                ],
              ),
            ),
          );
        }

        final docById = <String, QueryDocumentSnapshot>{
          for (final d in docs) d.id: d,
        };
        final projectCandidates = docs.map((d) {
          final data = (d.data() as Map<String, dynamic>?) ?? const {};
          final category = GroupCategory.fromId(data['category']?.toString());
          final lookingFor = ((data['lookingFor'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList();
          final members = ((data['memberUids'] as List?) ?? const []);
          final previews =
              (data['memberPreviews'] as Map<String, dynamic>?) ?? const {};
          var ratingSum = 0;
          var ratingCnt = 0;
          for (final value in previews.values) {
            if (value is Map<String, dynamic>) {
              ratingSum += (value['ratingTotal'] as num?)?.toInt() ?? 0;
              ratingCnt += (value['ratingCount'] as num?)?.toInt() ?? 0;
            }
          }
          return ProjectCandidate(
            id: d.id,
            name: (data['name'] as String?) ?? 'Proje',
            categoryLabel: category.label,
            description: (data['description'] as String?) ?? '',
            lookingFor: lookingFor,
            memberCount: members.length,
            teamAverageRating: ratingCnt > 0 ? ratingSum / ratingCnt : null,
          );
        }).toList();

        final ranked = AiRecommendationService.rankProjectsForUser(
          projects: projectCandidates,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primarySurface(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr(
                        'AI Önerilen Projeler · Ekip puanı ve beceri uyumuna göre sıralandı',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final rec in ranked) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4),
                child: Row(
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
                        'AI %${rec.matchPercent} · ${rec.reason}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildPublicDiscoverCard(docById[rec.project.id]!),
            ],
          ],
        );
      },
    );
  }

  Widget _buildGroupTile(QueryDocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    final groupName = data['name'] as String? ?? context.tr('İsimsiz Grup');
    final category = GroupCategory.fromId(data['category']?.toString());
    final inviteCode = (data['inviteCode'] as String?) ?? '';
    final memberCount = ((data['memberUids'] as List?) ?? const []).length;
    final isSelected = doc.id == widget.activeGroupId;
    final ownerUid = (data['ownerUid'] as String?) ?? '';
    final isOwner = ownerUid == widget.user.uid;
    final accent = AppColors.accentForCategory(category.id);
    final soft = AppColors.softForCategory(category.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isSelected ? accent : AppColors.stroke(context),
          width: isSelected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? accent.withValues(alpha: .16)
                : Colors.black.withValues(alpha: .03),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => widget.onGroupSelected?.call(doc.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isSelected ? accent : soft,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      category.icon,
                      color: isSelected ? Colors.white : accent,
                      size: 21,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            context.tr('Aktif'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.secondary,
                            ),
                          ),
                        )
                      else if (!isOwner && inviteCode.isNotEmpty)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: context.tr('Davet kodunu paylaş'),
                          onPressed: () =>
                              _shareInviteCode(groupName, category, inviteCode),
                          icon: Icon(Icons.share_rounded, size: 18, color: accent),
                        ),
                      if (isOwner)
                        PopupMenuButton<String>(
                          tooltip: context.tr('Grup seçenekleri'),
                          onSelected: (value) {
                            if (value == 'share') {
                              _shareInviteCode(groupName, category, inviteCode);
                            } else if (value == 'delete') {
                              _confirmDeleteGroup(doc.id, groupName);
                            }
                          },
                          itemBuilder: (menuContext) => [
                            if (inviteCode.isNotEmpty)
                              PopupMenuItem(
                                value: 'share',
                                child: Text(menuContext.tr('Davet kodunu paylaş')),
                              ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(menuContext.tr('Grubu kalıcı sil')),
                            ),
                          ],
                          icon: Icon(Icons.more_vert_rounded, color: accent),
                        ),
                    ],
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    groupName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink(context),
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      '${context.tr(category.label)} · $memberCount üye',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.inkSecondary(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (inviteCode.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: inviteCode));
                    _showMsg(context.tr('Davet kodu kopyalandı: $inviteCode'));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.muted(context),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          inviteCode,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: AppColors.ink(context),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.copy_rounded,
                          size: 12,
                          color: AppColors.inkSecondary(context),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPublicDiscoverCard(QueryDocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? const {};
    final groupName = data['name'] as String? ?? context.tr('Açık Ekip');
    final category = GroupCategory.fromId(data['category']?.toString());
    final description = (data['description'] as String?)?.trim() ?? '';
    final lookingFor = ((data['lookingFor'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final memberCount = ((data['memberUids'] as List?) ?? const []).length;
    final gradient = AppColors.gradientForCategory(category.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.stroke(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(21),
              ),
            ),
            child: Row(
              children: [
                Icon(category.icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    groupName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr('$memberCount üye'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (description.isNotEmpty) ...[
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.ink(context),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (lookingFor.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final skill in lookingFor)
                        Chip(
                          label: Text(
                            skill,
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      category.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkSecondary(context),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _previewAndJoinPublic(doc.id),
                      icon: const Icon(Icons.visibility_outlined, size: 17),
                      label: Text(context.tr('Üyeleri Gör & Katıl')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateGroupData {
  const _CreateGroupData({
    required this.name,
    required this.category,
    required this.description,
    required this.lookingFor,
    required this.isPublic,
    required this.seedStarterTasks,
  });

  final String name;
  final GroupCategory category;
  final String description;
  final List<String> lookingFor;
  final bool isPublic;
  final bool seedStarterTasks;
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet({this.initialCategory = GroupCategory.project});

  final GroupCategory initialCategory;

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _skillsCtrl = TextEditingController();
  late GroupCategory _category = widget.initialCategory;
  late bool _isPublic = widget.initialCategory != GroupCategory.home;
  bool _seedStarterTasks = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _skillsCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final skills = _skillsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    Navigator.pop(
      context,
      _CreateGroupData(
        name: name,
        category: _category,
        description: _descCtrl.text.trim(),
        lookingFor: skills,
        isPublic: _isPublic,
        seedStarterTasks: _seedStarterTasks,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).padding.bottom + bottomInset + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.stroke(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('Yeni Grup veya Proje Kur'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr(
                'Ev işleri, üniversite dersi, yazılım projesi veya etkinlik için ekip oluştur.',
              ),
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.inkSecondary(context),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in GroupCategory.values)
                  ChoiceChip(
                    avatar: Icon(
                      cat.icon,
                      size: 16,
                      color: AppColors.accentForCategory(cat.id),
                    ),
                    label: Text(context.tr(cat.label)),
                    selected: _category == cat,
                    onSelected: (_) => setState(() {
                      _category = cat;
                      if (cat == GroupCategory.home) _isPublic = false;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('Grup / Proje Adı'),
                hintText: _category == GroupCategory.project
                    ? context.tr('Örn. COMP205 Mobil Ekip')
                    : _category == GroupCategory.home
                    ? context.tr('Örn. Ev 304')
                    : context.tr('Örn. Bitirme Sunumu Grubu'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('Kısa Açıklama (isteğe bağlı)'),
                hintText: context.tr(
                  'Ne üzerine çalışıyorsunuz? Kimleri arıyorsunuz?',
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _skillsCtrl,
              decoration: InputDecoration(
                labelText: context.tr('Aranan Roller / Beceriler (virgülle)'),
                hintText: context.tr('Örn. Flutter, UI/UX, Sunum, Araştırma'),
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPublic,
              onChanged: (v) => setState(() => _isPublic = v),
              title: Text(
                context.tr('Keşfet\'te açık olsun'),
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                context.tr(
                  'Birbirini tanımayan kullanıcılar grubu görüp katılabilir.',
                ),
                style: TextStyle(fontSize: 11.5),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _seedStarterTasks,
              onChanged: (v) => setState(() => _seedStarterTasks = v),
              title: Text(
                context.tr('Örnek başlangıç görevleri ekle'),
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.rocket_launch_rounded, size: 19),
                label: Text(context.tr('Oluştur ve Başla')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitePreviewDialog extends StatelessWidget {
  const _InvitePreviewDialog({required this.preview});

  final GroupInvitePreview preview;

  @override
  Widget build(BuildContext context) {
    final sorted = [...preview.members]
      ..sort(
        (a, b) => compareMemberRecommendations(
          leftName: a['displayName']?.toString() ?? '',
          leftRating: MemberRatingSummary.fromProfileData(a),
          rightName: b['displayName']?.toString() ?? '',
          rightRating: MemberRatingSummary.fromProfileData(b),
        ),
      );

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            preview.category.icon,
            color: AppColors.accentForCategory(preview.category.id),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(preview.groupName)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  '${context.tr(preview.category.label)} · ${preview.memberCount} üye',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (preview.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(preview.description, style: const TextStyle(fontSize: 13)),
              ],
              if (preview.lookingFor.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in preview.lookingFor)
                      Chip(
                        label: Text(tag, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text(
                context.tr('Mevcut Üyeler & Akran Puanları'),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              if (sorted.isEmpty)
                Text(context.tr('Üye önizleme bilgisi henüz yok.'))
              else
                for (final m in sorted)
                  Builder(
                    builder: (context) {
                      final name = m['displayName']?.toString() ?? 'Üye';
                      final role = m['role']?.toString() ?? 'Üye';
                      final summary = MemberRatingSummary.fromProfileData(m);
                      final ratingText = summary.count > 0
                          ? '${summary.average.toStringAsFixed(1)} ★ (${summary.count})'
                          : context.tr('Puan yok');
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 17,
                          backgroundColor: AppColors.softForCategory(
                            preview.category.id,
                          ),
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : '?',
                            style: TextStyle(
                              color: AppColors.accentForCategory(
                                preview.category.id,
                              ),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('${context.tr(role)} · $ratingText'),
                      );
                    },
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('Vazgeç')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.tr('Ekibe Katıl')),
        ),
      ],
    );
  }
}
