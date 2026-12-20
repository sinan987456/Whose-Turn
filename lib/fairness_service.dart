import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'member_rating.dart';
import 'task_effort.dart';

class MemberFairnessMetric {
  const MemberFairnessMetric({
    required this.uid,
    required this.displayName,
    required this.completedTasks,
    required this.totalEffort,
    required this.effortSharePercent,
    required this.expectedSharePercent,
    required this.peerReviewAverage,
    required this.peerReviewCount,
    required this.memberRatingAverage,
    required this.memberRatingCount,
    required this.difficultyWeightedScore,
    required this.satisfactionScore,
    required this.topTags,
    required this.feedback,
  });

  final String uid;
  final String displayName;
  final int completedTasks;
  final int totalEffort;
  final double effortSharePercent;
  final double expectedSharePercent;
  final double peerReviewAverage;
  final int peerReviewCount;
  final double memberRatingAverage;
  final int memberRatingCount;
  final double difficultyWeightedScore;
  final double satisfactionScore;
  final List<String> topTags;
  final String feedback;
}

class FairnessReport {
  const FairnessReport({
    required this.groupBalanceScore,
    required this.totalEffort,
    required this.totalCompletedTasks,
    required this.sourceLabel,
    required this.summary,
    required this.alerts,
    required this.memberMetrics,
    required this.generatedAt,
  });

  final int groupBalanceScore;
  final int totalEffort;
  final int totalCompletedTasks;
  final String sourceLabel;
  final String summary;
  final List<String> alerts;
  final List<MemberFairnessMetric> memberMetrics;
  final DateTime generatedAt;
}

