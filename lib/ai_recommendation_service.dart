import 'dart:math';

class TeammateCandidate {
  const TeammateCandidate({
    required this.name,
    this.role = 'Üye',
    this.skills = const <String>[],
    this.averageRating,
    this.ratingCount = 0,
    this.completedTasks = 0,
    this.totalEffort = 0,
    this.isOnLeave = false,
  });

  final String name;
  final String role;
  final List<String> skills;
  final double? averageRating;
  final int ratingCount;
  final int completedTasks;
  final int totalEffort;
  final bool isOnLeave;
}

class TeammateRecommendation {
  const TeammateRecommendation({
    required this.candidate,
    required this.score,
    required this.matchPercent,
    required this.matchedSkills,
    required this.reason,
  });

  final TeammateCandidate candidate;
  final double score;
  final int matchPercent;
  final List<String> matchedSkills;
  final String reason;
}

class ProjectCandidate {
  const ProjectCandidate({
    required this.id,
    required this.name,
    required this.categoryLabel,
    this.description = '',
    this.lookingFor = const <String>[],
    this.memberCount = 1,
    this.teamAverageRating,
  });

  final String id;
  final String name;
  final String categoryLabel;
  final String description;
  final List<String> lookingFor;
  final int memberCount;
  final double? teamAverageRating;
}

class ProjectRecommendation {
  const ProjectRecommendation({
    required this.project,
    required this.score,
    required this.matchPercent,
    required this.matchedSkills,
    required this.reason,
  });

  final ProjectCandidate project;
  final double score;
  final int matchPercent;
  final List<String> matchedSkills;
  final String reason;
}

/// Ranks teammates and open projects by combining skill/role relevance with
/// Bayesian-smoothed peer performance ratings and verified activity.
///
/// High-rated, skill-relevant teammates naturally surface at the top across
/// projects, while unrated newcomers with matching skills remain discoverable.
class AiRecommendationService {
  const AiRecommendationService._();

  static const double _priorRating = 3.5;
  static const double _priorWeight = 2.0;

  static const Map<String, List<String>> _skillSynonyms = {
    'mobil': ['flutter', 'dart', 'android', 'ios'],
    'frontend': ['flutter', 'ui/ux', 'arayüz', 'web'],
    'backend': ['api', 'firebase', 'veritabanı', 'sunucu', 'sql'],
    'tasarım': ['ui/ux', 'figma', 'design', 'arayüz'],
    'ev': ['temizlik', 'mutfak', 'banyo', 'alışveriş'],
    'proje': ['rapor', 'sunum', 'test', 'kodlama'],
  };

  static bool _skillMatches(String candidateSkill, String need) {
    if (candidateSkill.contains(need) || need.contains(candidateSkill)) {
      return true;
    }
    for (final entry in _skillSynonyms.entries) {
      final group = [entry.key, ...entry.value];
      final needInGroup = group.any((g) => need.contains(g) || g.contains(need));
      final candInGroup = group.any(
        (g) => candidateSkill.contains(g) || g.contains(candidateSkill),
      );
      if (needInGroup && candInGroup) return true;
    }
    return false;
  }

  static double smoothedRating(double? average, int count) {
    if (average == null || count <= 0) return _priorRating;
    return ((average * count) + (_priorRating * _priorWeight)) /
        (count + _priorWeight);
  }

