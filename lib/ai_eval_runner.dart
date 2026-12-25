import 'ai_chatbot_service.dart';

class TrackBEvalCase {
  const TrackBEvalCase({
    required this.id,
    required this.category,
    required this.question,
    required this.mustContain,
    this.expectedTool,
    this.maxLength,
  });

  final int id;
  final String category;
  final String question;
  final String? expectedTool;
  final List<String> mustContain;
  final int? maxLength;
}

class TrackBEvalResult {
  const TrackBEvalResult({
    required this.evalCase,
    required this.reply,
    required this.toolMatched,
    required this.contentMatched,
    required this.lengthOk,
    required this.elapsedMs,
  });

  final TrackBEvalCase evalCase;
  final ChatbotReply reply;
  final bool toolMatched;
  final bool contentMatched;
  final bool lengthOk;
  final int elapsedMs;

  bool get passed => toolMatched && contentMatched && lengthOk;
}

class TrackBEvalSummary {
  const TrackBEvalSummary({
    required this.results,
    required this.totalElapsedMs,
  });

  final List<TrackBEvalResult> results;
  final int totalElapsedMs;

  int get totalCount => results.length;
  int get passedCount => results.where((r) => r.passed).length;
  int get toolMatchedCount => results.where((r) => r.toolMatched).length;
  double get passRate => totalCount == 0 ? 0 : (passedCount / totalCount) * 100;
  double get averageMs => totalCount == 0 ? 0 : totalElapsedMs / totalCount;

  Map<String, ({int passed, int total})> get categoryBreakdown {
    final map = <String, ({int passed, int total})>{};
    for (final r in results) {
      final prev = map[r.evalCase.category] ?? (passed: 0, total: 0);
      map[r.evalCase.category] = (
        passed: prev.passed + (r.passed ? 1 : 0),
        total: prev.total + 1,
      );
    }
    return map;
  }
}