class FairnessService {
  FairnessService({http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  static const String envGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
  );
  static const String defaultModel = 'gemini-2.5-flash';

  final http.Client _httpClient;

  static DateTime? _parseTimestamp(Object? value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  FairnessReport computeDeterministicReport({
    required List<String> memberUids,
    required Map<String, String> memberNames,
    required Map<String, Map<String, dynamic>> memberProfiles,
    required List<Map<String, dynamic>> historyItems,
    DateTime? now,
    String sourceLabel = 'Deterministik Motor',
  }) {
    final referenceNow = now ?? DateTime.now();
    final uniqueUids = memberUids.toSet().toList();
    final memberCount = uniqueUids.isEmpty ? 1 : uniqueUids.length;
    final expectedShare = 100.0 / memberCount;

    final completedTasksByUid = <String, int>{
      for (final uid in uniqueUids) uid: 0,
    };
    final effortByUid = <String, int>{for (final uid in uniqueUids) uid: 0};
    final weightedReviewSumByUid = <String, double>{
      for (final uid in uniqueUids) uid: 0,
    };
    final reviewWeightSumByUid = <String, double>{
      for (final uid in uniqueUids) uid: 0,
    };
    final rawReviewTotalByUid = <String, int>{
      for (final uid in uniqueUids) uid: 0,
    };
    final rawReviewCountByUid = <String, int>{
      for (final uid in uniqueUids) uid: 0,
    };
    final tagCountsByUid = <String, Map<String, int>>{
      for (final uid in uniqueUids) uid: <String, int>{},
    };
    final givenRatingsByRater = <String, List<int>>{};

    var totalEffort = 0;
    var staleUnreviewedCount = 0;

    for (final item in historyItems) {
      final uid = item['memberUid']?.toString() ?? '';
      if (uid.isEmpty) continue;
      if (!completedTasksByUid.containsKey(uid)) {
        completedTasksByUid[uid] = 0;
        effortByUid[uid] = 0;
        weightedReviewSumByUid[uid] = 0;
        reviewWeightSumByUid[uid] = 0;
        rawReviewTotalByUid[uid] = 0;
        rawReviewCountByUid[uid] = 0;
        tagCountsByUid[uid] = <String, int>{};
      }

      final effort = ((item['effortPoints'] as num?)?.toInt() ?? 1).clamp(1, 5);
      final difficultyWeight = 1.0 + (effort - 1) * 0.15;

      completedTasksByUid[uid] = (completedTasksByUid[uid] ?? 0) + 1;
      effortByUid[uid] = (effortByUid[uid] ?? 0) + effort;
      totalEffort += effort;

      final reviewCount = (item['reviewCount'] as num?)?.toInt() ?? 0;
      final reviewTotal = (item['reviewTotal'] as num?)?.toInt() ?? 0;
      if (reviewCount > 0 && reviewTotal >= reviewCount) {
        final avgReview = reviewTotal / reviewCount;
        weightedReviewSumByUid[uid] =
            (weightedReviewSumByUid[uid] ?? 0) + avgReview * difficultyWeight;
        reviewWeightSumByUid[uid] =
            (reviewWeightSumByUid[uid] ?? 0) + difficultyWeight;
        rawReviewTotalByUid[uid] =
            (rawReviewTotalByUid[uid] ?? 0) + reviewTotal;
        rawReviewCountByUid[uid] =
            (rawReviewCountByUid[uid] ?? 0) + reviewCount;
      } else {
        final completedAt = _parseTimestamp(item['completedAt']);
        if (completedAt != null &&
            referenceNow.difference(completedAt) >= const Duration(hours: 24)) {
          // Proposal Plan B: default 4-star score after 24 hours without review.
          staleUnreviewedCount++;
          weightedReviewSumByUid[uid] =
              (weightedReviewSumByUid[uid] ?? 0) + 4.0 * difficultyWeight;
          reviewWeightSumByUid[uid] =
              (reviewWeightSumByUid[uid] ?? 0) + difficultyWeight;
        }
      }

      final rawTagCounts = item['reviewTagCounts'];
      if (rawTagCounts is Map) {
        final targetTags = tagCountsByUid[uid]!;
        for (final entry in rawTagCounts.entries) {
          final count = (entry.value as num?)?.toInt() ?? 0;
          if (count > 0) {
            final key = entry.key.toString();
            targetTags[key] = (targetTags[key] ?? 0) + count;
          }
        }
      }

      final rawReviewerRatings = item['reviewerRatings'];
      if (rawReviewerRatings is Map) {
        for (final entry in rawReviewerRatings.entries) {
          final score = (entry.value as num?)?.toInt();
          if (score != null && score >= 1 && score <= 5) {
            givenRatingsByRater
                .putIfAbsent(entry.key.toString(), () => <int>[])
                .add(score);
          }
        }
      }
    }

    final alerts = <String>[];
    if (staleUnreviewedCount > 0) {
      alerts.add(
        '$staleUnreviewedCount görev 24 saati aşkın süredir puanlanmadığı için varsayılan 4.0★ ile değerlendirildi.',
      );
    }

    for (final entry in givenRatingsByRater.entries) {
      final ratings = entry.value;
      if (ratings.length < 3) continue;
      final allFive = ratings.every((r) => r == 5);
      final allOne = ratings.every((r) => r == 1);
      if (allFive || allOne) {
        final raterName = memberNames[entry.key] ?? entry.key;
        final star = allFive ? 5 : 1;
        alerts.add(
          '$raterName adlı üyenin yaptığı ${ratings.length} değerlendirmenin tamamı $star★ (olası puanlama yanlılığı).',
        );
      }
    }

    var totalDeviation = 0.0;
    final metrics = <MemberFairnessMetric>[];

    for (final uid in uniqueUids) {
      final name = memberNames[uid] ?? uid;
      final tasksDone = completedTasksByUid[uid] ?? 0;
      final effort = effortByUid[uid] ?? 0;
      final effortShare = totalEffort > 0
          ? (effort / totalEffort) * 100.0
          : expectedShare;
      if (totalEffort > 0) {
        totalDeviation += (effortShare - expectedShare).abs();
      }

      final memberSummary = MemberRatingSummary.fromProfileData(
        memberProfiles[uid],
      );
      final reviewCount = rawReviewCountByUid[uid] ?? 0;
      final reviewAvg = reviewCount > 0
          ? (rawReviewTotalByUid[uid] ?? 0) / reviewCount
          : 0.0;

      final weightSum = reviewWeightSumByUid[uid] ?? 0;
      final weightedReviewAvg = weightSum > 0
          ? (weightedReviewSumByUid[uid] ?? 0) / weightSum
          : 0.0;

      // Detect mismatch between direct member rating and task review average.
      if (memberSummary.count >= 1 &&
          reviewCount >= 1 &&
          (memberSummary.average - reviewAvg).abs() >= 1.5) {
        alerts.add(
          '$name için profil yıldızı (${memberSummary.average.toStringAsFixed(1)}★) ile görev puanları (${reviewAvg.toStringAsFixed(1)}★) arasında belirgin sapma var.',
        );
      }

      final double blendedFiveStar;
      if (weightedReviewAvg > 0 && memberSummary.count > 0) {
        blendedFiveStar =
            (weightedReviewAvg * 0.7) + (memberSummary.average * 0.3);
      } else if (weightedReviewAvg > 0) {
        blendedFiveStar = weightedReviewAvg;
      } else if (memberSummary.count > 0) {
        blendedFiveStar = memberSummary.average;
      } else if (tasksDone > 0) {
        blendedFiveStar = 4.0;
      } else {
        blendedFiveStar = 0.0;
      }

      final shareRatio = expectedShare > 0
          ? (effortShare / expectedShare).clamp(0.0, 1.35)
          : 1.0;
      final qualityComponent = blendedFiveStar > 0
          ? (blendedFiveStar / 5.0) * 70.0
          : (tasksDone > 0 ? 52.0 : 35.0);
      final workloadComponent = totalEffort > 0
          ? (min(shareRatio, 1.0) * 30.0)
          : 25.0;
      final satisfaction = (qualityComponent + workloadComponent).clamp(
        0.0,
        100.0,
      );

      final sortedTags = tagCountsByUid[uid]!.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final topTags = sortedTags.take(3).map((e) => e.key).toList();

      final feedback = _buildDeterministicFeedback(
        tasksDone: tasksDone,
        effortShare: effortShare,
        expectedShare: expectedShare,
        weightedScore: blendedFiveStar,
        topTags: topTags,
        totalEffort: totalEffort,
      );

      metrics.add(
        MemberFairnessMetric(
          uid: uid,
          displayName: name,
          completedTasks: tasksDone,
          totalEffort: effort,
          effortSharePercent: effortShare,
          expectedSharePercent: expectedShare,
          peerReviewAverage: reviewAvg,
          peerReviewCount: reviewCount,
          memberRatingAverage: memberSummary.average,
          memberRatingCount: memberSummary.count,
          difficultyWeightedScore: blendedFiveStar,
          satisfactionScore: satisfaction,
          topTags: topTags,
          feedback: feedback,
        ),
      );
    }

    metrics.sort((a, b) => b.satisfactionScore.compareTo(a.satisfactionScore));

    final maxDeviation = memberCount > 1
        ? 200.0 * (memberCount - 1) / memberCount
        : 100.0;
    final balanceScore = totalEffort == 0 || memberCount <= 1
        ? 100
        : (100.0 - (totalDeviation / maxDeviation) * 100.0).round().clamp(
            0,
            100,
          );

    final summary = totalEffort == 0
        ? 'Henüz tamamlanmış görev yok. Görev tamamlandıkça iş yükü dengesi ve memnuniyet skorları hesaplanacak.'
        : balanceScore >= 80
        ? 'Grup içi görev ve efor dağılımı oldukça dengeli (%$balanceScore).'
        : balanceScore >= 55
        ? 'İş yükü dağılımında orta düzeyde fark var (%$balanceScore denge).'
        : 'Bazı üyeler eforun büyük kısmını üstleniyor (%$balanceScore denge); sıra dağılımı önerilir.';

    return FairnessReport(
      groupBalanceScore: balanceScore,
      totalEffort: totalEffort,
      totalCompletedTasks: historyItems.length,
      sourceLabel: sourceLabel,
      summary: summary,
      alerts: alerts,
      memberMetrics: metrics,
      generatedAt: referenceNow,
    );
  }

  String _buildDeterministicFeedback({
    required int tasksDone,
    required double effortShare,
    required double expectedShare,
    required double weightedScore,
    required List<String> topTags,
    required int totalEffort,
  }) {
    if (tasksDone == 0) {
      return totalEffort == 0
          ? 'Henüz görev tamamlamadı.'
          : 'Henüz görev tamamlamadı; bir sonraki uygun görevde sıra alması dengeyi artırır.';
    }

    final parts = <String>[];
    if (effortShare >= expectedShare + 10) {
      parts.add('Grup ortalamasının üzerinde efor üstleniyor.');
    } else if (effortShare + 10 <= expectedShare) {
      parts.add('Diğer üyelere göre daha az efor payına sahip.');
    } else {
      parts.add('Efor dağılımı dengeli.');
    }

    if (weightedScore >= 4.2) {
      parts.add('Akran değerlendirmeleri çok olumlu.');
    } else if (weightedScore > 0 && weightedScore < 3.0) {
      parts.add('Tamamlama kalitesi için geri bildirimlere dikkat edilmeli.');
    }

    if (topTags.isNotEmpty) {
      parts.add('Öne çıkan etiketler: ${topTags.join(', ')}.');
    }
    return parts.join(' ');
  }

  Future<FairnessReport> evaluateWithGemini({
    required String apiKey,
    required List<String> memberUids,
    required Map<String, String> memberNames,
    required Map<String, Map<String, dynamic>> memberProfiles,
    required List<Map<String, dynamic>> historyItems,
    String model = defaultModel,
    String languageCode = 'tr',
    DateTime? now,
  }) async {
    final baseline = computeDeterministicReport(
      memberUids: memberUids,
      memberNames: memberNames,
      memberProfiles: memberProfiles,
      historyItems: historyItems,
      now: now,
    );

    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty || baseline.memberMetrics.isEmpty) {
      return baseline;
    }
    final responseLanguage = languageCode == 'en' ? 'English' : 'Turkish';

    // KVKK compliance: anonymize UIDs & display names before sending to Gemini.
    final aliasToUid = <String, String>{};
    final anonymizedMembers = <Map<String, dynamic>>[];
    for (int i = 0; i < baseline.memberMetrics.length; i++) {
      final metric = baseline.memberMetrics[i];
      final alias = 'member_${i + 1}';
      aliasToUid[alias] = metric.uid;
      anonymizedMembers.add({
        'id': alias,
        'completedTasks': metric.completedTasks,
        'totalEffort': metric.totalEffort,
        'effortSharePercent': double.parse(
          metric.effortSharePercent.toStringAsFixed(1),
        ),
        'expectedSharePercent': double.parse(
          metric.expectedSharePercent.toStringAsFixed(1),
        ),
        'peerReviewAverage': double.parse(
          metric.peerReviewAverage.toStringAsFixed(2),
        ),
        'peerReviewCount': metric.peerReviewCount,
        'memberRatingAverage': double.parse(
          metric.memberRatingAverage.toStringAsFixed(2),
        ),
        'memberRatingCount': metric.memberRatingCount,
        'topTags': metric.topTags,
      });
    }

    final prompt =
        '''
You are evaluating shared household/team task fairness for "Whose Turn".
Return ONLY valid JSON with no extra text.
Analyze task difficulty (totalEffort vs completedTasks), effortSharePercent vs expectedSharePercent, peerReviewAverage, memberRatingAverage, and topTags.
Detect potential rating bias (e.g., extreme 1-star or 5-star scores inconsistent with effort/tags).
All text fields ("summary", "alerts", "feedback") MUST be concise, constructive, and written in $responseLanguage.

Input data:
${jsonEncode({'totalCompletedTasks': baseline.totalCompletedTasks, 'totalEffort': baseline.totalEffort, 'baselineAlerts': baseline.alerts, 'members': anonymizedMembers})}

Required JSON schema:
{
  "groupBalanceScore": <int 0-100>,
  "summary": "<short $responseLanguage summary>",
  "alerts": ["<optional $responseLanguage alert>"],
  "memberScores": [
    {
      "id": "member_1",
      "satisfactionScore": <number 0-100>,
      "difficultyWeightedScore": <number 0-5>,
      "feedback": "<1-2 concise $responseLanguage sentences>"
    }
  ]
}
''';

    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$trimmedKey',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0.2,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _fallbackReport(
          baseline,
          'Deterministik Motor (Gemini HTTP ${response.statusCode})',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final rawText = _extractGeminiText(decoded);
      if (rawText == null || rawText.trim().isEmpty) {
        return _fallbackReport(baseline, 'Deterministik Motor (Yedek)');
      }

      final parsedJson = _parseJsonObject(rawText);
      if (parsedJson == null) {
        return _fallbackReport(baseline, 'Deterministik Motor (Yedek)');
      }

      final aiScoreByUid = <String, Map<String, dynamic>>{};
      final rawScores = parsedJson['memberScores'];
      if (rawScores is List) {
        for (final entry in rawScores) {
          if (entry is Map) {
            final alias = entry['id']?.toString() ?? '';
            final uid = aliasToUid[alias];
            if (uid != null) {
              aiScoreByUid[uid] = Map<String, dynamic>.from(entry);
            }
          }
        }
      }

      final mergedMetrics =
          baseline.memberMetrics.map((metric) {
            final ai = aiScoreByUid[metric.uid];
            if (ai == null) return metric;
            final aiSatisfaction = (ai['satisfactionScore'] as num?)
                ?.toDouble();
            final aiWeighted = (ai['difficultyWeightedScore'] as num?)
                ?.toDouble();
            final aiFeedback = ai['feedback']?.toString().trim();

            return MemberFairnessMetric(
              uid: metric.uid,
              displayName: metric.displayName,
              completedTasks: metric.completedTasks,
              totalEffort: metric.totalEffort,
              effortSharePercent: metric.effortSharePercent,
              expectedSharePercent: metric.expectedSharePercent,
              peerReviewAverage: metric.peerReviewAverage,
              peerReviewCount: metric.peerReviewCount,
              memberRatingAverage: metric.memberRatingAverage,
              memberRatingCount: metric.memberRatingCount,
              difficultyWeightedScore: aiWeighted != null
                  ? aiWeighted.clamp(0.0, 5.0)
                  : metric.difficultyWeightedScore,
              satisfactionScore: aiSatisfaction != null
                  ? aiSatisfaction.clamp(0.0, 100.0)
                  : metric.satisfactionScore,
              topTags: metric.topTags,
              feedback: (aiFeedback != null && aiFeedback.isNotEmpty)
                  ? aiFeedback
                  : metric.feedback,
            );
          }).toList()..sort(
            (a, b) => b.satisfactionScore.compareTo(a.satisfactionScore),
          );

      final aiBalance = (parsedJson['groupBalanceScore'] as num?)?.round();
      final aiSummary = parsedJson['summary']?.toString().trim();
      final rawAlerts = parsedJson['alerts'];
      final aiAlerts = rawAlerts is List
          ? rawAlerts
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
          : baseline.alerts;

      return FairnessReport(
        groupBalanceScore: aiBalance != null
            ? aiBalance.clamp(0, 100)
            : baseline.groupBalanceScore,
        totalEffort: baseline.totalEffort,
        totalCompletedTasks: baseline.totalCompletedTasks,
        sourceLabel: 'Gemini AI ($model)',
        summary: (aiSummary != null && aiSummary.isNotEmpty)
            ? aiSummary
            : baseline.summary,
        alerts: aiAlerts,
        memberMetrics: mergedMetrics,
        generatedAt: DateTime.now(),
      );
    } catch (_) {
      return _fallbackReport(baseline, 'Deterministik Motor (Yedek)');
    }
  }

