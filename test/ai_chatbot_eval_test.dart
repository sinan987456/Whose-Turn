import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sira_kimde/ai_chatbot_service.dart';
import 'package:sira_kimde/ai_recommendation_service.dart';

ChatbotContextData _sampleContext(DateTime now) {
  return ChatbotContextData(
    workspaceName: 'COMP205 Ekip 01',
    members: const [
      ChatbotMemberSnapshot(
        name: 'Emre',
        role: 'Frontend Geliştirici',
        skills: ['Flutter', 'Dart', 'Frontend'],
        completedTasks: 4,
        totalEffort: 12,
        performanceAverage: 4.9,
        performanceRatingCount: 5,
      ),
      ChatbotMemberSnapshot(
        name: 'Sinan',
        role: 'Backend Geliştirici',
        skills: ['Backend', 'API', 'Firebase'],
        completedTasks: 3,
        totalEffort: 7,
        performanceAverage: 4.5,
        performanceRatingCount: 4,
      ),
      ChatbotMemberSnapshot(
        name: 'Zeynep',
        role: 'UI/UX Tasarımcı',
        skills: ['UI/UX', 'Tasarım', 'Figma'],
        completedTasks: 1,
        totalEffort: 3,
        performanceAverage: 4.2,
        performanceRatingCount: 2,
      ),
    ],
    tasks: const [
      ChatbotTaskSnapshot(
        title: 'Fırın temizliği',
        currentAssignee: 'Emre',
        effortPoints: 4,
        category: 'Ev İşi',
      ),
      ChatbotTaskSnapshot(
        title: 'API dokümantasyonu',
        currentAssignee: 'Sinan',
        effortPoints: 4,
        category: 'Proje',
      ),
    ],
    history: [
      ChatbotHistorySnapshot(
        taskTitle: 'Mutfak temizliği',
        memberName: 'Emre',
        effortPoints: 4,
        completedAt: now.subtract(const Duration(hours: 3)),
        rating: 5,
        raterName: 'Ali',
        tags: const ['Tertemiz'],
      ),
      ChatbotHistorySnapshot(
        taskTitle: 'Bulaşıkları yıka',
        memberName: 'Sinan',
        effortPoints: 2,
        completedAt: now.subtract(const Duration(hours: 6)),
        rating: 5,
        raterName: 'Ali',
      ),
      ChatbotHistorySnapshot(
        taskTitle: 'Çöpü çıkar',
        memberName: 'Zeynep',
        effortPoints: 1,
        completedAt: now.subtract(const Duration(hours: 10)),
        rating: 5,
        raterName: 'Ali',
      ),
      ChatbotHistorySnapshot(
        taskTitle: 'Banyo temizliği',
        memberName: 'Emre',
        effortPoints: 4,
        completedAt: now.subtract(const Duration(hours: 30)),
        rating: null,
      ),
    ],
  );
}

