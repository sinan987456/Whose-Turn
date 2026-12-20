import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sira_kimde/fairness_service.dart';

void main() {
  group('FairnessService', () {
    test('computes group balance, difficulty-weighted score, and 24h fallback', () {
      final now = DateTime(2026, 12, 19, 12, 0);
      final service = FairnessService();

      final report = service.computeDeterministicReport(
        memberUids: const ['u1', 'u2'],
        memberNames: const {'u1': 'Sinan', 'u2': 'Emre'},
        memberProfiles: const {
          'u1': {'ratingTotal': 5, 'ratingCount': 1}, // 5.0★ profile
          'u2': {'ratingTotal': 8, 'ratingCount': 2}, // 4.0★ profile
        },
        historyItems: [
          {
            'memberUid': 'u1',
            'effortPoints': 5,
            'reviewTotal': 2,
            'reviewCount': 1, // 2.0★ task review -> triggers bias alert vs 5.0★
            'reviewTagCounts': {'Eksik': 1},
            'completedAt': now.subtract(const Duration(hours: 2)),
          },
          {
            'memberUid': 'u2',
            'effortPoints': 5,
            'reviewTotal': 0,
            'reviewCount': 0,
            // Over 24h without review -> Plan B default 4.0★
            'completedAt': now.subtract(const Duration(hours: 30)),
          },
        ],
        now: now,
      );

      expect(report.groupBalanceScore, 100);
      expect(report.totalEffort, 10);
      expect(report.totalCompletedTasks, 2);
      expect(report.alerts.length, greaterThanOrEqualTo(2));
      final emreMetric =
          report.memberMetrics.firstWhere((m) => m.uid == 'u2');
      expect(emreMetric.difficultyWeightedScore, closeTo(4.0, 0.01));
    });

    test('anonymizes names before Gemini call and parses structured JSON', () async {
      late String capturedBody;
      final mockClient = MockClient((request) async {
        capturedBody = request.body;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {
                      'text': jsonEncode({
                        'groupBalanceScore': 88,
                        'summary': 'Grup dengesi yüksek.',
                        'alerts': ['Uyarı yok.'],
                        'memberScores': [
                          {
                            'id': 'member_1',
                            'satisfactionScore': 92,
                            'difficultyWeightedScore': 4.7,
                            'feedback': 'Zorlu görevlerde çok istikrarlı.',
                          },
                        ],
                      }),
                    },
                  ],
                },
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = FairnessService(httpClient: mockClient);
      final report = await service.evaluateWithGemini(
        apiKey: 'test-key',
        memberUids: const ['secret-uid-1'],
        memberNames: const {'secret-uid-1': 'Gizli İsim'},
        memberProfiles: const {
          'secret-uid-1': {'ratingTotal': 5, 'ratingCount': 1},
        },
        historyItems: const [
          {'memberUid': 'secret-uid-1', 'effortPoints': 4},
        ],
      );

      // KVKK check: neither raw UID nor real display name was sent to Gemini.
      expect(capturedBody.contains('Gizli İsim'), isFalse);
      expect(capturedBody.contains('secret-uid-1'), isFalse);
      expect(capturedBody.contains('member_1'), isTrue);

      expect(report.groupBalanceScore, 88);
      expect(report.sourceLabel, contains('Gemini AI'));
      expect(report.memberMetrics.first.satisfactionScore, 92);
      expect(
        report.memberMetrics.first.feedback,
        'Zorlu görevlerde çok istikrarlı.',
      );
    });

    test('falls back to deterministic engine when Gemini API fails', () async {
      final mockClient = MockClient(
        (_) async => http.Response('server error', 500),
      );

      final service = FairnessService(httpClient: mockClient);
      final report = await service.evaluateWithGemini(
        apiKey: 'test-key',
        memberUids: const ['u1'],
        memberNames: const {'u1': 'Sinan'},
        memberProfiles: const {},
        historyItems: const [
          {'memberUid': 'u1', 'effortPoints': 3},
        ],
      );

      expect(report.sourceLabel, contains('Deterministik Motor'));
      expect(report.memberMetrics.length, 1);
    });

    test('flags suspicious constant 5-star or 1-star rating spam per rater', () {
      final service = FairnessService();
      final report = service.computeDeterministicReport(
        memberUids: const ['u1', 'u2'],
        memberNames: const {'u1': 'Sinan', 'u2': 'Emre'},
        memberProfiles: const {},
        historyItems: const [
          {
            'memberUid': 'u1',
            'effortPoints': 2,
            'reviewTotal': 5,
            'reviewCount': 1,
            'reviewerRatings': {'u2': 5},
          },
          {
            'memberUid': 'u1',
            'effortPoints': 3,
            'reviewTotal': 5,
            'reviewCount': 1,
            'reviewerRatings': {'u2': 5},
          },
          {
            'memberUid': 'u1',
            'effortPoints': 4,
            'reviewTotal': 5,
            'reviewCount': 1,
            'reviewerRatings': {'u2': 5},
          },
        ],
      );

      expect(
        report.alerts.any((a) => a.contains('Emre') && a.contains('5★')),
        isTrue,
      );
    });
  });
}
