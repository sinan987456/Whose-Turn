import 'package:flutter/material.dart';

import 'ai_eval_runner.dart';
import 'app_localization.dart';
import 'app_theme.dart';

Future<void> showAiEvalSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _AiEvalSheet(),
  );
}

class _AiEvalSheet extends StatefulWidget {
  const _AiEvalSheet();

  @override
  State<_AiEvalSheet> createState() => _AiEvalSheetState();
}

class _AiEvalSheetState extends State<_AiEvalSheet> {
  TrackBEvalSummary? _summary;
  bool _running = true;

  @override
  void initState() {
    super.initState();
    _runEval();
  }

  Future<void> _runEval() async {
    setState(() => _running = true);
    final result = await runTrackBEvaluation();
    if (!mounted) return;
    setState(() {
      _summary = result;
      _running = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.86;
    final summary = _summary;

    return SizedBox(
      height: height,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.fact_check_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Track B AI Değerlendirme'),
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink(context),
                          ),
                        ),
                        Text(
                          context.tr(
                            '30 soruluk Tool-Calling + Mini-RAG canlı testi',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.inkSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Tekrar Çalıştır'),
                    onPressed: _running ? null : _runEval,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (_running || summary == null)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppColors.heroGradient,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${summary.passedCount} / ${summary.totalCount} (${summary.passRate.toStringAsFixed(0)}%)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Araç doğruluğu: ${summary.toolMatchedCount}/${summary.totalCount} · Ort. ${summary.averageMs.toStringAsFixed(1)} ms',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.verified_outlined,
                            color: Colors.white,
                            size: 36,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr('Kategori Bazlı Başarı'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...summary.categoryBreakdown.entries.map((entry) {
                      final ratio = entry.value.total == 0
                          ? 0.0
                          : entry.value.passed / entry.value.total;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  entry.key,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink(context),
                                  ),
                                ),
                                Text(
                                  '${entry.value.passed}/${entry.value.total}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 6,
                                backgroundColor: AppColors.muted(context),
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Text(
                      context.tr('Soru Detayları'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...summary.results.map(
                      (r) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          leading: Icon(
                            r.passed
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            color: r.passed
                                ? AppColors.secondary
                                : AppColors.danger,
                            size: 20,
                          ),
                          title: Text(
                            '#${r.evalCase.id} · ${r.evalCase.question}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink(context),
                            ),
                          ),
                          subtitle: Text(
                            '${r.evalCase.category} · ${r.evalCase.expectedTool ?? 'doğrudan'}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.inkMuted(context),
                            ),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  r.reply.text,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    color: AppColors.inkSecondary(context),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