  Future<int> suggestTaskDifficultyWithGemini({
    required String title,
    required String apiKey,
    String model = defaultModel,
  }) async {
    final fallback = suggestTaskEffort(title);
    final trimmedKey = apiKey.trim();
    final trimmedTitle = title.trim();
    if (trimmedKey.isEmpty || trimmedTitle.isEmpty) {
      return fallback;
    }

    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$trimmedKey',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {
                      'text':
                          'Classify the difficulty of this shared chore on a 1-5 integer scale (1=very easy like trash, 2=routine like dishes/laundry, 3=moderate, 4=focused cleaning like kitchen/bathroom, 5=heavy/deep clean). Return ONLY JSON {"effort": <1..5>}. Chore: "$trimmedTitle"',
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0.1,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return fallback;
      }

      final text = _extractGeminiText(
        jsonDecode(utf8.decode(response.bodyBytes)),
      );
      final json = text != null ? _parseJsonObject(text) : null;
      final effort = (json?['effort'] as num?)?.round();
      if (effort == null) return fallback;
      return effort.clamp(1, 5);
    } catch (_) {
      return fallback;
    }
  }

  FairnessReport _fallbackReport(FairnessReport baseline, String label) {
    return FairnessReport(
      groupBalanceScore: baseline.groupBalanceScore,
      totalEffort: baseline.totalEffort,
      totalCompletedTasks: baseline.totalCompletedTasks,
      sourceLabel: label,
      summary: baseline.summary,
      alerts: baseline.alerts,
      memberMetrics: baseline.memberMetrics,
      generatedAt: baseline.generatedAt,
    );
  }

  String? _extractGeminiText(Object? decoded) {
    if (decoded is! Map) return null;
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map) return null;
    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;
    final part = parts.first;
    if (part is! Map) return null;
    return part['text']?.toString();
  }

  Map<String, dynamic>? _parseJsonObject(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return null;
  }
}