  static List<TeammateRecommendation> rankTeammatesForProject({
    required List<TeammateCandidate> candidates,
    List<String> neededSkills = const <String>[],
    String projectTopic = '',
  }) {
    final normalizedNeeds = neededSkills
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toList();
    final topicLower = projectTopic.trim().toLowerCase();

    final results = <TeammateRecommendation>[];

    for (final c in candidates) {
      final candidateSkills = c.skills
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();
      final roleLower = c.role.toLowerCase();

      // 1) Relevance score (0..50) with synonym support
      final matched = <String>[];
      for (final need in normalizedNeeds) {
        final hitSkill = candidateSkills.any((sk) => _skillMatches(sk, need));
        final hitRole = _skillMatches(roleLower, need);
        if (hitSkill || hitRole) {
          matched.add(need);
        }
      }
      var topicHit = false;
      if (topicLower.isNotEmpty) {
        topicHit =
            candidateSkills.any((sk) => _skillMatches(sk, topicLower)) ||
            (roleLower.length >= 3 && _skillMatches(roleLower, topicLower));
      }

      double relevanceScore;
      if (normalizedNeeds.isEmpty) {
        relevanceScore = topicHit ? 42.0 : 25.0;
      } else {
        relevanceScore = (matched.length / normalizedNeeds.length) * 50.0;
        if (topicHit && relevanceScore < 50.0) {
          relevanceScore = min(50.0, relevanceScore + 8.0);
        }
      }

      // 2) Bayesian-smoothed performance rating score (0..35)
      final bayesian = smoothedRating(c.averageRating, c.ratingCount);
      final ratingScore = ((bayesian - 1.0) / 4.0).clamp(0.0, 1.0) * 35.0;

      // 3) Verified activity / reliability bonus (0..15)
      final activityScore = min(
        15.0,
        (c.completedTasks * 1.8) + (c.totalEffort * 0.4),
      );

      // 4) Availability adjustment: penalize on-leave members so active teammates rank first
      final leavePenalty = c.isOnLeave ? 30.0 : 0.0;
      final totalScore = max(
        0.0,
        relevanceScore + ratingScore + activityScore - leavePenalty,
      );
      final matchPercent = totalScore.round().clamp(15, 99);

      final reasons = <String>[];
      if (c.isOnLeave) {
        reasons.add('İzinli');
      }
      if (c.averageRating != null && c.ratingCount > 0) {
        reasons.add(
          '${c.averageRating!.toStringAsFixed(1)}★ (${c.ratingCount} oy)',
        );
      } else {
        reasons.add('Yeni üye');
      }
      if (matched.isNotEmpty) {
        reasons.add('${matched.length} beceri eşleşiyor');
      } else if (topicHit) {
        reasons.add('Alan uyumlu');
      }
      if (c.completedTasks > 0) {
        reasons.add('${c.completedTasks} görev');
      }

      results.add(
        TeammateRecommendation(
          candidate: c,
          score: totalScore,
          matchPercent: matchPercent,
          matchedSkills: matched,
          reason: reasons.join(' · '),
        ),
      );
    }

    results.sort((a, b) {
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      final ratingCmp = (b.candidate.averageRating ?? 0).compareTo(
        a.candidate.averageRating ?? 0,
      );
      if (ratingCmp != 0) return ratingCmp;
      return a.candidate.name.compareTo(b.candidate.name);
    });
    return results;
  }

  static List<ProjectRecommendation> rankProjectsForUser({
    required List<ProjectCandidate> projects,
    List<String> userSkills = const <String>[],
    String userRole = '',
  }) {
    final normalizedSkills = userSkills
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toList();
    final roleLower = userRole.trim().toLowerCase();

    final results = <ProjectRecommendation>[];

    for (final p in projects) {
      final hay =
          '${p.name} ${p.categoryLabel} ${p.description} ${p.lookingFor.join(' ')}'
              .toLowerCase();
      final matched = <String>[];

      for (final sk in normalizedSkills) {
        if (hay.contains(sk)) {
          matched.add(sk);
        }
      }
      final roleMatched = roleLower.length >= 3 && hay.contains(roleLower);

      // 1) Skill & role alignment (0..55)
      double fitScore = 24.0;
      if (normalizedSkills.isNotEmpty) {
        fitScore = 18.0 + ((matched.length / normalizedSkills.length) * 37.0);
      }
      if (roleMatched) {
        fitScore = min(55.0, fitScore + 12.0);
      }

      // 2) Team quality / average rating (0..30)
      final teamRating = p.teamAverageRating ?? _priorRating;
      final qualityScore = ((teamRating - 1.0) / 4.0).clamp(0.0, 1.0) * 30.0;

      // 3) Active team size bonus (0..15)
      final sizeScore = min(15.0, p.memberCount * 3.0);

      final total = fitScore + qualityScore + sizeScore;
      final matchPercent = total.round().clamp(25, 99);

      final reasons = <String>[];
      if (matched.isNotEmpty) {
        reasons.add('Eşleşen beceri: ${matched.take(2).join(', ')}');
      } else if (roleMatched) {
        reasons.add('Rolünle uyumlu');
      } else if (p.lookingFor.isNotEmpty) {
        reasons.add('Aranan: ${p.lookingFor.take(2).join(', ')}');
      } else {
        reasons.add(p.categoryLabel);
      }
      if (p.teamAverageRating != null) {
        reasons.add('${p.teamAverageRating!.toStringAsFixed(1)}★ ekip puanı');
      }

      results.add(
        ProjectRecommendation(
          project: p,
          score: total,
          matchPercent: matchPercent,
          matchedSkills: matched,
          reason: reasons.join(' · '),
        ),
      );
    }

    results.sort((a, b) => b.score.compareTo(a.score));
    return results;
  }
}
