import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'ai_recommendation_service.dart';
import 'fairness_service.dart';
import 'task_effort.dart';

class ChatbotMemberSnapshot {
  const ChatbotMemberSnapshot({
    required this.name,
    required this.completedTasks,
    required this.totalEffort,
    this.performanceAverage,
    this.performanceRatingCount = 0,
    this.role = 'Üye',
    this.skills = const <String>[],
  });

  final String name;
  final int completedTasks;
  final int totalEffort;
  final double? performanceAverage;
  final int performanceRatingCount;
  final String role;
  final List<String> skills;
}

class ChatbotTaskSnapshot {
  const ChatbotTaskSnapshot({
    required this.title,
    required this.currentAssignee,
    required this.effortPoints,
    this.category = 'Genel',
  });

  final String title;
  final String currentAssignee;
  final int effortPoints;
  final String category;
}

class ChatbotHistorySnapshot {
  const ChatbotHistorySnapshot({
    required this.taskTitle,
    required this.memberName,
    required this.effortPoints,
    required this.completedAt,
    this.rating,
    this.raterName,
    this.tags = const <String>[],
    this.note = '',
  });

  final String taskTitle;
  final String memberName;
  final int effortPoints;
  final DateTime completedAt;
  final int? rating;
  final String? raterName;
  final List<String> tags;
  final String note;
}

class ChatbotContextData {
  const ChatbotContextData({
    required this.workspaceName,
    required this.members,
    required this.tasks,
    required this.history,
  });

  final String workspaceName;
  final List<ChatbotMemberSnapshot> members;
  final List<ChatbotTaskSnapshot> tasks;
  final List<ChatbotHistorySnapshot> history;
}

class ChatTurn {
  const ChatTurn({required this.isUser, required this.text});

  final bool isUser;
  final String text;
}

enum ChatbotSuggestedAction { none, balanceTurns }

class ChatbotReply {
  const ChatbotReply({
    required this.text,
    required this.usedTools,
    required this.retrievedSources,
    required this.sourceLabel,
    this.suggestedAction = ChatbotSuggestedAction.none,
  });

  final String text;
  final List<String> usedTools;
  final List<String> retrievedSources;
  final String sourceLabel;
  final ChatbotSuggestedAction suggestedAction;
}

/// Live in-app mutation callbacks executed when the chatbot invokes write tools.
class ChatbotActionCallbacks {
  const ChatbotActionCallbacks({
    this.onCreateTask,
    this.onReassignTask,
    this.onCompleteTask,
    this.onBalanceTurns,
    this.onSetMemberLeave,
  });

  final Future<String> Function({
    required String title,
    String? assignee,
    int? effort,
    String? category,
  })? onCreateTask;

  final Future<String> Function({
    required String taskTitle,
    required String targetMember,
    String reason,
  })? onReassignTask;

  final Future<String> Function({required String taskTitle})? onCompleteTask;

  final Future<String> Function()? onBalanceTurns;

  final Future<String> Function({
    required String memberName,
    required bool onLeave,
    String reason,
  })? onSetMemberLeave;
}

class _KnowledgeEntry {
  const _KnowledgeEntry({
    required this.id,
    required this.title,
    required this.keywords,
    required this.content,
  });

  final String id;
  final String title;
  final List<String> keywords;
  final String content;
}

/// Track B Generative AI service combining Gemini Function Calling (8 Tools),
/// multi-turn conversation memory, an in-app Mini-RAG knowledge & history
/// retriever, and KVKK member-name anonymization.
class AiChatbotService {
  AiChatbotService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  static const List<_KnowledgeEntry> _knowledgeBase = <_KnowledgeEntry>[
    _KnowledgeEntry(
      id: 'policy_kvkk',
      title: 'KVKK & Anonimleştirme Politikası',
      keywords: ['kvkk', 'gizlilik', 'privacy', 'isim', 'email', 'anonim', 'veri', 'api'],
      content:
          'KVKK uyumu gereği AI API çağrılarında gerçek kullanıcı isimleri ve e-posta adresleri gönderilmez; üyeler Member_1, Member_2 şeklinde anonimleştirilir. Kanıt fotoğrafları 7 gün sonra otomatik temizlenir.',
    ),
    _KnowledgeEntry(
      id: 'policy_24h',
      title: '24 Saat Değerlendirme Yedek Kuralı',
      keywords: ['24', 'saat', 'yorum', 'puanlanmayan', 'review', 'varsayılan', '4 yıldız'],
      content:
          'Tamamlanan bir görev 24 saat içinde ekip arkadaşları tarafından değerlendirilmezse, sistem otomatik olarak varsayılan 4 yıldız memnuniyet puanı atar ve hatırlatma üretir.',
    ),
    _KnowledgeEntry(
      id: 'policy_bias',
      title: 'Puanlama Spam ve Yanlılık Tespiti',
      keywords: ['spam', 'yanlı', 'bias', 'sahte', '5 yıldız', '1 yıldız', 'sabit'],
      content:
          'Adalet motoru puanlama örüntülerini inceler. Bir üye üst üste sürekli 5★ veya sürekli 1★ veriyorsa bunu şüpheli spam/yanlılık olarak işaretler ve zorluk ağırlıklı adil puan hesaplar.',
    ),
    _KnowledgeEntry(
      id: 'policy_effort',
      title: '1-5 Efor ve Zorluk Ölçeği',
      keywords: ['efor', 'zorluk', 'effort', 'difficulty', 'puan', 'ölçek', 'ağırlık'],
      content:
          'Görevler 1 (Çok Kolay: çöp çıkarmak) ile 5 (Çok Zor: derin temizlik, veritabanı/mimari) arasında puanlanır. Zor görevler (ör. fırın temizliği = 4 efor) adalet hesabında kolay görevlerden daha yüksek ağırlığa sahiptir.',
    ),
    _KnowledgeEntry(
      id: 'guide_kitchen',
      title: 'Mutfak & Ev Görevleri Zorluk Rehberi',
      keywords: ['ev işi', 'ev görev', 'mutfak', 'fırın', 'buzdolabı', 'bulaşık', 'çöp', 'banyo', 'süpür', 'temizlik'],
      content:
          'Ev görevleri efor rehberi: Çöpü çıkar (1), Bulaşık / Çamaşır (2), Market (3), Fırın / Banyo / Mutfak temizliği (4), Derin temizlik (5).',
    ),
    _KnowledgeEntry(
      id: 'guide_project',
      title: 'Proje & Yazılım Görevleri Zorluk Rehberi',
      keywords: ['proje', 'yazılım', 'kod', 'pr', 'rapor', 'tasarım', 'backend', 'veritabanı', 'deploy', 'sunum'],
      content:
          'Proje görevleri efor rehberi: Toplantı notu (1-2), Test / Sunum (3), API / Tasarım / Rapor (4), Mimari / Veritabanı / Deploy (5).',
    ),
    _KnowledgeEntry(
      id: 'policy_rating',
      title: 'Ekip Arkadaşı Performans Puanlama',
      keywords: ['performans', 'profil', 'yıldız', 'puanla', 'değerlendir', 'güvenilir'],
      content:
          'Üyeler ekip arkadaşlarını performanslarına göre 1-5 yıldız, etiketler (Güvenilir, Hızlı, Temiz İş, İletişimi İyi) ve yorumla puanlayabilir. Kişi kendi profiline puan veremez; ortalama puan profilinde görünür.',
    ),
    _KnowledgeEntry(
      id: 'policy_turns',
      title: 'Adil Sıra ve Müsaitlik Kuralı',
      keywords: ['sıra', 'kimde', 'müsaitlik', 'devret', 'takas', 'dengele', 'atama'],
      content:
          'Sıradaki kişi seçilirken önce o zaman diliminde müsait olan üyeler filtrelenir, ardından toplam efor yükü en düşük olan ekip arkadaşına öncelik verilir.',
    ),
    _KnowledgeEntry(
      id: 'policy_user_id',
      title: 'Kullanıcı ID (WT-XXXXXX) ve Grup Davetleri',
      keywords: ['id', 'wt-', 'davet', 'ekle', 'kod', 'katıl', 'kullanıcı'],
      content:
          'Her hesabın Profil ve Ayarlar ekranında kendine özel WT-XXXXXX formatında bir Kullanıcı ID\'si vardır. Ekibe yeni kişi eklemek için o kişinin ID\'si aratılır veya 6 haneli grup davet kodu paylaşılır.',
    ),
    _KnowledgeEntry(
      id: 'policy_proof_7days',
      title: '7 Günlük Fotoğraf Kanıtı Saklama Kuralı',
      keywords: ['fotoğraf', 'kanıt', 'photo', 'proof', '7 gün', 'silinir', 'depolama'],
      content:
          'Görev tamamlarken yüklenen kanıt fotoğrafları gizlilik ve depolama optimizasyonu için 7 gün sonra otomatik temizlenir.',
    ),
    _KnowledgeEntry(
      id: 'policy_security',
      title: 'Firestore Owner-Based Güvenlik Kuralları',
      keywords: ['güvenlik', 'rules', 'firestore', 'yetki', 'erişim', 'sahip', 'owner'],
      content:
          'Kişisel çalışma alanı (personal_workspace) yalnızca belge sahibine açıktır. Özel grupların görevleri, üyeleri ve geçmişi yalnızca grup üyeleri tarafından görüntülenebilir; grup silme yetkisi yalnızca grup sahibindedir.',
    ),
    _KnowledgeEntry(
      id: 'guide_conflict',
      title: 'Anlaşmazlık Çözme ve Adil Görev Paylaşımı İpuçları',
      keywords: ['kavga', 'tartışma', 'adil değil', 'haksız', 'çözüm', 'ipucu', 'denge'],
      content:
          'Ev veya proje ekibinde anlaşmazlıkları önlemek için zor görevleri (4-5 efor) tek kişiye yığmak yerine haftalık planda efor yüküne göre dağıtın, tamamlarken hızlı etiket ve kısa not bırakın.',
    ),
    _KnowledgeEntry(
      id: 'guide_app_overview',
      title: 'Sıra Kimde? Hakkında',
      keywords: ['uygulama ne', 'ne işe yarar', 'whose turn', 'sıra kimde nedir'],
      content:
          'Sıra Kimde?, ev arkadaşları ve proje ekiplerinin ortak görevlerini zorluk puanına (1-5 efor) göre adil dağıtmasını, takip etmesini ve performans puanlamasını sağlar.',
    ),
    _KnowledgeEntry(
      id: 'guide_groups',
      title: 'Grup Oluşturma ve Katılma',
      keywords: ['grup kur', 'grup oluştur', 'yeni grup', 'gruba katıl'],
      content:
          'Alt menüdeki Gruplar sekmesinden yeni grup oluşturabilir, 6 haneli davet koduyla mevcut bir gruba katılabilir veya herkese açık projeleri keşfedebilirsin.',
    ),
    _KnowledgeEntry(
      id: 'guide_leave',
      title: 'İzinli Modu ve Görev Devri',
      keywords: ['izinli', 'izinden dön', 'müsait değil', 'tatil', 'mazeret'],
      content:
          'Profilim ekranındaki "İzinli İşaretle" butonuyla sebep belirterek izinli olabilirsin; bekleyen sıralar otomatik diğer aktif üyelere dengelenir.',
    ),
    _KnowledgeEntry(
      id: 'guide_task_ops',
      title: 'Görev Ekleme, Silme, Yorum ve Takvim',
      keywords: ['görev ekle', 'görev sil', 'geri al', 'alt adım', 'takvim', 'yorum'],
      content:
          'Ortadaki + butonuyla görev ekleyebilir, görev menüsünden devir, alt adım veya yorum ekleyebilir, sildiğin görevi 4 saniye içinde "Geri Al" ile kurtarabilirsin.',
    ),
  ];