void main() {
  test('Track B 20-question evaluation set passes on Tool-Calling + RAG engine', () async {
    final now = DateTime(2026, 12, 22, 12, 0);
    final ctx = _sampleContext(now);
    final service = AiChatbotService();

    final evalCases = <({
      String question,
      String expectedTool,
      List<String> mustContain,
    })>[
      (
        question: 'Bu hafta en çok eforu kim harcadı?',
        expectedTool: 'get_workload_summary',
        mustContain: ['Emre', '12'],
      ),
      (
        question: 'Ekipte en az yük kimde?',
        expectedTool: 'get_workload_summary',
        mustContain: ['Zeynep', '3'],
      ),
      (
        question: 'Grup denge skoru şu an kaç?',
        expectedTool: 'get_workload_summary',
        mustContain: ['%', '22'],
      ),
      (
        question: 'En yüksek performans puanı kimde?',
        expectedTool: 'get_workload_summary',
        mustContain: ['Emre', '4.9'],
      ),
      (
        question: 'Performans yıldız sıralaması nasıl?',
        expectedTool: 'get_workload_summary',
        mustContain: ['Emre', 'Sinan'],
      ),
      (
        question: 'Fırın temizliği sıradaki kime düşmeli?',
        expectedTool: 'suggest_next_assignee',
        mustContain: ['4/5', 'Zeynep'],
      ),
      (
        question: 'Çöpü çıkar görevi kaç efor?',
        expectedTool: 'suggest_next_assignee',
        mustContain: ['1/5'],
      ),
      (
        question: 'Veritabanı mimarisi görevi zor mu?',
        expectedTool: 'suggest_next_assignee',
        mustContain: ['5/5'],
      ),
      (
        question: 'Banyo temizliği kim yapmalı?',
        expectedTool: 'suggest_next_assignee',
        mustContain: ['4/5', 'Zeynep'],
      ),
      (
        question: 'Market alışverişi kaç efor ve kime önerilir?',
        expectedTool: 'suggest_next_assignee',
        mustContain: ['Zeynep'],
      ),
      (
        question: 'Flutter projesi için en uygun ekip arkadaşı kim?',
        expectedTool: 'recommend_teammates_for_project',
        mustContain: ['Emre'],
      ),
      (
        question: 'Backend ve API projesi için kimi eklemeliyim?',
        expectedTool: 'recommend_teammates_for_project',
        mustContain: ['Sinan'],
      ),
      (
        question: 'Tasarım ve UI/UX için en uygun kişi kim?',
        expectedTool: 'recommend_teammates_for_project',
        mustContain: ['Zeynep'],
      ),
      (
        question: 'Şüpheli sürekli 5 yıldız spam puanı var mı?',
        expectedTool: 'check_rating_bias',
        mustContain: ['Ali', '5★'],
      ),
      (
        question: '24 saat geçmesine rağmen puanlanmayan görev nasıl işlenir?',
        expectedTool: 'check_rating_bias',
        mustContain: ['24 saat', '4★'],
      ),
      (
        question: 'KVKK gizlilik kuralı nasıl çalışıyor?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['KVKK', 'Member_1'],
      ),
      (
        question: 'AI API çağrısında gerçek isimler gönderiliyor mu?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['anonim'],
      ),
      (
        question: '1-5 efor ölçeği nasıl belirlenir?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['1', '5'],
      ),
      (
        question: 'Ev görevleri zorluk rehberi nedir?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['Çöp', 'Fırın'],
      ),
      (
        question: 'Proje ve yazılım görevleri zorluk rehberi nedir?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['API', 'Mimari'],
      ),
      (
        question: "Emre'nin performans analizi nasıl?",
        expectedTool: 'get_member_profile_report',
        mustContain: ['Emre', '12', '4.9', 'Tertemiz'],
      ),
      (
        question: 'Bu haftanın adil görev planını çıkar',
        expectedTool: 'plan_weekly_schedule',
        mustContain: ['Fırın temizliği', 'Zeynep'],
      ),
      (
        question: 'Aktif görev kuyruğunda dengesizlik var mı?',
        expectedTool: 'analyze_task_queue',
        mustContain: ['2 görev', 'Fırın temizliği'],
      ),
      (
        question: 'Firestore güvenlik kuralları verilerimi nasıl koruyor?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['personal_workspace', 'grup'],
      ),
      (
        question: 'Kullanıcı ID ile ekibe kişi nasıl eklenir?',
        expectedTool: 'search_knowledge_and_history',
        mustContain: ['WT-XXXXXX'],
      ),
    ];

    expect(evalCases.length, 25);
    var passed = 0;

    for (final c in evalCases) {
      final reply = await service.ask(
        question: c.question,
        contextData: ctx,
        now: now,
      );
      final toolOk = reply.usedTools.contains(c.expectedTool);
      final textLower = reply.text.toLowerCase();
      final contentOk = c.mustContain.every(
        (token) => textLower.contains(token.toLowerCase()),
      );
      if (toolOk && contentOk) {
        passed++;
      } else {
        fail(
          'Eval failed for "${c.question}". '
          'Expected tool=${c.expectedTool} (got ${reply.usedTools}), '
          'expected tokens=${c.mustContain}, got text="${reply.text}"',
        );
      }
    }

    expect(passed, 25);

    // Multi-turn follow-up test ("Peki ikinci sırada kim var?")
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

    // Conversational greeting & direct task/member lookups stay short and targeted
    final greeting = await service.ask(question: 'Selam', contextData: ctx, now: now);
    expect(greeting.usedTools, isEmpty);
    expect(greeting.text.length, lessThan(140));

    final taskOwner = await service.ask(
      question: 'Fırın temizliği şu an kimde?',
      contextData: ctx,
      now: now,
    );
    expect(taskOwner.text, contains('Emre'));
    expect(taskOwner.text, contains('4/5'));
    expect(taskOwner.text.length, lessThan(140));

    final memberTasks = await service.ask(
      question: 'Sinan kaç görev yaptı?',
      contextData: ctx,
      now: now,
    );
    expect(memberTasks.text, contains('Sinan'));
    expect(memberTasks.text, contains('3'));
    expect(memberTasks.text.length, lessThan(140));
  });

  test('AiChatbotService executes Gemini functionCall loop with KVKK anonymization', () async {
    final now = DateTime(2026, 12, 22, 12, 0);
    final ctx = _sampleContext(now);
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
  });
}
