import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'fairness_service.dart';

class FairnessTab extends StatefulWidget {
  const FairnessTab({
    required this.memberUids,
    required this.memberNames,
    required this.memberProfiles,
    required this.historyDocs,
    required this.geminiApiKey,
    required this.onConfigureApiKey,
    super.key,
  });

  final List<String> memberUids;
  final Map<String, String> memberNames;
  final Map<String, Map<String, dynamic>> memberProfiles;
  final List<QueryDocumentSnapshot> historyDocs;
  final String geminiApiKey;
  final VoidCallback onConfigureApiKey;

  @override
  State<FairnessTab> createState() => _FairnessTabState();
}

class _FairnessTabState extends State<FairnessTab> {
  final FairnessService _fairnessService = FairnessService();
  FairnessReport? _aiReport;
  bool _isAnalyzing = false;

  List<Map<String, dynamic>> get _historyItems => widget.historyDocs
      .map((doc) => (doc.data() as Map<String, dynamic>?) ?? const {})
      .toList();

  Future<void> _runGeminiAnalysis() async {
    if (widget.geminiApiKey.trim().isEmpty) {
      widget.onConfigureApiKey();
      return;
    }

    setState(() => _isAnalyzing = true);
    try {
      final report = await _fairnessService.evaluateWithGemini(
        apiKey: widget.geminiApiKey,
        languageCode: Localizations.localeOf(context).languageCode,
        memberUids: widget.memberUids,
        memberNames: widget.memberNames,
        memberProfiles: widget.memberProfiles,
        historyItems: _historyItems,
      );
      if (!mounted) return;
      setState(() => _aiReport = report);
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deterministicReport = _fairnessService.computeDeterministicReport(
      memberUids: widget.memberUids,
      memberNames: widget.memberNames,
      memberProfiles: widget.memberProfiles,
      historyItems: _historyItems,
    );

    final report = _aiReport ?? deterministicReport;
    final hasApiKey = widget.geminiApiKey.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: .22),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: report.groupBalanceScore / 100.0,
                          strokeWidth: 7,
                          backgroundColor: Colors.white.withValues(alpha: .2),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                        Text(
                          '%${report.groupBalanceScore}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Adalet & Denge Skoru'),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.tr(report.summary),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: .9),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _heroKpi('${report.totalCompletedTasks}', 'Tamamlanan'),
                  const SizedBox(width: 8),
                  _heroKpi('${report.totalEffort}', 'Toplam Efor'),
                  const SizedBox(width: 8),
                  _heroKpi(hasApiKey ? 'AI Hazır' : 'Oto Motor', 'Analiz Modu'),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primary,
                      ),
                      onPressed: _isAnalyzing ? null : _runGeminiAnalysis,
                      icon: _isAnalyzing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        context.tr(
                          _isAnalyzing
                              ? 'Analiz ediliyor...'
                              : hasApiKey
                              ? 'Gemini AI ile Yenile'
                              : 'Gemini AI Anahtarı Ekle',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: .18),
                      foregroundColor: Colors.white,
                    ),
                    tooltip: context.tr('Gemini API Anahtarı'),
                    onPressed: widget.onConfigureApiKey,
                    icon: const Icon(Icons.key_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              Icons.verified_outlined,
              size: 15,
              color: AppColors.inkSecondary(context),
            ),
            const SizedBox(width: 6),
            Text(
              context.tr('Kaynak: ${report.sourceLabel}'),
              style: TextStyle(
                fontSize: 12,
                color: AppColors.inkSecondary(context),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (report.alerts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.warningSurface(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: .35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFD97706),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('Adalet & Sapma Uyarıları'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final alert in report.alerts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      context.tr(alert),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.ink(context),
                        height: 1.35,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          context.tr('Üye Memnuniyet & Güvenilirlik'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.ink(context),
          ),
        ),
        const SizedBox(height: 10),
        if (report.memberMetrics.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                context.tr('Henüz üye verisi bulunmuyor.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.inkSecondary(context)),
              ),
            ),
          )
        else
          for (final metric in report.memberMetrics)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 21,
                          backgroundColor: AppColors.primarySurface(context),
                          child: Text(
                            metric.displayName.isNotEmpty
                                ? metric.displayName[0].toUpperCase()
                                : '?',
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
                                metric.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink(context),
                                ),
                              ),
                              Text(
                                context.tr(
                                  '${metric.completedTasks} görev · ${metric.totalEffort} efor',
                                ),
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
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.secondarySurface(context),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${metric.satisfactionScore.round()}/100',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _miniMetric(
                            'Efor Payı',
                            '%${metric.effortSharePercent.toStringAsFixed(0)} / %${metric.expectedSharePercent.toStringAsFixed(0)}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _miniMetric(
                            'Ağırlıklı Puan',
                            metric.difficultyWeightedScore > 0
                                ? '${metric.difficultyWeightedScore.toStringAsFixed(1)} ★'
                                : context.tr('Puan yok'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (metric.effortSharePercent / 100.0).clamp(
                          0.0,
                          1.0,
                        ),
                        minHeight: 7,
                        backgroundColor: AppColors.muted(context),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.muted(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        context.tr(metric.feedback),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.ink(context),
                          height: 1.35,
                        ),
                      ),
                    ),
                    if (metric.topTags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in metric.topTags)
                            Chip(
                              label: Text(
                                context.tr(tag),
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
      ],
    );
  }

  Widget _heroKpi(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              context.tr(label),
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: .85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniMetric(String label, String value) {
    return Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.muted(context),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr(label),
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.inkSecondary(context),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
