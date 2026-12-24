import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'state/app_controller.dart';

Future<void> showWeeklyReportSheet(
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
    builder: (_) => _WeeklyReportSheet(
      controller: controller,
      workspaceName: workspaceName,
    ),
  );
}

class _WeeklyReportSheet extends StatelessWidget {
  const _WeeklyReportSheet({
    required this.controller,
    required this.workspaceName,
  });

  final AppController controller;
  final String workspaceName;

  @override
  Widget build(BuildContext context) {
    final balance = controller.computeGroupBalanceScore();
    final efforts = controller.memberEffortTotals();
    final totalEffort = efforts.values.fold<int>(0, (acc, v) => acc + v);
    final weeklyDone = controller.weeklyCompletedCount();
    final streak = controller.currentStreakDays();
    final sortedMembers = [...controller.members]
      ..sort((a, b) => (efforts[b.name] ?? 0).compareTo(efforts[a.name] ?? 0));

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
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
                      Icons.assessment_outlined,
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
                          context.tr('Haftalık Özet'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink(context),
                          ),
                        ),
                        Text(
                          workspaceName,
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
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    _KpiCol(label: 'Denge', value: '%$balance'),
                    _KpiCol(label: 'Son 7 Gün', value: '$weeklyDone iş'),
                    _KpiCol(label: 'Toplam Efor', value: '$totalEffort'),
                    _KpiCol(label: 'Seri', value: '$streak gün'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('Üye Bazlı İş Yükü & Performans'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 8),
              ...sortedMembers.map((m) {
                final ef = efforts[m.name] ?? 0;
                final ratio = totalEffort == 0 ? 0.0 : ef / totalEffort;
                final avg = m.averagePerformanceRating;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.muted(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.stroke(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Text(
                                  m.name,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink(context),
                                  ),
                                ),
                                if (m.isOnLeave) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.warningSoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      m.leaveReason.isNotEmpty
                                          ? 'İzinli · ${m.leaveReason}'
                                          : 'İzinli',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Text(
                            '$ef efor · ${avg != null ? '${avg.toStringAsFixed(1)}★' : 'Puansız'}',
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
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio.clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor: AppColors.card(context),
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final text = controller.buildWeeklySummaryReport(
                          workspaceName: workspaceName,
                        );
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.tr('Haftalık rapor panoya kopyalandı.')),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: Text(context.tr('Metni Kopyala')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        final text = controller.buildWeeklySummaryReport(
                          workspaceName: workspaceName,
                        );
                        SharePlus.instance.share(ShareParams(text: text));
                      },
                      icon: const Icon(Icons.share_outlined, size: 17),
                      label: Text(context.tr('Raporu Paylaş')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final csv = controller.buildHistoryCsvExport();
                    Clipboard.setData(ClipboardData(text: csv));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          context.tr('Geçmiş denetim kaydı (CSV) panoya kopyalandı.'),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.table_chart_outlined, size: 17),
                  label: Text(context.tr('Geçmişi CSV Kopyala')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiCol extends StatelessWidget {
  const _KpiCol({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