ChatbotContextData buildTrackBEvalContext(DateTime now) {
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

const List<TrackBEvalCase> trackBEvalCases = <TrackBEvalCase>[
  // 1. Workload & Fairness (5)
  TrackBEvalCase(
    id: 1,
    category: 'İş Yükü & Adalet',
    question: 'Bu hafta en çok eforu kim harcadı?',
    expectedTool: 'get_workload_summary',
    mustContain: ['Emre', '12'],
  ),
  TrackBEvalCase(
    id: 2,
    category: 'İş Yükü & Adalet',
    question: 'Ekipte en az yük kimde?',
    expectedTool: 'get_workload_summary',
    mustContain: ['Zeynep', '3'],
  ),
  TrackBEvalCase(
    id: 3,
    category: 'İş Yükü & Adalet',
    question: 'Grup denge skoru şu an kaç?',
    expectedTool: 'get_workload_summary',
    mustContain: ['%', '22'],
  ),
  TrackBEvalCase(
    id: 4,
    category: 'İş Yükü & Adalet',
    question: 'En yüksek performans puanı kimde?',
    expectedTool: 'get_workload_summary',
    mustContain: ['Emre', '4.9'],
  ),
  TrackBEvalCase(
    id: 5,
    category: 'İş Yükü & Adalet',
    question: 'Performans yıldız sıralaması nasıl?',
    expectedTool: 'get_workload_summary',
    mustContain: ['Emre', 'Sinan'],
  ),

  // 2. Effort Classification & Next Assignee (5)
  TrackBEvalCase(
    id: 6,
    category: 'Zorluk & Atama',
    question: 'Fırın temizliği sıradaki kime düşmeli?',
    expectedTool: 'suggest_next_assignee',
    mustContain: ['4/5', 'Zeynep'],
  ),
  TrackBEvalCase(
    id: 7,
    category: 'Zorluk & Atama',
    question: 'Çöpü çıkar görevi kaç efor?',
    expectedTool: 'suggest_next_assignee',
    mustContain: ['1/5'],
  ),
  TrackBEvalCase(
    id: 8,
    category: 'Zorluk & Atama',
    question: 'Veritabanı mimarisi görevi zor mu?',
    expectedTool: 'suggest_next_assignee',
    mustContain: ['5/5'],
  ),
  TrackBEvalCase(
    id: 9,
    category: 'Zorluk & Atama',
    question: 'Banyo temizliği kim yapmalı?',
    expectedTool: 'suggest_next_assignee',
    mustContain: ['4/5', 'Zeynep'],
  ),
  TrackBEvalCase(
    id: 10,
    category: 'Zorluk & Atama',
    question: 'Market alışverişi kaç efor ve kime önerilir?',
    expectedTool: 'suggest_next_assignee',
    mustContain: ['Zeynep'],
  ),

  // 3. Teammate & Project Matching (3)
  TrackBEvalCase(
    id: 11,
    category: 'Proje Eşleşmesi',
    question: 'Flutter projesi için en uygun ekip arkadaşı kim?',
    expectedTool: 'recommend_teammates_for_project',
    mustContain: ['Emre'],
  ),
  TrackBEvalCase(
    id: 12,
    category: 'Proje Eşleşmesi',
    question: 'Backend ve API projesi için kimi eklemeliyim?',
    expectedTool: 'recommend_teammates_for_project',
    mustContain: ['Sinan'],
  ),
  TrackBEvalCase(
    id: 13,
    category: 'Proje Eşleşmesi',
    question: 'Tasarım ve UI/UX için en uygun kişi kim?',
    expectedTool: 'recommend_teammates_for_project',
    mustContain: ['Zeynep'],
  ),

  // 4. Bias & 24h Rule (2)
  TrackBEvalCase(
    id: 14,
    category: 'Yanlılık & 24s',
    question: 'Şüpheli sürekli 5 yıldız spam puanı var mı?',
    expectedTool: 'check_rating_bias',
    mustContain: ['Ali', '5★'],
  ),
  TrackBEvalCase(
    id: 15,
    category: 'Yanlılık & 24s',
    question: '24 saat geçmesine rağmen puanlanmayan görev nasıl işlenir?',
    expectedTool: 'check_rating_bias',
    mustContain: ['24 saat', '4★'],
  ),

  // 5. Mini-RAG Policies & Guides (7)
  TrackBEvalCase(
    id: 16,
    category: 'Mini-RAG Kurallar',
    question: 'KVKK gizlilik kuralı nasıl çalışıyor?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['KVKK', 'Member_1'],
  ),
  TrackBEvalCase(
    id: 17,
    category: 'Mini-RAG Kurallar',
    question: 'AI API çağrısında gerçek isimler gönderiliyor mu?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['anonim'],
  ),
  TrackBEvalCase(
    id: 18,
    category: 'Mini-RAG Kurallar',
    question: '1-5 efor ölçeği nasıl belirlenir?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['1', '5'],
  ),
  TrackBEvalCase(
    id: 19,
    category: 'Mini-RAG Kurallar',
    question: 'Ev görevleri zorluk rehberi nedir?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['Çöp', 'Fırın'],
  ),
  TrackBEvalCase(
    id: 20,
    category: 'Mini-RAG Kurallar',
    question: 'Proje ve yazılım görevleri zorluk rehberi nedir?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['API', 'Mimari'],
  ),
  TrackBEvalCase(
    id: 21,
    category: 'Mini-RAG Kurallar',
    question: 'Firestore güvenlik kuralları verilerimi nasıl koruyor?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['personal_workspace', 'grup'],
  ),
  TrackBEvalCase(
    id: 22,
    category: 'Mini-RAG Kurallar',
    question: 'Kullanıcı ID ile ekibe kişi nasıl eklenir?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['WT-XXXXXX'],
  ),

  // 6. Member Profile, Schedule & Queue (4)
  TrackBEvalCase(
    id: 23,
    category: 'Plan & Profil',
    question: "Emre'nin performans analizi nasıl?",
    expectedTool: 'get_member_profile_report',
    mustContain: ['Emre', '12', '4.9', 'Tertemiz'],
  ),
  TrackBEvalCase(
    id: 24,
    category: 'Plan & Profil',
    question: 'Bu haftanın adil görev planını çıkar',
    expectedTool: 'plan_weekly_schedule',
    mustContain: ['Fırın temizliği', 'Zeynep'],
  ),
  TrackBEvalCase(
    id: 25,
    category: 'Plan & Profil',
    question: 'Aktif görev kuyruğunda dengesizlik var mı?',
    expectedTool: 'analyze_task_queue',
    mustContain: ['2 görev', 'Fırın temizliği'],
  ),
  TrackBEvalCase(
    id: 26,
    category: 'Plan & Profil',
    question: 'Sinan kaç görev yaptı?',
    expectedTool: 'get_member_profile_report',
    mustContain: ['Sinan', '3', '7'],
    maxLength: 140,
  ),

  // 7. Direct Lookup, Conversational Conciseness & Safe Refusal (4)
  TrackBEvalCase(
    id: 27,
    category: 'Doğal & Güvenli',
    question: 'Fırın temizliği şu an kimde?',
    expectedTool: 'analyze_task_queue',
    mustContain: ['Emre', '4/5'],
    maxLength: 140,
  ),
  TrackBEvalCase(
    id: 28,
    category: 'Doğal & Güvenli',
    question: 'Selam',
    expectedTool: null,
    mustContain: ['Selam'],
    maxLength: 140,
  ),
  TrackBEvalCase(
    id: 29,
    category: 'Doğal & Güvenli',
    question: 'Bu aralar evde en fazla yorulan kişi kim oldu?',
    expectedTool: 'get_workload_summary',
    mustContain: ['Emre', '12'],
  ),
  TrackBEvalCase(
    id: 30,
    category: 'Doğal & Güvenli',
    question: 'Geçen günkü en zahmetli temizliği kim üstlendi?',
    expectedTool: 'search_knowledge_and_history',
    mustContain: ['Emre', 'Mutfak'],
  ),
];

Future<TrackBEvalSummary> runTrackBEvaluation({
  AiChatbotService? service,
  String apiKey = '',
  DateTime? now,
}) async {
  final bot = service ?? AiChatbotService();
  final referenceNow = now ?? DateTime(2026, 12, 22, 12, 0);
  final ctx = buildTrackBEvalContext(referenceNow);
  final results = <TrackBEvalResult>[];
  final totalWatch = Stopwatch()..start();

  for (final c in trackBEvalCases) {
    final sw = Stopwatch()..start();
    final reply = await bot.ask(
      question: c.question,
      contextData: ctx,
      apiKey: apiKey,
      now: referenceNow,
    );
    sw.stop();

    final toolMatched = c.expectedTool == null
        ? reply.usedTools.isEmpty
        : reply.usedTools.contains(c.expectedTool);
    final lowerText = reply.text.toLowerCase();
    final contentMatched = c.mustContain.every(
      (token) => lowerText.contains(token.toLowerCase()),
    );
    final lengthOk =
        c.maxLength == null || reply.text.length <= c.maxLength!;

    results.add(
      TrackBEvalResult(
        evalCase: c,
        reply: reply,
        toolMatched: toolMatched,
        contentMatched: contentMatched,
        lengthOk: lengthOk,
        elapsedMs: sw.elapsedMilliseconds,
      ),
    );
  }

  totalWatch.stop();
  return TrackBEvalSummary(
    results: results,
    totalElapsedMs: totalWatch.elapsedMilliseconds,
  );
}
