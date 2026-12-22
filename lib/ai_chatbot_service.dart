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

class ChatbotReply {
  const ChatbotReply({
    required this.text,
    required this.usedTools,
    required this.retrievedSources,
    required this.sourceLabel,
  });

  final String text;
  final List<String> usedTools;
  final List<String> retrievedSources;
  final String sourceLabel;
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

/// Track B Generative AI service combining Gemini Function Calling (Tool-Calling)
/// with an in-app Mini-RAG knowledge & history retriever and KVKK anonymization.
class AiChatbotService {
  AiChatbotService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  static const List<_KnowledgeEntry> _knowledgeBase = <_KnowledgeEntry>[
    _KnowledgeEntry(
      id: 'policy_kvkk',
      title: 'KVKK & Anonimleştirme Politikası',
      keywords: ['kvkk', 'gizlilik', 'privacy', 'isim', 'email', 'anonim', 'veri'],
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
      keywords: ['mutfak', 'fırın', 'buzdolabı', 'bulaşık', 'çöp', 'banyo', 'süpür', 'temizlik'],
      content:
          'Ortak ev görevleri rehberi: Çöpü çıkar (1 efor), Bulaşıkları yıka / Çamaşır (2 efor), Market alışverişi (3 efor), Fırın / Buzdolabı / Mutfak / Banyo temizliği (4 efor), Derin temizlik (5 efor).',
    ),
    _KnowledgeEntry(
      id: 'guide_project',
      title: 'Proje & Yazılım Görevleri Zorluk Rehberi',
      keywords: ['proje', 'kod', 'pr', 'rapor', 'tasarım', 'backend', 'veritabanı', 'deploy', 'sunum'],
      content:
          'Ekip proje görevleri rehberi: Toplantı notu (1-2 efor), Test / Sunum hazırlığı (3 efor), API / Tasarım / Rapor / Kodlama (4 efor), Mimari / Veritabanı / Entegrasyon / Deploy (5 efor).',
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
          'RAG retrieval over the task difficulty guide, KVKK/fairness rules, and team completion history.',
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
  ];

  Future<ChatbotReply> ask({
    required String question,
    required ChatbotContextData contextData,
    String apiKey = '',
    DateTime? now,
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

    final referenceNow = now ?? DateTime.now();
    final trimmedKey = apiKey.trim();

    if (trimmedKey.isNotEmpty) {
      try {
        return await _askWithGeminiToolCalling(
          question: cleanQuestion,
          contextData: contextData,
          apiKey: trimmedKey,
          now: referenceNow,
        );
      } catch (_) {
        // Fall back seamlessly to deterministic tool-calling + RAG engine.
      }
    }

    return _askDeterministic(
      question: cleanQuestion,
      contextData: contextData,
      now: referenceNow,
    );
  }

  /// Executes a named tool against anonymized or real workspace data.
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
          (sum, m) => sum + m.totalEffort,
        );
        final totalTasks = data.members.fold<int>(
          0,
          (sum, m) => sum + m.completedTasks,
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
        return {
          'taskTitle': rawTitle.isEmpty ? 'Yeni görev' : rawTitle,
          'suggestedEffort': effort,
          'difficultyLabel': difficulty,
          'recommendedMember': mask(best.name),
          'recommendedMemberEffort': best.totalEffort,
          'recommendedMemberRating': best.performanceAverage,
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
              .take(2)
              .map(
                (d) => {
                  'id': d.entry.id,
                  'title': d.entry.title,
                  'content': d.entry.content,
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
    required String apiKey,
    required DateTime now,
  }) async {
    final nameToAlias = <String, String>{};
    final aliasToName = <String, String>{};
    for (var i = 0; i < contextData.members.length; i++) {
      final real = contextData.members[i].name;
      final alias = 'Member_${i + 1}';
      nameToAlias[real] = alias;
      aliasToName[alias] = real;
    }

    var maskedQuestion = question;
    for (final entry in nameToAlias.entries) {
      if (entry.key.isNotEmpty) {
        maskedQuestion = maskedQuestion.replaceAll(
          RegExp(RegExp.escape(entry.key), caseSensitive: false),
          entry.value,
        );
      }
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/${FairnessService.defaultModel}:generateContent?key=${Uri.encodeQueryComponent(apiKey)}',
    );

    final systemInstruction = {
      'parts': [
        {
          'text':
              'You are the Whose Turn AI Fairness Assistant. Always use the provided tools to inspect real group workload, assignee suggestions, bias checks, or RAG policy/history before answering. Never invent numbers. Reply concisely in Turkish (or English if the user asks in English).',
        },
      ],
    };

    final contents = <Map<String, dynamic>>[
      {
        'role': 'user',
        'parts': [
          {'text': maskedQuestion},
        ],
      },
    ];

    final usedTools = <String>[];
    final retrievedSources = <String>[];

    for (var round = 0; round < 2; round++) {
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
              'generationConfig': {'temperature': 0.2},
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
        );
      }

      contents.add({'role': 'model', 'parts': parts});

      final toolResponseParts = <Map<String, dynamic>>[];
      for (final callPart in functionCalls) {
        final fn = callPart['functionCall'] as Map<String, dynamic>;
        final name = (fn['name'] as String?) ?? '';
        final args = (fn['args'] as Map<String, dynamic>?) ?? const {};
        if (!usedTools.contains(name)) usedTools.add(name);
        final toolResult = executeTool(
          name,
          args,
          contextData,
          now: now,
          nameToAlias: nameToAlias,
        );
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

  ChatbotReply _askDeterministic({
    required String question,
    required ChatbotContextData contextData,
    required DateTime now,
  }) {
    final q = question.toLowerCase();
    final usedTools = <String>[];
    final sources = <String>[];

    // 1. Bias / spam / 24h check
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
      final res = executeTool('check_rating_bias', const {}, contextData, now: now);
      final flagged = res['flaggedRaters'] as List<dynamic>;
      final stale = res['staleUnreviewed24hCount'] as int;

      final ragRes = executeTool(
        'search_knowledge_and_history',
        {'query': question},
        contextData,
        now: now,
      );
      usedTools.add('search_knowledge_and_history');
      for (final d in (ragRes['documents'] as List<dynamic>)
          .whereType<Map<String, dynamic>>()) {
        sources.add((d['title'] as String?) ?? '');
      }

      final buf = StringBuffer();
      if (flagged.isEmpty) {
        buf.writeln(
          'Şu an sürekli sabit 5★ veya 1★ spam örüntüsü tespit edilmedi.',
        );
      } else {
        buf.writeln('Şüpheli puanlama örüntüsü tespit edildi:');
        for (final item in flagged.whereType<Map<String, dynamic>>()) {
          final patternLabel = item['pattern'] == 'constant_5_star'
              ? 'sürekli 5★'
              : 'sürekli 1★';
          buf.writeln(
            '• ${item['rater']}: ${item['count']} kez $patternLabel puan vermiş.',
          );
        }
      }
      if (stale > 0) {
        buf.write(
          '$stale görev 24 saattir değerlendirilmediği için varsayılan 4★ kuralı uygulanıyor.',
        );
      } else {
        buf.write(
          '24 saati aşan değerlendirilmemiş görev bulunmuyor (varsayılan yedek kural: 4★).',
        );
      }
      return ChatbotReply(
        text: buf.toString().trim(),
        usedTools: usedTools,
        retrievedSources: sources.where((s) => s.isNotEmpty).toList(),
        sourceLabel: 'Yerel Tool-Calling + RAG',
      );
    }

    // 1.5. Project / teammate recommendation based on performance + skills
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
          sourceLabel: 'Yerel Tool-Calling + RAG',
        );
      }
      final top = recs.first;
      final lines = recs
          .take(3)
          .map(
            (r) =>
                '• ${r['member']} (%${r['matchPercent']} uyum) — ${r['reason']}',
          )
          .join('\n');
      return ChatbotReply(
        text:
            'Performans puanı ve beceri uyumuna göre en güçlü öneri: ${top['member']} (%${top['matchPercent']}).\n$lines',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Tool-Calling + RAG',
      );
    }

    // 2. Suggest assignee / difficulty classification
    if (!_matchesAny(q, const ['en az', 'en çok', 'en yüksek', 'denge', 'performans', 'rehber', 'ölçek']) &&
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
          ? 'Bu görev "$diff" ($effort/5 efor) olarak sınıflandırıldı, ancak ekipte henüz üye yok.'
          : 'Bu görev "$diff" ($effort/5 efor) seviyesinde sınıflandırıldı.\n'
              'En adil aday: $member (şu ana kadar $memberEffort toplam efor yükü ile en hafif sırada).';

      return ChatbotReply(
        text: text,
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Tool-Calling + RAG',
      );
    }

    // 3. Performance rating / workload / balance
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
          sourceLabel: 'Yerel Tool-Calling + RAG',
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
            text:
                'Henüz ekip arkadaşı performans puanı verilmemiş. Ekip sekmesinden bir üyenin profiline dokunup "Performansını Puanla" ile 1-5★ verebilirsin.',
            usedTools: usedTools,
            retrievedSources: sources,
            sourceLabel: 'Yerel Tool-Calling + RAG',
          );
        }
        final top = rated.first;
        final lines = rated
            .take(4)
            .map(
              (m) =>
                  '• ${m['member']}: ${m['performanceAverage']}★ (${m['performanceRatingCount']} oy, ${m['totalEffort']} efor)',
            )
            .join('\n');
        return ChatbotReply(
          text:
              'En yüksek performans puanı ${top['member']} üyesinde (${top['performanceAverage']}★).\n$lines',
          usedTools: usedTools,
          retrievedSources: sources,
          sourceLabel: 'Yerel Tool-Calling + RAG',
        );
      }

      final top = members.first;
      final least = members.last;
      final lines = members
          .map(
            (m) =>
                '• ${m['member']}: ${m['totalEffort']} efor (${m['completedTasks']} görev, %${m['effortSharePercent']})',
          )
          .join('\n');

      return ChatbotReply(
        text:
            'Grup Denge Skoru: %$balance (Toplam $totalEffort efor).\n'
            'En çok efor: ${top['member']} (${top['totalEffort']} efor) · En az yük: ${least['member']} (${least['totalEffort']} efor).\n'
            '$lines',
        usedTools: usedTools,
        retrievedSources: sources,
        sourceLabel: 'Yerel Tool-Calling + RAG',
      );
    }

    // 4. Default RAG search over policies + task guide + history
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

    for (final d in docs) {
      final t = (d['title'] as String?) ?? '';
      if (t.isNotEmpty) sources.add(t);
    }

    final buf = StringBuffer();
    if (docs.isNotEmpty) {
      for (final d in docs) {
        buf.writeln(d['content']);
      }
    }
    if (history.isNotEmpty) {
      buf.writeln('\nİlgili son kayıtlar:');
      for (final h in history.take(3)) {
        final r = h['rating'] != null ? ' · ${h['rating']}★' : '';
        buf.writeln('• ${h['task']} — ${h['member']} (${h['effort']} efor$r)');
      }
    }

    if (buf.isEmpty) {
      usedTools.add('get_workload_summary');
      final wl = executeTool(
        'get_workload_summary',
        const {},
        contextData,
        now: now,
      );
      buf.write(
        '${contextData.workspaceName} alanında ${wl['activeTaskCount']} aktif görev, '
        '${wl['totalCompletedTasks']} tamamlanan iş ve %${wl['groupBalanceScore']} adalet dengesi var. '
        'Efor dağılımı, sıradaki görev önerisi, performans puanları veya KVKK kuralları hakkında soru sorabilirsin.',
      );
    }

    return ChatbotReply(
      text: buf.toString().trim(),
      usedTools: usedTools,
      retrievedSources: sources,
      sourceLabel: 'Yerel Tool-Calling + RAG',
    );
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }
}