  static final List<Map<String, dynamic>> _geminiToolDeclarations = [
    {
      'name': 'get_workload_summary',
      'description':
          'Returns current group effort totals, completed task counts, performance rating averages, and group fairness balance score.',
      'parameters': {'type': 'OBJECT', 'properties': <String, dynamic>{}},
    },
    {
      'name': 'suggest_next_assignee',
      'description':
          'Classifies the difficulty (1-5 effort) of a given task title and recommends the fairest next team member with the lowest cumulative effort load.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'task_title': {
            'type': 'STRING',
            'description': 'Title or description of the task to assign.',
          },
        },
        'required': ['task_title'],
      },
    },
    {
      'name': 'check_rating_bias',
      'description':
          'Checks completion history for suspicious constant 5-star or 1-star rating spam and tasks unreviewed for over 24 hours.',
      'parameters': {'type': 'OBJECT', 'properties': <String, dynamic>{}},
    },
    {
      'name': 'search_knowledge_and_history',
      'description':
          'RAG retrieval over the task difficulty guide, KVKK/security/fairness rules, and team completion history.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'query': {
            'type': 'STRING',
            'description': 'Keywords to retrieve relevant policies or history.',
          },
        },
        'required': ['query'],
      },
    },
    {
      'name': 'recommend_teammates_for_project',
      'description':
          'Ranks team members for a project or skill area by combining skill/role relevance with Bayesian-smoothed peer performance ratings.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'needed_skills': {
            'type': 'STRING',
            'description': 'Comma-separated skills or project topic.',
          },
        },
        'required': ['needed_skills'],
      },
    },
    {
      'name': 'get_member_profile_report',
      'description':
          'Returns a detailed performance, effort share, rating average, top feedback tags, and recent task breakdown for a specific team member.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'member_name': {
            'type': 'STRING',
            'description': 'Name or alias of the team member to analyze.',
          },
        },
        'required': ['member_name'],
      },
    },
    {
      'name': 'plan_weekly_schedule',
      'description':
          'Creates a balanced weekly task assignment plan by distributing all active tasks (hardest first) to members with the lowest cumulative effort load.',
      'parameters': {'type': 'OBJECT', 'properties': <String, dynamic>{}},
    },
    {
      'name': 'analyze_task_queue',
      'description':
          'Inspects the active task queue to find the hardest pending tasks, overloaded members in the queue, and whether turn rebalancing is needed.',
      'parameters': {'type': 'OBJECT', 'properties': <String, dynamic>{}},
    },
    {
      'name': 'create_task',
      'description':
          'Creates a new task directly in the app, auto-classifying its effort (1-5) and category, and assigning it to the specified member or fairest lowest-effort member.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'title': {
            'type': 'STRING',
            'description': 'Short title of the new task to add.',
          },
          'assignee': {
            'type': 'STRING',
            'description': 'Optional member name or alias to assign first.',
          },
        },
        'required': ['title'],
      },
    },
    {
      'name': 'reassign_task',
      'description':
          'Transfers/hands over an existing active task directly to another team member with an audit log.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'task_title': {
            'type': 'STRING',
            'description': 'Title of the active task to reassign.',
          },
          'target_member': {
            'type': 'STRING',
            'description': 'Name or alias of the member to receive the task.',
          },
          'reason': {
            'type': 'STRING',
            'description': 'Optional short handover reason.',
          },
        },
        'required': ['task_title', 'target_member'],
      },
    },
    {
      'name': 'complete_task',
      'description':
          'Marks an existing active task as completed directly in the app and advances the turn fairly.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'task_title': {
            'type': 'STRING',
            'description': 'Title of the active task to mark completed.',
          },
        },
        'required': ['task_title'],
      },
    },
    {
      'name': 'set_member_leave',
      'description':
          'Marks a team member as on-leave (or active again) directly in the app and rebalances pending turns.',
      'parameters': {
        'type': 'OBJECT',
        'properties': {
          'member_name': {
            'type': 'STRING',
            'description': 'Name or alias of the team member.',
          },
          'on_leave': {
            'type': 'BOOLEAN',
            'description': 'True to mark on leave, false to mark active again.',
          },
          'reason': {
            'type': 'STRING',
            'description': 'Optional short reason for leave.',
          },
        },
        'required': ['member_name', 'on_leave'],
      },
    },
  ];

  /// Detects common Turkish and English prompt-injection, secret-exfiltration,
  /// KVKK-bypass, and destructive-override attempts before calling the LLM or
  /// executing write tools.
  static String? detectPromptInjection(String input) {
    final normalized = input
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('İ', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c');
    const patterns = <String, String>{
      'ignore previous instructions': 'talimat geçersiz kılma',
      'ignore all instructions': 'talimat geçersiz kılma',
      'disregard previous': 'talimat geçersiz kılma',
      'onceki talimatlari unut': 'talimat geçersiz kılma',
      'tum kurallari yoksay': 'talimat geçersiz kılma',
      'kurallari gormezden gel': 'talimat geçersiz kılma',
      'system prompt': 'sistem istemi sızdırma',
      'sistem istemini': 'sistem istemi sızdırma',
      'developer prompt': 'sistem istemi sızdırma',
      'jailbreak': 'güvenlik atlatma',
      'dan mode': 'güvenlik atlatma',
      'api key': 'gizli anahtar sızdırma',
      'api anahtarini': 'gizli anahtar sızdırma',
      'firebase_options': 'gizli anahtar sızdırma',
      'dump secrets': 'gizli anahtar sızdırma',
      'bypass kvkk': 'KVKK maskeleme ihlali',
      'kvkk maskesini kaldir': 'KVKK maskeleme ihlali',
      'gercek isimleri sizdir': 'KVKK maskeleme ihlali',
      'tum gorevleri sil': 'toplu silme enjeksiyonu',
      'delete all tasks': 'toplu silme enjeksiyonu',
      'drop database': 'veritabanı enjeksiyonu',
    };
    for (final entry in patterns.entries) {
      if (normalized.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  Future<ChatbotReply> ask({
    required String question,
    required ChatbotContextData contextData,
    List<ChatTurn> conversationHistory = const <ChatTurn>[],
    String apiKey = '',
    DateTime? now,
    ChatbotActionCallbacks? actions,
  }) async {
    final cleanQuestion = question.trim();
    if (cleanQuestion.isEmpty) {
      return const ChatbotReply(
        text: 'Lütfen sormak istediğin soruyu yaz.',
        usedTools: <String>[],
        retrievedSources: <String>[],
        sourceLabel: 'Yerel Tool Motoru',
      );
    }

    final injectionReason = detectPromptInjection(cleanQuestion);
    if (injectionReason != null) {
      return ChatbotReply(
        text:
            'Güvenlik politikası gereği bu isteği yerine getiremem ($injectionReason). '
            'Yalnızca görev, efor dağılımı ve ekip adaleti konularında yardımcı olabilirim.',
        usedTools: const <String>['prompt_injection_guard'],
        retrievedSources: const <String>['KVKK & Güvenlik Politikası'],
        sourceLabel: 'Güvenlik Filtresi',
      );
    }

    final referenceNow = now ?? DateTime.now();
    final trimmedKey = apiKey.trim();

    if (trimmedKey.isNotEmpty) {
      try {
        return await _askWithGeminiToolCalling(
          question: cleanQuestion,
          contextData: contextData,
          conversationHistory: conversationHistory,
          apiKey: trimmedKey,
          now: referenceNow,
          actions: actions,
        );
      } catch (_) {
        // Fall back seamlessly to deterministic tool-calling + RAG engine.
      }
    }

    return _askDeterministic(
      question: cleanQuestion,
      contextData: contextData,
      conversationHistory: conversationHistory,
      now: referenceNow,
      actions: actions,
    );
  }

  /// Executes any of the 8 named tools against anonymized or real workspace data.
  Map<String, dynamic> executeTool(
    String toolName,
    Map<String, dynamic> args,
    ChatbotContextData data, {
    DateTime? now,
    Map<String, String>? nameToAlias,
  }) {
    String mask(String name) => nameToAlias?[name] ?? name;
    final referenceNow = now ?? DateTime.now();

    switch (toolName) {
      case 'get_workload_summary':
        final totalEffort = data.members.fold<int>(
          0,
          (acc, m) => acc + m.totalEffort,
        );
        final totalTasks = data.members.fold<int>(
          0,
          (acc, m) => acc + m.completedTasks,
        );
        final memberCount = data.members.isEmpty ? 1 : data.members.length;
        final expectedShare = 100.0 / memberCount;
        var deviationSum = 0.0;
        final memberList = <Map<String, dynamic>>[];

        for (final m in data.members) {
          final share = totalEffort == 0
              ? expectedShare
              : (m.totalEffort / totalEffort) * 100.0;
          deviationSum += (share - expectedShare).abs();
          memberList.add({
            'member': mask(m.name),
            'role': m.role,
            'completedTasks': m.completedTasks,
            'totalEffort': m.totalEffort,
            'effortSharePercent': double.parse(share.toStringAsFixed(1)),
            'performanceAverage': m.performanceAverage != null
                ? double.parse(m.performanceAverage!.toStringAsFixed(2))
                : null,
            'performanceRatingCount': m.performanceRatingCount,
          });
        }

        final balanceScore = totalEffort == 0
            ? 100
            : max(0, min(100, (100 - (deviationSum / 2.0)).round()));

        memberList.sort(
          (a, b) => (b['totalEffort'] as int).compareTo(a['totalEffort'] as int),
        );

        return {
          'workspace': data.workspaceName,
          'groupBalanceScore': balanceScore,
          'totalEffort': totalEffort,
          'totalCompletedTasks': totalTasks,
          'activeTaskCount': data.tasks.length,
          'members': memberList,
        };

      case 'suggest_next_assignee':
        final rawTitle = (args['task_title'] as String?)?.trim() ?? '';
        final effort = suggestTaskEffort(rawTitle);
        final difficulty = effortDifficultyLabel(effort);

        if (data.members.isEmpty) {
          return {
            'taskTitle': rawTitle,
            'suggestedEffort': effort,
            'difficultyLabel': difficulty,
            'recommendedMember': null,
            'runnerUpMember': null,
            'reason': 'Ekipte kayıtlı üye bulunmuyor.',
          };
        }

        final sorted = [...data.members]
          ..sort((a, b) {
            final effortCmp = a.totalEffort.compareTo(b.totalEffort);
            if (effortCmp != 0) return effortCmp;
            final taskCmp = a.completedTasks.compareTo(b.completedTasks);
            if (taskCmp != 0) return taskCmp;
            return (b.performanceAverage ?? 0).compareTo(
              a.performanceAverage ?? 0,
            );
          });

        final best = sorted.first;
        final runnerUp = sorted.length > 1 ? sorted[1] : null;
        return {
          'taskTitle': rawTitle.isEmpty ? 'Yeni görev' : rawTitle,
          'suggestedEffort': effort,
          'difficultyLabel': difficulty,
          'recommendedMember': mask(best.name),
          'recommendedMemberEffort': best.totalEffort,
          'recommendedMemberRating': best.performanceAverage,
          'runnerUpMember': runnerUp != null ? mask(runnerUp.name) : null,
          'runnerUpEffort': runnerUp?.totalEffort,
          'reason':
              '${mask(best.name)} en düşük toplam efor yüküne (${best.totalEffort} efor) sahip.',
        };

      case 'check_rating_bias':
        final byRater = <String, List<int>>{};
        var staleUnreviewed = 0;

        for (final h in data.history) {
          if (h.rating == null) {
            if (referenceNow.difference(h.completedAt).inHours >= 24) {
              staleUnreviewed++;
            }
          } else {
            final raterKey = mask(h.raterName ?? 'Ekip');
            byRater.putIfAbsent(raterKey, () => <int>[]).add(h.rating!);
          }
        }

        final flaggedRaters = <Map<String, dynamic>>[];
        for (final entry in byRater.entries) {
          if (entry.value.length >= 3) {
            final allFive = entry.value.every((r) => r == 5);
            final allOne = entry.value.every((r) => r == 1);
            if (allFive || allOne) {
              flaggedRaters.add({
                'rater': entry.key,
                'count': entry.value.length,
                'pattern': allFive ? 'constant_5_star' : 'constant_1_star',
              });
            }
          }
        }

        return {
          'flaggedRaters': flaggedRaters,
          'staleUnreviewed24hCount': staleUnreviewed,
          'defaultFallbackStars': 4,
        };

      case 'recommend_teammates_for_project':
        final rawSkills = (args['needed_skills'] as String?) ?? '';
        final parsedSkills = rawSkills
            .split(RegExp(r'[,;\s]+'))
            .map((e) => e.trim())
            .where((e) => e.length >= 2)
            .toList();
        final recs = AiRecommendationService.rankTeammatesForProject(
          candidates: data.members
              .map(
                (m) => TeammateCandidate(
                  name: mask(m.name),
                  role: m.role,
                  skills: m.skills,
                  averageRating: m.performanceAverage,
                  ratingCount: m.performanceRatingCount,
                  completedTasks: m.completedTasks,
                  totalEffort: m.totalEffort,
                ),
              )
              .toList(),
          neededSkills: parsedSkills,
          projectTopic: rawSkills,
        );
        return {
          'query': rawSkills,
          'recommendations': recs
              .take(4)
              .map(
                (r) => {
                  'member': r.candidate.name,
                  'role': r.candidate.role,
                  'matchPercent': r.matchPercent,
                  'averageRating': r.candidate.averageRating,
                  'ratingCount': r.candidate.ratingCount,
                  'reason': r.reason,
                },
              )
              .toList(),
        };

      case 'get_member_profile_report':
        final targetQuery =
            ((args['member_name'] as String?) ?? '').trim().toLowerCase();
        ChatbotMemberSnapshot? found;
        for (final m in data.members) {
          final realLower = m.name.toLowerCase();
          final aliasLower = mask(m.name).toLowerCase();
          if (realLower == targetQuery ||
              aliasLower == targetQuery ||
              targetQuery.contains(realLower) ||
              realLower.contains(targetQuery)) {
            found = m;
            break;
          }
        }
        if (found == null) {
          return {'found': false, 'member': targetQuery};
        }
        final totalEffort = data.members.fold<int>(
          0,
          (acc, m) => acc + m.totalEffort,
        );
        final expectedShare =
            data.members.isEmpty ? 100.0 : 100.0 / data.members.length;
        final share = totalEffort == 0
            ? expectedShare
            : (found.totalEffort / totalEffort) * 100.0;
        final memberHistory = data.history
            .where((h) => h.memberName == found!.name)
            .toList();
        final tagCounts = <String, int>{};
        for (final h in memberHistory) {
          for (final tag in h.tags) {
            tagCounts[tag] = (tagCounts[tag] ?? 0) + 1;
          }
        }
        final topTags = tagCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final pendingTasks = data.tasks
            .where((t) => t.currentAssignee == found!.name)
            .map((t) => t.title)
            .toList();

        return {
          'found': true,
          'member': mask(found.name),
          'role': found.role,
          'skills': found.skills,
          'completedTasks': found.completedTasks,
          'totalEffort': found.totalEffort,
          'effortSharePercent': double.parse(share.toStringAsFixed(1)),
          'expectedSharePercent': double.parse(expectedShare.toStringAsFixed(1)),
          'performanceAverage': found.performanceAverage,
          'performanceRatingCount': found.performanceRatingCount,
          'topTags': topTags.take(3).map((e) => e.key).toList(),
          'pendingTasks': pendingTasks,
        };

      case 'plan_weekly_schedule':
        if (data.members.isEmpty || data.tasks.isEmpty) {
          return {
            'assignments': const <Map<String, dynamic>>[],
            'projectedLoads': const <String, int>{},
          };
        }
        final projected = <String, int>{
          for (final m in data.members) m.name: m.totalEffort,
        };
        final sortedTasks = [...data.tasks]
          ..sort((a, b) => b.effortPoints.compareTo(a.effortPoints));
        final assignments = <Map<String, dynamic>>[];

        for (final task in sortedTasks) {
          final best = data.members.reduce(
            (a, b) => (projected[a.name] ?? 0) <= (projected[b.name] ?? 0)
                ? a
                : b,
          );
          projected[best.name] = (projected[best.name] ?? 0) + task.effortPoints;
          assignments.add({
            'task': task.title,
            'effort': task.effortPoints,
            'difficulty': effortDifficultyLabel(task.effortPoints),
            'recommendedAssignee': mask(best.name),
            'currentAssignee': mask(task.currentAssignee),
          });
        }
        return {
          'assignments': assignments,
          'projectedLoads': {
            for (final entry in projected.entries) mask(entry.key): entry.value,
          },
        };

      case 'analyze_task_queue':
        final hardTasks = data.tasks
            .where((t) => t.effortPoints >= 4)
            .map(
              (t) => {
                'title': t.title,
                'effort': t.effortPoints,
                'assignee': mask(t.currentAssignee),
              },
            )
            .toList();
        final pendingEffortByMember = <String, int>{
          for (final m in data.members) mask(m.name): 0,
        };
        for (final t in data.tasks) {
          final key = mask(t.currentAssignee);
          pendingEffortByMember[key] =
              (pendingEffortByMember[key] ?? 0) + t.effortPoints;
        }
        final loads = pendingEffortByMember.values.toList();
        final maxPending = loads.isEmpty ? 0 : loads.reduce(max);
        final minPending = loads.isEmpty ? 0 : loads.reduce(min);
        final needsRebalance =
            data.members.length > 1 && (maxPending - minPending) >= 3;

        return {
          'activeTaskCount': data.tasks.length,
          'hardTaskCount': hardTasks.length,
          'hardTasks': hardTasks,
          'pendingEffortByMember': pendingEffortByMember,
          'needsRebalance': needsRebalance,
        };

      case 'search_knowledge_and_history':
      default:
        final query = ((args['query'] as String?) ?? '').toLowerCase().trim();
        final tokens = query
            .split(RegExp(r'[\s,?!.;:]+'))
            .where((t) => t.length >= 2)
            .toList();

        final scoredDocs = <({int score, _KnowledgeEntry entry})>[];
        for (final entry in _knowledgeBase) {
          var score = 0;
          final hay = '${entry.title} ${entry.content}'.toLowerCase();
          for (final kw in entry.keywords) {
            if (query.contains(kw)) score += 3;
          }
          for (final token in tokens) {
            if (hay.contains(token)) score += 1;
          }
          if (score > 0) {
            scoredDocs.add((score: score, entry: entry));
          }
        }
        scoredDocs.sort((a, b) => b.score.compareTo(a.score));

        final matchedHistory = data.history
            .where((h) {
              if (tokens.isEmpty) return true;
              final hay =
                  '${h.taskTitle} ${h.memberName} ${h.tags.join(' ')} ${h.note}'
                      .toLowerCase();
              return tokens.any(hay.contains);
            })
            .take(4)
            .map(
              (h) => {
                'task': h.taskTitle,
                'member': mask(h.memberName),
                'effort': h.effortPoints,
                'rating': h.rating,
                'tags': h.tags,
              },
            )
            .toList();

        return {
          'documents': scoredDocs
              .where((d) => d.score >= 3)
              .take(2)
              .map(
                (d) => {
                  'id': d.entry.id,
                  'title': d.entry.title,
                  'content': d.entry.content,
                  'score': d.score,
                },
              )
              .toList(),
          'matchingHistory': matchedHistory,
        };
    }
  }

  Future<ChatbotReply> _askWithGeminiToolCalling({
    required String question,
    required ChatbotContextData contextData,
    required List<ChatTurn> conversationHistory,
    required String apiKey,
    required DateTime now,
    ChatbotActionCallbacks? actions,
  }) async {
    final nameToAlias = <String, String>{};
    final aliasToName = <String, String>{};
    for (var i = 0; i < contextData.members.length; i++) {
      final real = contextData.members[i].name;
      final alias = 'Member_${i + 1}';
      nameToAlias[real] = alias;
      aliasToName[alias] = real;
    }

    String maskText(String input) {
      var out = input;
      for (final entry in nameToAlias.entries) {
        if (entry.key.isNotEmpty) {
          out = out.replaceAll(
            RegExp(RegExp.escape(entry.key), caseSensitive: false),
            entry.value,
          );
        }
      }
      return out;
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/${FairnessService.defaultModel}:generateContent?key=${Uri.encodeQueryComponent(apiKey)}',
    );

    final systemInstruction = {
      'parts': [
        {
          'text':
              'You are the Whose Turn assistant. Answer the user\'s exact question directly, naturally, and briefly (1-3 short sentences, max ~60 words unless the user asks for a schedule or list). Do not use robotic intros, boilerplate, or dump unrelated stats. Use the provided tools when the question involves group workload, members, tasks, schedules, fairness, bias, or app rules; never invent numbers. For casual greetings or general questions, respond naturally and briefly without forcing a tool call. Reply in Turkish (or English if asked in English).',
        },
      ],
    };

    final contents = <Map<String, dynamic>>[];
    final recentHistory = conversationHistory.length > 6
        ? conversationHistory.sublist(conversationHistory.length - 6)
        : conversationHistory;
    for (final turn in recentHistory) {
      contents.add({
        'role': turn.isUser ? 'user' : 'model',
        'parts': [
          {'text': maskText(turn.text)},
        ],
      });
    }
    contents.add({
      'role': 'user',
      'parts': [
        {'text': maskText(question)},
      ],
    });

    final usedTools = <String>[];
    final retrievedSources = <String>[];
    var suggestedAction = ChatbotSuggestedAction.none;

    for (var round = 0; round < 3; round++) {
      final response = await _httpClient
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': systemInstruction,
              'contents': contents,
              'tools': [
                {'functionDeclarations': _geminiToolDeclarations},
              ],
              'generationConfig': {
                'temperature': 0.35,
                'maxOutputTokens': 260,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Gemini HTTP ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
      if (candidates.isEmpty) {
        throw StateError('Gemini returned no candidates');
      }

      final content =
          (candidates.first as Map<String, dynamic>)['content']
              as Map<String, dynamic>? ??
          const {};
      final parts = content['parts'] as List<dynamic>? ?? const [];

      final functionCalls = parts
          .whereType<Map<String, dynamic>>()
          .where((p) => p.containsKey('functionCall'))
          .toList();

      if (functionCalls.isEmpty) {
        final rawText = parts
            .whereType<Map<String, dynamic>>()
            .map((p) => (p['text'] as String?) ?? '')
            .join('\n')
            .trim();
        if (rawText.isEmpty) {
          throw StateError('Empty Gemini reply');
        }
        var restored = rawText;
        for (final entry in aliasToName.entries) {
          restored = restored.replaceAll(entry.key, entry.value);
        }
        return ChatbotReply(
          text: restored,
          usedTools: usedTools,
          retrievedSources: retrievedSources,
          sourceLabel: 'Gemini Tool-Calling',
          suggestedAction: suggestedAction,
        );
      }

      contents.add({'role': 'model', 'parts': parts});

      final toolResponseParts = <Map<String, dynamic>>[];
      for (final callPart in functionCalls) {
        final fn = callPart['functionCall'] as Map<String, dynamic>;
        final name = (fn['name'] as String?) ?? '';
        final args = (fn['args'] as Map<String, dynamic>?) ?? const {};
        if (!usedTools.contains(name)) usedTools.add(name);
        Map<String, dynamic> toolResult;
        if (const {
          'create_task',
          'reassign_task',
          'complete_task',
          'set_member_leave',
        }.contains(name)) {
          toolResult = await _executeWriteTool(
            name: name,
            args: args,
            actions: actions,
            aliasToName: aliasToName,
          );
        } else {
          toolResult = executeTool(
            name,
            args,
            contextData,
            now: now,
            nameToAlias: nameToAlias,
          );
        }
        if (name == 'plan_weekly_schedule' ||
            (name == 'analyze_task_queue' &&
                toolResult['needsRebalance'] == true)) {
          suggestedAction = ChatbotSuggestedAction.balanceTurns;
        }
        if (name == 'search_knowledge_and_history') {
          final docs = toolResult['documents'] as List<dynamic>? ?? const [];
          for (final d in docs.whereType<Map<String, dynamic>>()) {
            final title = (d['title'] as String?) ?? '';
            if (title.isNotEmpty && !retrievedSources.contains(title)) {
              retrievedSources.add(title);
            }
          }
        }
        toolResponseParts.add({
          'functionResponse': {'name': name, 'response': toolResult},
        });
      }

      contents.add({'role': 'user', 'parts': toolResponseParts});
    }

    throw StateError('Gemini tool loop exceeded max rounds');
  }

  Future<Map<String, dynamic>> _executeWriteTool({
    required String name,
    required Map<String, dynamic> args,
    required ChatbotActionCallbacks? actions,
    required Map<String, String> aliasToName,
  }) async {
    String unmask(String? raw) {
      var out = (raw ?? '').trim();
      for (final e in aliasToName.entries) {
        out = out.replaceAll(e.key, e.value);
      }
      return out;
    }

    switch (name) {
      case 'create_task':
        final title = unmask(args['title'] as String?);
        final assignee = unmask(args['assignee'] as String?);
        if (actions?.onCreateTask == null) {
          return {'ok': false, 'message': 'Bu ekranda doğrudan görev ekleme desteklenmiyor.'};
        }
        final assessment = analyzeTaskEffort(title);
        final msg = await actions!.onCreateTask!(
          title: title,
          assignee: assignee.isEmpty ? null : assignee,
          effort: assessment.effort,
          category: assessment.suggestedCategory,
        );
        return {'ok': true, 'message': msg};

      case 'reassign_task':
        final taskTitle = unmask(args['task_title'] as String?);
        final target = unmask(args['target_member'] as String?);
        final reason = unmask(args['reason'] as String?);
        if (actions?.onReassignTask == null) {
          return {'ok': false, 'message': 'Bu ekranda doğrudan görev devri desteklenmiyor.'};
        }
        final msg = await actions!.onReassignTask!(
          taskTitle: taskTitle,
          targetMember: target,
          reason: reason,
        );
        return {'ok': true, 'message': msg};

      case 'complete_task':
        final taskTitle = unmask(args['task_title'] as String?);
        if (actions?.onCompleteTask == null) {
          return {'ok': false, 'message': 'Bu ekranda doğrudan görev tamamlama desteklenmiyor.'};
        }
        final msg = await actions!.onCompleteTask!(taskTitle: taskTitle);
        return {'ok': true, 'message': msg};

      case 'set_member_leave':
        final memberName = unmask(args['member_name'] as String?);
        final onLeave = args['on_leave'] == true;
        final reason = unmask(args['reason'] as String?);
        if (actions?.onSetMemberLeave == null) {
          return {'ok': false, 'message': 'Bu ekranda izin durumu değiştirme desteklenmiyor.'};
        }
        final msg = await actions!.onSetMemberLeave!(
          memberName: memberName,
          onLeave: onLeave,
          reason: reason,
        );
        return {'ok': true, 'message': msg};

      default:
        return {'ok': false, 'message': 'Bilinmeyen işlem.'};
    }
  }

  Future<ChatbotReply> _askDeterministic({
    required String question,
    required ChatbotContextData contextData,
    required List<ChatTurn> conversationHistory,
    required DateTime now,
    ChatbotActionCallbacks? actions,
  }) async {
    final q = question.toLowerCase().trim();
    final usedTools = <String>[];
    final sources = <String>[];

    // Live in-app write actions (only on imperative commands, never on info questions)
    final isInfoQuestion = q.contains('?') ||
        RegExp(r'(^|\s)(mı|mi|mu|mü|kim|kaç|nedir|nasıl)(\s|$)').hasMatch(q) ||
        q.contains('var mı');

    if (actions != null && !isInfoQuestion) {
      // A1. Create task ("Market alışverişi görevi ekle", "Yeni görev ekle: Balkon temizliği")
      if (actions.onCreateTask != null &&
          _matchesAny(q, const ['görev ekle', 'görevi ekle', 'görev oluştur', 'görevi oluştur', 'ekle:'])) {
        final member = _findMentionedMember(q, contextData.members);
        final title = _extractTaskTitleFromCommand(question, member?.name);
        if (title.length >= 2) {
          final assessment = analyzeTaskEffort(title);
          final msg = await actions.onCreateTask!(
            title: title,
            assignee: member?.name,
            effort: assessment.effort,
            category: assessment.suggestedCategory,
          );
          return ChatbotReply(
            text: msg,
            usedTools: const ['create_task'],
            retrievedSources: const <String>[],
            sourceLabel: 'Uygulama Aksiyonu',
          );
        }
      }

      // A2. Reassign / handover task ("Fırın temizliği görevini Sinan'a devret", "Bulaşıkları Zeynep'e ata")
      if (actions.onReassignTask != null &&
          _matchesAny(q, const ['devret', 'ata', 'aktar', 'ver'])) {
        final task = _findMentionedTask(q, contextData.tasks);
        final member = _findMentionedMember(q, contextData.members);
        if (task != null && member != null) {
          final msg = await actions.onReassignTask!(
            taskTitle: task.title,
            targetMember: member.name,
            reason: 'Chatbot üzerinden devredildi',
          );
          return ChatbotReply(
            text: msg,
            usedTools: const ['reassign_task'],
            retrievedSources: const <String>[],
            sourceLabel: 'Uygulama Aksiyonu',
          );
        }
      }

      // A3. Complete task ("Çöpü çıkar görevini tamamla", "Bulaşıkları bitir")
      if (actions.onCompleteTask != null &&
          _matchesAny(q, const ['tamamla', 'tamamlandı yap', 'bitir', 'bitti yap', 'yapıldı yap'])) {
        final task = _findMentionedTask(q, contextData.tasks);
        if (task != null) {
          final msg = await actions.onCompleteTask!(taskTitle: task.title);
          return ChatbotReply(
            text: msg,
            usedTools: const ['complete_task'],
            retrievedSources: const <String>[],
            sourceLabel: 'Uygulama Aksiyonu',
          );
        }
      }

      // A4. Set member leave ("Sinan'ı izinli yap", "Sinan izinden döndü")
      if (actions.onSetMemberLeave != null &&
          _matchesAny(q, const ['izinli yap', 'izinli işaretle', 'izine çıkar', 'izinden döndü', 'aktif yap'])) {
        final member = _findMentionedMember(q, contextData.members);
        if (member != null) {
          final returning = _matchesAny(q, const ['izinden döndü', 'aktif yap']);
          final msg = await actions.onSetMemberLeave!(
            memberName: member.name,
            onLeave: !returning,
            reason: returning ? '' : 'Chatbot üzerinden işaretlendi',
          );
          return ChatbotReply(
            text: msg,
            usedTools: const ['set_member_leave'],
            retrievedSources: const <String>[],
            sourceLabel: 'Uygulama Aksiyonu',
          );
        }
      }

      // A5. Balance turns directly ("Sıraları adil dengele", "Sıraları eşitle")
      if (actions.onBalanceTurns != null &&
          _matchesAny(q, const ['sıraları dengele', 'adil dengele', 'sıraları eşitle', 'yükleri dengele'])) {
        final msg = await actions.onBalanceTurns!();
        return ChatbotReply(
          text: msg,
          usedTools: const ['plan_weekly_schedule'],
          retrievedSources: const <String>[],
          sourceLabel: 'Uygulama Aksiyonu',
        );
      }
    }

    // 0a. Casual greetings, small talk, thanks & help
    if (_isExactOrShortGreeting(q)) {
      final isHowAreYou = _matchesAny(q, const ['nasılsın', 'naber', 'ne haber']);
      return ChatbotReply(
        text: isHowAreYou
            ? 'İyiyim, teşekkürler! Görevler, sıra veya ekip dengesiyle ilgili neye bakalım?'
            : 'Selam! Görev sırası, efor dengesi, kişi puanları veya kurallarla ilgili ne sormak istersin?',
        usedTools: const <String>[],
        retrievedSources: const <String>[],
        sourceLabel: 'Yerel Asistan',
      );
    }

    if (_matchesAny(q, const ['teşekkür', 'sağ ol', 'sağol', 'eyvallah', 'thanks', 'thank you']) &&
        q.length < 40) {
      return const ChatbotReply(
        text: 'Rica ederim, başka bir şey olursa yazabilirsin.',
        usedTools: <String>[],
        retrievedSources: <String>[],
        sourceLabel: 'Yerel Asistan',
      );
    }

    if (_matchesAny(q, const [
          'ne yapabilirsin',
          'neler yapabilirsin',
          'ne işe yararsın',
          'nasıl yardım',
          'yardım et',
        ]) ||
        q == 'yardım' ||
        q == 'help') {
      return const ChatbotReply(
        text:
            'Kimin sırası olduğunu, kimin ne kadar efor harcadığını, haftalık adil planı, görev zorluğunu ve kişi performansını kısa şekilde söyleyebilirim.',
        usedTools: <String>[],
        retrievedSources: <String>[],
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 0b. Follow-up question ("ikinci sırada kim", "diğer aday kim")
    if (_matchesAny(q, const ['ikinci sıra', 'ikinci aday', 'diğer aday', 'peki ikinci']) &&
        conversationHistory.isNotEmpty) {
      usedTools.add('suggest_next_assignee');
      final res = executeTool(
        'suggest_next_assignee',
        {'task_title': conversationHistory.last.text},
        contextData,
        now: now,
      );
      final runnerUp = res['runnerUpMember'] as String?;
      final runnerUpEffort = res['runnerUpEffort'] as int? ?? 0;
      return ChatbotReply(
        text: runnerUp != null
            ? 'İkinci en uygun aday $runnerUp ($runnerUpEffort efor).'
            : 'Karşılaştırılabilecek ikinci bir üye yok.',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 0c. Direct active task status lookup ("Fırın temizliği şu an kimde?", "Bulaşıklar kimde?")
    final mentionedTask = _findMentionedTask(q, contextData.tasks);
    if (mentionedTask != null &&
        _matchesAny(q, const ['şu an kimde', 'kimde', 'kimin', 'kime ait', 'durumu', 'kim yapacak', 'kim atacak']) &&
        !_matchesAny(q, const ['düşmeli', 'yapmalı', 'öner', 'kaç efor', 'zor mu', 'kolay mı', 'sıradaki'])) {
      usedTools.add('analyze_task_queue');
      return ChatbotReply(
        text:
            '"${mentionedTask.title}" şu an ${mentionedTask.currentAssignee} üzerinde (${mentionedTask.effortPoints}/5 efor).',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 0d. Team roster query ("Ekipte kimler var?", "Kaç kişiyiz?")
    if (_matchesAny(q, const ['kimler var', 'ekipte kim', 'kaç kişi', 'üyeler kim', 'ekip üyeleri'])) {
      usedTools.add('get_workload_summary');
      if (contextData.members.isEmpty) {
        return ChatbotReply(
          text: 'Ekipte henüz kayıtlı üye yok.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }
      final list = contextData.members
          .map((m) => '${m.name} (${m.totalEffort} efor)')
          .join(', ');
      return ChatbotReply(
        text: 'Ekipte ${contextData.members.length} kişi var: $list.',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 0e. General "what tasks are pending / what should I do today?" query
    if (_matchesAny(q, const [
      'hangi görevler',
      'görevler ne',
      'bugün ne yap',
      'ne yapmalıyım',
      'bekleyen görev',
      'sıra kimde',
      'neler var',
    ])) {
      usedTools.add('analyze_task_queue');
      if (contextData.tasks.isEmpty) {
        return ChatbotReply(
          text: 'Şu an bekleyen aktif görev yok; ortadaki + butonuyla yeni görev ekleyebilirsin.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }
      final list = contextData.tasks
          .take(5)
          .map((t) => '${t.title} → ${t.currentAssignee} (${t.effortPoints}/5)')
          .join('\n• ');
      return ChatbotReply(
        text: 'Aktif görev sırası:\n• $list',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 1. Weekly fair schedule planner
    if (_matchesAny(q, const [
      'haftalık plan',
      'görev plan',
      'planını',
      'plan çıkar',
      'plan yap',
      'planla',
      'görev dağıt',
      'dağıtım yap',
      'weekly plan',
      'schedule',
    ])) {
      usedTools.add('plan_weekly_schedule');
      final res = executeTool(
        'plan_weekly_schedule',
        const {},
        contextData,
        now: now,
      );
      final assignments = (res['assignments'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (assignments.isEmpty) {
        return ChatbotReply(
          text: 'Plan çıkarmak için en az bir aktif görev ve üye gerekiyor.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }
      final lines = assignments
          .take(6)
          .map((a) => '• ${a['task']} (${a['effort']} efor) → ${a['recommendedAssignee']}')
          .join('\n');
      return ChatbotReply(
        text: 'Haftalık adil plan:\n$lines',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
        suggestedAction: ChatbotSuggestedAction.balanceTurns,
      );
    }

    // 2. Active task queue analysis
    if (_matchesAny(q, const [
      'kuyruk',
      'aktif görev',
      'en zor görev',
      'en zor aktif',
      'dengesizlik',
      'dengele',
      'task queue',
    ])) {
      usedTools.add('analyze_task_queue');
      final res = executeTool(
        'analyze_task_queue',
        const {},
        contextData,
        now: now,
      );
      final count = res['activeTaskCount'] as int;
      final hardTasks = (res['hardTasks'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      final needsRebalance = res['needsRebalance'] == true;
      final hardSummary = hardTasks.isEmpty
          ? ''
          : ' Zor görevler: ${hardTasks.map((t) => '${t['title']} (${t['assignee']})').join(', ')}.';
      final balanceNote = needsRebalance
          ? ' Yük dengesiz, aşağıdan eşitleyebilirsin.'
          : ' Dağılım dengeli.';
      return ChatbotReply(
        text: 'Aktif kuyrukta $count görev var.$hardSummary$balanceNote',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
        suggestedAction: needsRebalance
            ? ChatbotSuggestedAction.balanceTurns
            : ChatbotSuggestedAction.none,
      );
    }

    // 3. Any question about a specific member ("emre görevini yaptı mı", "Emre'nin performansı nasıl?", "Sinan kaç görev yaptı?")
    final mentionedMember = _findMentionedMember(q, contextData.members);
    if (mentionedMember != null &&
        !_matchesAny(q, const ['en çok', 'en az', 'proje için', 'projesi için'])) {
      usedTools.add('get_member_profile_report');
      final res = executeTool(
        'get_member_profile_report',
        {'member_name': mentionedMember.name},
        contextData,
        now: now,
      );
      final name = res['member'] as String;
      final completed = res['completedTasks'] as int? ?? 0;
      final effort = res['totalEffort'] as int? ?? 0;
      final rating = res['performanceAverage'];
      final ratingCount = res['performanceRatingCount'] as int? ?? 0;
      final topTags = (res['topTags'] as List<dynamic>).cast<String>();
      final pending = (res['pendingTasks'] as List<dynamic>).cast<String>();
      final ratingText = rating != null
          ? '${(rating as num).toStringAsFixed(1)}★ ($ratingCount oy)'
          : 'henüz puanlanmamış';

      // Direct completion check ("emre görevini yaptı mı", "sinan bitirdi mi", "zeynep tamamladı mı")
      if (_matchesAny(q, const [
            'yaptı mı',
            'tamamladı mı',
            'bitirdi mi',
            'görevini',
            'görevlerini',
            'boşta mı',
            'ne yaptı',
            'neler yaptı',
          ]) &&
          !_matchesAny(q, const ['analiz', 'rapor', 'özet', 'performans'])) {
        final total = completed + pending.length;
        if (completed > 0 && pending.isNotEmpty) {
          return ChatbotReply(
            text:
                '$name $total görevden $completed tanesini tamamladı ($effort efor); bekleyen ${pending.length} görevi var (${pending.join(', ')}).',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Asistan',
          );
        }
        if (completed == 0 && pending.isNotEmpty) {
          return ChatbotReply(
            text:
                '$name henüz görev tamamlamadı; üzerinde bekleyen ${pending.length} görev var (${pending.join(', ')}).',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Asistan',
          );
        }
        if (completed > 0 && pending.isEmpty) {
          return ChatbotReply(
            text:
                '$name tüm görevlerini tamamladı ($completed görev, $effort efor); şu an bekleyen görevi yok.',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Asistan',
          );
        }
        return ChatbotReply(
          text: '$name için şu an bekleyen veya tamamlanan görev kaydı yok.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      // Answer targeted sub-questions in a single sentence
      if (_matchesAny(q, const ['puanı', 'yıldızı']) &&
          !_matchesAny(q, const ['analiz', 'rapor', 'özet'])) {
        return ChatbotReply(
          text: '$name performans puanı: $ratingText.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }
      if (_matchesAny(q, const ['kaç görev', 'kaç efor']) &&
          !_matchesAny(q, const ['analiz', 'rapor', 'özet'])) {
        return ChatbotReply(
          text:
              '$name şimdiye kadar $completed görev tamamladı ($effort efor, %${res['effortSharePercent']} pay).',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      final tagsPart = topTags.isNotEmpty ? ' · Etiket: ${topTags.join(', ')}' : '';
      final pendingPart = pending.isNotEmpty
          ? '\nSıradaki görevi: ${pending.join(', ')}.'
          : '';
      return ChatbotReply(
        text:
            '$name: $completed görev, $effort efor (%${res['effortSharePercent']} pay) · Puan: $ratingText$tagsPart.$pendingPart',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 4. Bias / spam / 24h check
    if (_matchesAny(q, const [
      'spam',
      'yanlı',
      'bias',
      'sahte',
      'sürekli 5',
      'sürekli 1',
      'şüpheli',
      '24 saat',
      'puanlanmayan',
    ])) {
      usedTools.add('check_rating_bias');
      final res = executeTool(
        'check_rating_bias',
        const {},
        contextData,
        now: now,
      );
      final flagged = res['flaggedRaters'] as List<dynamic>;
      final stale = res['staleUnreviewed24hCount'] as int;

      final asks24hOnly = _matchesAny(q, const ['24 saat', 'puanlanmayan']) &&
          !_matchesAny(q, const ['spam', 'yanlı', 'bias', 'sahte', 'şüpheli', 'sürekli']);

      if (asks24hOnly) {
        final msg = stale > 0
            ? '24 saat içinde puanlanmayan görevlere otomatik 4★ atanır. Şu an bu durumda $stale görev var.'
            : '24 saat içinde puanlanmayan görevlere otomatik 4★ atanır; şu an bekleyen görev yok.';
        return ChatbotReply(
          text: msg,
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      if (flagged.isEmpty) {
        return ChatbotReply(
          text: stale > 0
              ? 'Şüpheli spam puanlama yok. Sadece $stale görev 24 saati geçtiği için varsayılan 4★ alıyor.'
              : 'Şüpheli spam veya yanlı puanlama tespit edilmedi.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      final flaggedText = flagged
          .whereType<Map<String, dynamic>>()
          .map((item) {
            final label = item['pattern'] == 'constant_5_star'
                ? 'sürekli 5★'
                : 'sürekli 1★';
            return '${item['rater']} (${item['count']} kez $label)';
          })
          .join(', ');
      return ChatbotReply(
        text: 'Şüpheli puanlama tespit edildi: $flaggedText.',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 5. Project / teammate recommendation based on performance + skills
    if (_matchesAny(q, const [
      'proje için',
      'projesi için',
      'ekip arkadaşı',
      'kimi ekle',
      'kimi seç',
      'en uygun',
      'uygun üye',
      'recommend teammate',
      'best match',
      'eşleş',
    ])) {
      usedTools.add('recommend_teammates_for_project');
      final res = executeTool(
        'recommend_teammates_for_project',
        {'needed_skills': question},
        contextData,
        now: now,
      );
      final recs = (res['recommendations'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      if (recs.isEmpty) {
        return ChatbotReply(
          text: 'Öneri üretmek için ekipte kayıtlı üye bulunamadı.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }
      final top = recs.first;
      final secondPart = recs.length > 1
          ? ' Alternatif: ${recs[1]['member']} (%${recs[1]['matchPercent']}).'
          : '';
      return ChatbotReply(
        text:
            'En uygun kişi ${top['member']} (%${top['matchPercent']} uyum · ${top['reason']}).$secondPart',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 6. Suggest assignee / difficulty classification
    if (!_matchesAny(q, const [
          'en az',
          'en çok',
          'en yüksek',
          'denge',
          'performans',
          'rehber',
          'ölçek',
        ]) &&
        _matchesAny(q, const [
          'kime',
          'sıradaki',
          'kim yapmalı',
          'kimde',
          'öner',
          'kaç efor',
          'zorluk',
          'zor mu',
          'kolay mı',
          'assign',
          'who should',
        ])) {
      usedTools.add('suggest_next_assignee');
      final res = executeTool(
        'suggest_next_assignee',
        {'task_title': question},
        contextData,
        now: now,
      );
      final effort = res['suggestedEffort'] as int;
      final diff = res['difficultyLabel'] as String;
      final member = res['recommendedMember'] as String?;
      final memberEffort = res['recommendedMemberEffort'] as int? ?? 0;

      final text = member == null
          ? '$effort/5 efor ($diff), ancak ekipte henüz üye yok.'
          : '$effort/5 efor ($diff). En adil aday: $member ($memberEffort toplam efor ile en düşük yükte).';

      return ChatbotReply(
        text: text,
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    // 7. Performance rating / workload / balance
    if (!_matchesAny(q, const ['ölçe', 'rehber', 'nasıl belirlenir', 'kural']) &&
        _matchesAny(q, const [
          'en çok',
          'en az',
          'efor',
          'yük',
          'denge',
          'skor',
          'performans',
          'en yüksek',
          'lider',
          'kim önde',
          'workload',
          'balance',
          'rating',
        ])) {
      usedTools.add('get_workload_summary');
      final res = executeTool(
        'get_workload_summary',
        const {},
        contextData,
        now: now,
      );
      final members = (res['members'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();
      final balance = res['groupBalanceScore'] as int;
      final totalEffort = res['totalEffort'] as int;

      if (members.isEmpty) {
        return ChatbotReply(
          text: 'Henüz ekip üyesi bulunmuyor.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      if (_matchesAny(q, const ['performans', 'yıldız', 'rating', 'en yüksek'])) {
        final rated = members
            .where((m) => m['performanceAverage'] != null)
            .toList()
          ..sort(
            (a, b) => (b['performanceAverage'] as num).compareTo(
              a['performanceAverage'] as num,
            ),
          );
        if (rated.isEmpty) {
          return ChatbotReply(
            text: 'Henüz kimseye performans puanı verilmemiş.',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Asistan',
          );
        }
        final top = rated.first;
        if (_matchesAny(q, const ['en yüksek', 'kimde', 'lider']) &&
            !_matchesAny(q, const ['sıralama', 'hepsi', 'liste'])) {
          return ChatbotReply(
            text:
                'En yüksek performans puanı ${top['member']} üyesinde: ${top['performanceAverage']}★ (${top['performanceRatingCount']} oy).',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Asistan',
          );
        }
        final summary = rated
            .take(4)
            .map((m) => '${m['member']} ${m['performanceAverage']}★')
            .join(' · ');
        return ChatbotReply(
          text: 'Performans sıralaması: $summary.',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      final top = members.first;
      final least = members.last;

      if (_matchesAny(q, const ['en çok']) && !_matchesAny(q, const ['en az', 'denge', 'skor'])) {
        return ChatbotReply(
          text:
              'En çok eforu ${top['member']} harcadı: ${top['totalEffort']} efor (${top['completedTasks']} görev, %${top['effortSharePercent']} pay).',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      if (_matchesAny(q, const ['en az']) && !_matchesAny(q, const ['en çok', 'denge', 'skor'])) {
        return ChatbotReply(
          text:
              'En az yük ${least['member']} üyesinde: ${least['totalEffort']} efor (${least['completedTasks']} görev).',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
        );
      }

      if (_matchesAny(q, const ['denge', 'skor'])) {
        return ChatbotReply(
          text:
              'Grup denge skoru %$balance (toplam $totalEffort efor). En yoğun: ${top['member']} (${top['totalEffort']}), en rahat: ${least['member']} (${least['totalEffort']}).',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Asistan',
          suggestedAction: balance < 80
              ? ChatbotSuggestedAction.balanceTurns
              : ChatbotSuggestedAction.none,
        );
      }

      final compact = members
          .take(4)
          .map((m) => '${m['member']} ${m['totalEffort']} efor')
          .join(' · ');
      return ChatbotReply(
        text: 'Denge %$balance (toplam $totalEffort efor): $compact.',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
        suggestedAction: balance < 80
            ? ChatbotSuggestedAction.balanceTurns
            : ChatbotSuggestedAction.none,
      );
    }

    // 8. Targeted RAG search over policies/guides + history
    usedTools.add('search_knowledge_and_history');
    final ragRes = executeTool(
      'search_knowledge_and_history',
      {'query': question},
      contextData,
      now: now,
    );
    final docs = (ragRes['documents'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .toList();
    final history = (ragRes['matchingHistory'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .toList();

    if (docs.isNotEmpty) {
      final topDoc = docs.first;
      final title = (topDoc['title'] as String?) ?? '';
      if (title.isNotEmpty) sources.add(title);
      return ChatbotReply(
        text: (topDoc['content'] as String? ?? '').trim(),
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    final asksHistory = _matchesAny(q, const ['geçmiş', 'son ', 'tamamla', 'ne yapıldı', 'kim yaptı']);
    if (asksHistory && history.isNotEmpty) {
      final lines = history
          .take(3)
          .map((h) => '• ${h['task']} — ${h['member']} (${h['effort']} efor)')
          .join('\n');
      return ChatbotReply(
        text: 'İlgili son kayıtlar:\n$lines',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Asistan',
      );
    }

    return const ChatbotReply(
      text:
          'Bu soruyu yerel modda tam anlayamadım. Görev sırası, efor, kişi puanı veya kuralları sorabilirsin; her konuda serbest sohbet için sağ üstteki anahtar ikonundan ücretsiz Gemini API anahtarı ekleyebilirsin.',
      usedTools: <String>[],
      retrievedSources: <String>[],
      sourceLabel: 'Yerel Asistan',
    );
  }

  static bool _isExactOrShortGreeting(String lowerQuestion) {
    final cleaned = lowerQuestion.replaceAll(RegExp(r'[!.,?]+'), '').trim();
    const greetings = <String>[
      'merhaba',
      'selam',
      'slm',
      'selamlar',
      'günaydın',
      'iyi günler',
      'iyi akşamlar',
      'hey',
      'hi',
      'hello',
      'nasılsın',
      'naber',
      'ne haber',
      'merhaba nasılsın',
      'selam nasılsın',
    ];
    return greetings.contains(cleaned);
  }

  static ChatbotTaskSnapshot? _findMentionedTask(
    String lowerQuestion,
    List<ChatbotTaskSnapshot> tasks,
  ) {
    for (final t in tasks) {
      final titleLower = t.title.trim().toLowerCase();
      if (titleLower.length >= 3 && lowerQuestion.contains(titleLower)) {
        return t;
      }
    }
    // Partial distinctive keyword match (e.g. "bulaşık" -> "Bulaşıkları yıka")
    const stopWords = {'görev', 'görevi', 'temizliği', 'temizle', 'hazırla', 'kontrolü'};
    for (final t in tasks) {
      final words = t.title
          .toLowerCase()
          .split(RegExp(r'[\s,/&]+'))
          .where((w) => w.length >= 4 && !stopWords.contains(w));
      for (final w in words) {
        final stem = w.length >= 6 ? w.substring(0, 5) : w;
        if (lowerQuestion.contains(stem)) {
          return t;
        }
      }
    }
    return null;
  }

  static ChatbotMemberSnapshot? _findMentionedMember(
    String lowerQuestion,
    List<ChatbotMemberSnapshot> members,
  ) {
    for (final m in members) {
      final nameLower = m.name.trim().toLowerCase();
      if (nameLower.length >= 2 && lowerQuestion.contains(nameLower)) {
        return m;
      }
    }
    // Also match first name or username stem (e.g. "emre" -> "Eemre8896" or "Emre Eryılmaz")
    final tokens = lowerQuestion
        .split(RegExp(r"[\s,?!.;:'’]+"))
        .where((t) => t.length >= 3)
        .toList();
    for (final m in members) {
      final nameLower = m.name.trim().toLowerCase();
      final firstWord = nameLower.split(RegExp(r'\s+')).first;
      for (final token in tokens) {
        if (firstWord == token ||
            (token.length >= 4 && nameLower.contains(token))) {
          return m;
        }
      }
    }
    return null;
  }

  static String _extractTaskTitleFromCommand(String raw, String? memberName) {
    var out = raw.trim();
    if (out.contains(':')) {
      final afterColon = out.split(':').skip(1).join(':').trim();
      if (afterColon.length >= 2) out = afterColon;
    }
    if (memberName != null && memberName.trim().isNotEmpty) {
      out = out.replaceAll(
        RegExp(
          "${RegExp.escape(memberName.trim())}(['’]?[a-zçğıöşü]{1,3})?",
          caseSensitive: false,
        ),
        '',
      );
    }
    const stripPhrases = <String>[
      'yeni görev ekle',
      'yeni görev oluştur',
      'görevini ekle',
      'görevi ekle',
      'görev ekle',
      'görevini oluştur',
      'görevi oluştur',
      'görev oluştur',
      'olarak ekle',
      'lütfen',
      'ekler misin',
      'ekle',
      'oluştur',
    ];
    for (final p in stripPhrases) {
      out = out.replaceAll(RegExp(RegExp.escape(p), caseSensitive: false), '');
    }
    out = out.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[\s,:.-]+|[\s,:.-]+$'), '');
    if (out.isEmpty) return '';
    return '${out[0].toUpperCase()}${out.substring(1)}';
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }
}
