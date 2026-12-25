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
