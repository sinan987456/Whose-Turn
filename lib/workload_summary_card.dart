import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';

class WorkloadSummaryCard extends StatelessWidget {
  const WorkloadSummaryCard({
    required this.memberNames,
    required this.tasks,
    required this.history,
    super.key,
  });

  final Map<String, String> memberNames;
  final List<QueryDocumentSnapshot> tasks;
  final List<QueryDocumentSnapshot> history;

  @override
  Widget build(BuildContext context) {
    final completedEffort = <String, int>{
      for (final uid in memberNames.keys) uid: 0,
    };

    for (final doc in history) {
      final data = doc.data() as Map<String, dynamic>?;
      if (data == null) continue;
      final uid = data['memberUid']?.toString() ?? '';
      if (uid.isEmpty) continue;
      final effort = data['effortPoints'] is int
          ? data['effortPoints'] as int
          : 1;
      completedEffort[uid] = (completedEffort[uid] ?? 0) + effort;
    }

    final maxEffort = completedEffort.values.fold<int>(1, max);
    final totalEffort = completedEffort.values.fold<int>(0, (a, b) => a + b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface(context),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.bar_chart_rounded,
                    color: AppColors.primary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('İş Yükü Dağılımı'),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                      Text(
                        context.tr(
                          '${tasks.length} aktif görev · $totalEffort toplam efor',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (completedEffort.isEmpty)
              Text(
                context.tr('Henüz üye verisi yok.'),
                style: TextStyle(color: AppColors.inkSecondary(context)),
              )
            else
              for (final entry in completedEffort.entries) ...[
                Builder(
                  builder: (context) {
                    final name = memberNames[entry.key] ?? entry.key;
                    final ratio = totalEffort == 0
                        ? 0.0
                        : (entry.value / maxEffort).clamp(0.0, 1.0);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 11,
                                backgroundColor: AppColors.primarySurface(
                                  context,
                                ),
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink(context),
                                  ),
                                ),
                              ),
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
                                  context.tr('${entry.value} efor'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.inkSecondary(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 7,
                              backgroundColor: AppColors.muted(context),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
  }
}
