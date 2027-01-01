class TaskEffortAssessment {
  const TaskEffortAssessment({
    required this.effort,
    required this.difficultyLabel,
    required this.suggestedCategory,
    required this.reason,
  });

  final int effort;
  final String difficultyLabel;
  final String suggestedCategory;
  final String reason;
}

TaskEffortAssessment analyzeTaskEffort(String title) {
  final t = title.toLowerCase().trim();
  final category = _inferCategory(t);

  if (_containsAny(t, const [
    'deep clean',
    'derinlemesine',
    'derin temizlik',
    'ağır temizlik',
    'taşıma',
    'mobilya taşı',
    'mimari',
    'architecture',
    'veritabanı',
    'database',
    'sql',
    'entegrasyon',
    'integration',
    'backend',
    'deploy',
    'yayınla',
    'full stack',
    'güvenlik kural',
  ])) {
    return TaskEffortAssessment(
      effort: 5,
      difficultyLabel: effortDifficultyLabel(5),
      suggestedCategory: category,
      reason: 'Yüksek zaman ve odak gerektiren kapsamlı görev',
    );
  }

  if (_containsAny(t, const [
    'mutfak',
    'mutfa',
    'kitchen',
    'banyo',
    'bathroom',
    'tuvalet',
    'fırın',
    'oven',
    'buzdolabı',
    'fridge',
    'cam sil',
    'detaylı temizlik',
    'yemek yap',
    'yemek pişir',
    'araştırma',
    'research',
    'rapor',
    'report',
    'tasarım',
    'design',
    'ui/ux',
    'figma',
    'prototip',
    'kodlama',
    'flutter',
    'firebase',
    'implement',
    'api',
    'hata düzelt',
    'bug fix',
  ])) {
    return TaskEffortAssessment(
      effort: 4,
      difficultyLabel: effortDifficultyLabel(4),
      suggestedCategory: category,
      reason: 'Detaylı emek gerektiren yüksek eforlu görev',
    );
  }

  if (_containsAny(t, const [
    'çöp',
    'trash',
    'garbage',
    'geri dönüşüm',
    'recycling',
    'notları',
    'özet',
    'duyuru',
    'mail',
    'e-posta',
    'check-in',
    'kısa not',
    'fatura öde',
    'su al',
    'ekmek al',
  ])) {
    return TaskEffortAssessment(
      effort: 1,
      difficultyLabel: effortDifficultyLabel(1),
      suggestedCategory: category,
      reason: 'Kısa sürede tamamlanabilen hafif görev',
    );
  }

  if (_containsAny(t, const [
    'bulaşık',
    'dish',
    'çamaşır',
    'laundry',
    'ütü',
    'süpür',
    'vacuum',
    'paspas',
    'mop',
    'slayt',
    'sunum',
    'slide',
    'kontrol',
    'review',
    'pr ',
    'test',
    'doküman',
    'düzenle',
    'topla',
  ])) {
    return TaskEffortAssessment(
      effort: 2,
      difficultyLabel: effortDifficultyLabel(2),
      suggestedCategory: category,
      reason: 'Rutin, düşük-orta eforlu görev',
    );
  }

  return TaskEffortAssessment(
    effort: 3,
    difficultyLabel: effortDifficultyLabel(3),
    suggestedCategory: category,
    reason: 'Standart orta seviye görev',
  );
}

int suggestTaskEffort(String title) => analyzeTaskEffort(title).effort;

String _inferCategory(String t) {
  if (_containsAny(t, const [
    'market',
    'alışveriş',
    'manav',
    'fatura',
    'su al',
    'ekmek',
    'grocery',
    'shopping',
  ])) {
    return 'Alışveriş';
  }
  if (_containsAny(t, const [
    'api',
    'backend',
    'frontend',
    'flutter',
    'firebase',
    'kod',
    'pr ',
    'rapor',
    'sunum',
    'slayt',
    'tasarım',
    'ui/ux',
    'figma',
    'veritabanı',
    'mimari',
    'test',
    'deploy',
    'bug',
    'sprint',
    'proje',
    'doküman',
  ])) {
    return 'Proje';
  }
  if (_containsAny(t, const [
    'çöp',
    'bulaşık',
    'mutfak',
    'mutfa',
    'banyo',
    'tuvalet',
    'fırın',
    'buzdolabı',
    'çamaşır',
    'süpür',
    'paspas',
    'temiz',
    'yemek',
    'ütü',
    'cam',
    'oda',
    'salon',
  ])) {
    return 'Ev İşi';
  }
  return 'Genel';
}

bool _containsAny(String text, List<String> keywords) =>
    keywords.any((keyword) => text.contains(keyword));

String effortDifficultyLabel(int effort) {
  if (effort <= 2) return 'Kolay';
  if (effort == 3) return 'Orta';
  return 'Zor';
}

/// Returns a concise human-readable due-date badge label (e.g., "Bugün son gün",
/// "Yarın", "3 gün kaldı", or "2 gün gecikti").
String formatTaskDueStatus(DateTime dueDate, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final target = DateTime(dueDate.year, dueDate.month, dueDate.day);
  final diffDays = target.difference(today).inDays;

  if (diffDays < 0) {
    final overdueDays = -diffDays;
    return '$overdueDays gün gecikti';
  }
  if (diffDays == 0) return 'Bugün son gün';
  if (diffDays == 1) return 'Yarın';
  if (diffDays <= 7) return '$diffDays gün kaldı';
  return '${dueDate.day.toString().padLeft(2, '0')}.${dueDate.month.toString().padLeft(2, '0')}';
}

/// Immutable summary of task due-date urgency counts across a schedule.
class TaskScheduleSummary {
  const TaskScheduleSummary({
    required this.overdueCount,
    required this.dueTodayCount,
    required this.upcomingWeekCount,
  });

  final int overdueCount;
  final int dueTodayCount;
  final int upcomingWeekCount;

  bool get hasUrgent => overdueCount > 0 || dueTodayCount > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaskScheduleSummary &&
          runtimeType == other.runtimeType &&
          overdueCount == other.overdueCount &&
          dueTodayCount == other.dueTodayCount &&
          upcomingWeekCount == other.upcomingWeekCount;

  @override
  int get hashCode =>
      Object.hash(overdueCount, dueTodayCount, upcomingWeekCount);

  @override
  String toString() =>
      'TaskScheduleSummary(overdueCount: $overdueCount, dueTodayCount: $dueTodayCount, upcomingWeekCount: $upcomingWeekCount)';
}

/// Summarizes [dueDates] into overdue, due-today, and upcoming-week (1–7 days)
/// counts relative to [now] (defaults to [DateTime.now]).
///
/// Null entries are ignored and dates are normalized to UTC calendar days so
/// DST transitions never cause off-by-one errors.
TaskScheduleSummary summarizeTaskSchedule(
  Iterable<DateTime?> dueDates, {
  DateTime? now,
}) {
  final today = _normalizeUtcDay(now ?? DateTime.now());
  var overdueCount = 0;
  var dueTodayCount = 0;
  var upcomingWeekCount = 0;

  for (final dueDate in dueDates) {
    if (dueDate == null) continue;
    final diffDays = _normalizeUtcDay(dueDate).difference(today).inDays;

    if (diffDays < 0) {
      overdueCount++;
    } else if (diffDays == 0) {
      dueTodayCount++;
    } else if (diffDays <= 7) {
      upcomingWeekCount++;
    }
  }

  return TaskScheduleSummary(
    overdueCount: overdueCount,
    dueTodayCount: dueTodayCount,
    upcomingWeekCount: upcomingWeekCount,
  );
}

DateTime _normalizeUtcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);
