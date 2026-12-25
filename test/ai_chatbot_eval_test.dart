import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sira_kimde/ai_chatbot_service.dart';
import 'package:sira_kimde/ai_eval_runner.dart';
import 'package:sira_kimde/ai_recommendation_service.dart';

void main() {
  test('Track B 30-question evaluation set passes on Tool-Calling + RAG engine', () async {
    final now = DateTime(2026, 12, 22, 12, 0);
    final service = AiChatbotService();
    final summary = await runTrackBEvaluation(service: service, now: now);

    expect(summary.totalCount, 30);
    for (final r in summary.results) {
      if (!r.passed) {
        fail(
          'Eval #${r.evalCase.id} failed for "${r.evalCase.question}". '
          'Expected tool=${r.evalCase.expectedTool} (got ${r.reply.usedTools}), '
          'expected tokens=${r.evalCase.mustContain}, '
          'lengthOk=${r.lengthOk} (len=${r.reply.text.length}), '
          'got text="${r.reply.text}"',
        );
      }
    }
    expect(summary.passedCount, 30);
    expect(summary.passRate, 100.0);

    // Multi-turn follow-up test ("Peki ikinci sırada kim var?")
    final ctx = buildTrackBEvalContext(now);
    final followUp = await service.ask(
      question: 'Peki ikinci sırada kim var?',
      contextData: ctx,
      conversationHistory: const [
        ChatTurn(isUser: true, text: 'Fırın temizliği sıradaki kime düşmeli?'),
        ChatTurn(isUser: false, text: 'En adil aday: Zeynep'),
      ],
      now: now,
    );
    expect(followUp.usedTools, contains('suggest_next_assignee'));
    expect(followUp.text, contains('Sinan'));

    // Direct member completion check ("emre görevini yaptı mı")
    final memberCheck = await service.ask(
      question: 'emre görevini yaptı mı',
      contextData: ctx,
      now: now,
    );
    expect(memberCheck.usedTools, contains('get_member_profile_report'));
    expect(memberCheck.text, contains('Emre'));
    expect(memberCheck.text, contains('5 görevden 4 tanesini tamamladı'));
    expect(memberCheck.text, contains('Fırın temizliği'));
  });

  test('AiChatbotService executes Gemini functionCall loop with KVKK anonymization', () async {
    final now = DateTime(2026, 12, 22, 12, 0);
    final ctx = buildTrackBEvalContext(now);
    var callIndex = 0;
    String? firstRequestBody;

    final mockClient = MockClient((request) async {
      callIndex++;
      if (callIndex == 1) {
        firstRequestBody = request.body;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'role': 'model',
                  'parts': [
                    {
                      'functionCall': {
                        'name': 'get_workload_summary',
                        'args': <String, dynamic>{},
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'role': 'model',
                'parts': [
                  {
                    'text': 'En yüksek efor Member_1 üyesinde (12 efor).',
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = AiChatbotService(httpClient: mockClient);
    final reply = await service.ask(
      question: 'Emre en çok eforu mu harcadı?',
      contextData: ctx,
      apiKey: 'fake-test-key',
      now: now,
    );

    expect(firstRequestBody, isNotNull);
    expect(firstRequestBody, isNot(contains('Emre')));
    expect(firstRequestBody, contains('Member_1'));
    expect(reply.sourceLabel, 'Gemini Tool-Calling');
    expect(reply.usedTools, contains('get_workload_summary'));
    expect(reply.text, contains('Emre'));
  });

  test('AiRecommendationService ranks high-rated skill-matching teammates and projects first', () {
    final teammates = AiRecommendationService.rankTeammatesForProject(
      candidates: const [
        TeammateCandidate(
          name: 'LowRated',
          role: 'Geliştirici',
          skills: ['Flutter'],
          averageRating: 2.1,
          ratingCount: 5,
          completedTasks: 2,
        ),
        TeammateCandidate(
          name: 'TopMatch',
          role: 'Frontend Geliştirici',
          skills: ['Flutter', 'UI/UX'],
          averageRating: 4.9,
          ratingCount: 6,
          completedTasks: 8,
        ),
        TeammateCandidate(
          name: 'UnrelatedHigh',
          role: 'Aşçı',
          skills: ['Yemek'],
          averageRating: 5.0,
          ratingCount: 4,
          completedTasks: 3,
        ),
      ],
      neededSkills: const ['Flutter', 'UI/UX'],
    );

    expect(teammates.first.candidate.name, 'TopMatch');
    expect(teammates.first.matchPercent, greaterThan(teammates.last.matchPercent));

    final projects = AiRecommendationService.rankProjectsForUser(
      projects: const [
        ProjectCandidate(
          id: 'p1',
          name: 'Ev Temizliği',
          categoryLabel: 'Ev',
          lookingFor: ['Temizlik'],
          teamAverageRating: 4.0,
        ),
        ProjectCandidate(
          id: 'p2',
          name: 'Mobil AI Uygulaması',
          categoryLabel: 'Proje',
          lookingFor: ['Flutter', 'Firebase'],
          teamAverageRating: 4.9,
          memberCount: 4,
        ),
      ],
      userSkills: const ['Flutter', 'Firebase'],
    );

    expect(projects.first.project.id, 'p2');

    // Synonym matching ("Mobil" matches "Flutter") and on-leave deprioritization
    final withLeave = AiRecommendationService.rankTeammatesForProject(
      candidates: const [
        TeammateCandidate(
          name: 'OnLeaveStar',
          role: 'Frontend',
          skills: ['Flutter'],
          averageRating: 5.0,
          ratingCount: 10,
          isOnLeave: true,
        ),
        TeammateCandidate(
          name: 'ActiveDev',
          role: 'Geliştirici',
          skills: ['Flutter'],
          averageRating: 4.5,
          ratingCount: 3,
          isOnLeave: false,
        ),
      ],
      neededSkills: const ['Mobil'],
    );
    expect(withLeave.first.candidate.name, 'ActiveDev');
    expect(withLeave.last.reason, contains('İzinli'));
  });
}
