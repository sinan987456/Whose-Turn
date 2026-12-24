import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'state/app_controller.dart';
import 'weekly_report_sheet.dart';

/// Computes daily completed task counts for the last 7 days (oldest → today).
List<({String label, int count})> computeLast7DaysActivity(
  AppController controller, [
  DateTime? now,
]) {
  const dayNames = <String>['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final result = <({String label, int count})>[];

  for (var offset = 6; offset >= 0; offset--) {
    final day = today.subtract(Duration(days: offset));
    final count = controller.history.where((h) {
      return h.effortPoints > 0 &&
          h.time.year == day.year &&
          h.time.month == day.month &&
          h.time.day == day.day;
    }).length;
    result.add((label: dayNames[day.weekday - 1], count: count));
  }
  return result;
}

Future<void> showAnalyticsDashboardSheet(
  BuildContext context, {
  required AppController controller,
  required String workspaceName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _AnalyticsDashboardSheet(
      controller: controller,
      workspaceName: workspaceName,
    ),
  );
}

class _AnalyticsDashboardSheet extends StatefulWidget {
  const _AnalyticsDashboardSheet({
    required this.controller,
    required this.workspaceName,
  });

  final AppController controller;
  final String workspaceName;

  @override
  State<_AnalyticsDashboardSheet> createState() =>
      _AnalyticsDashboardSheetState();
}

class _AnalyticsDashboardSheetState extends State<_AnalyticsDashboardSheet> {
  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final balance = ctrl.computeGroupBalanceScore();
    final efforts = ctrl.memberEffortTotals();
    final totalEffort = efforts.values.fold<int>(0, (acc, v) => acc + v);
    final memberCount = ctrl.members.isEmpty ? 1 : ctrl.members.length;
    final fairTargetPct = (100.0 / memberCount);
    final dailyBars = computeLast7DaysActivity(ctrl);
    final maxDaily = dailyBars.fold<int>(1, (acc, d) => math.max(acc, d.count));

    final gaugeColor = balance >= 80
        ? AppColors.secondary
        : balance >= 60
        ? AppColors.warning
        : AppColors.danger;

    final sortedMembers = [...ctrl.members]
      ..sort((a, b) => (efforts[b.name] ?? 0).compareTo(efforts[a.name] ?? 0));

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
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
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.insights_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Adalet & İş Yükü Analitiği'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink(context),
                          ),
                        ),
                        Text(
                          widget.workspaceName,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Fairness Gauge + Executive Summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.muted(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.stroke(context)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: CustomPaint(
                        painter: _FairnessGaugePainter(
                          progress: balance / 100.0,
                          color: gaugeColor,
                          trackColor: AppColors.stroke(context),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '%$balance',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.ink(context),
                                ),
                              ),
                              Text(
                                'Denge',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.inkSecondary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            balance >= 80
                                ? context.tr('Ekip yükü dengeli')
                                : balance >= 60
                                ? context.tr('Hafif yük dengesizliği var')
                                : context.tr('Acil dengeleme önerilir'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Toplam $totalEffort efor · ${ctrl.tasks.length} aktif görev · ${ctrl.currentStreakDays()} gün seri',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (balance < 85 && ctrl.tasks.isNotEmpty)
                            FilledButton.tonalIcon(
                              onPressed: () {
                                final changed = ctrl.balanceTaskTurns();
                                setState(() {});
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      changed > 0
                                          ? '$changed görevin sırası adil şekilde dengelendi.'
                                          : 'Sıralar zaten en dengeli durumda.',
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.tune_rounded, size: 16),
                              label: Text(context.tr('Sıraları Dengele')),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // 7-Day Activity Bar Chart
              Text(
                context.tr('Son 7 Gün Aktivite Grafiği'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                decoration: BoxDecoration(
                  color: AppColors.muted(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.stroke(context)),
                ),
                child: SizedBox(
                  height: 112,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: dailyBars.map((d) {
                      final barHeight = d.count == 0
                          ? 6.0
                          : 14.0 + (d.count / maxDaily) * 58.0;
                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${d.count}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: d.count > 0
                                    ? AppColors.primary
                                    : AppColors.inkMuted(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 22,
                              height: barHeight,
                              decoration: BoxDecoration(
                                color: d.count > 0
                                    ? AppColors.primary
                                    : AppColors.stroke(context),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              d.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.inkSecondary(context),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              // Effort Share vs Fair Target
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.tr('Üye Efor Payı'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink(context),
                    ),
                  ),
                  Text(
                    'Adil Hedef: %${fairTargetPct.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkSecondary(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...sortedMembers.map((m) {
                final ef = efforts[m.name] ?? 0;
                final pct = totalEffort == 0 ? 0.0 : (ef / totalEffort) * 100.0;
                final overTarget = totalEffort > 0 && pct > fairTargetPct + 10;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: m.color,
                            child: Text(
                              m.avatarText,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              m.isOnLeave ? '${m.name} (İzinli)' : m.name,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink(context),
                              ),
                            ),
                          ),
                          Text(
                            '$ef efor (%${pct.toStringAsFixed(0)})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: overTarget
                                  ? AppColors.warning
                                  : AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (pct / 100.0).clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: AppColors.muted(context),
                          color: overTarget ? AppColors.warning : m.color,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    showWeeklyReportSheet(
                      context,
                      controller: ctrl,
                      workspaceName: widget.workspaceName,
                    );
                  },
                  icon: const Icon(Icons.assessment_outlined, size: 18),
                  label: Text(context.tr('Haftalık Raporu Aç & Paylaş')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FairnessGaugePainter extends CustomPainter {
  const _FairnessGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 8;
    const strokeWidth = 9.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FairnessGaugePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
