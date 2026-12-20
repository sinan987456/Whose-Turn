int suggestTaskEffort(String title) {
  final normalizedTitle = title.toLowerCase();

  if (_containsAny(normalizedTitle, const [
    'deep clean',
    'derinlemesine',
    'ağır temizlik',
    'taşıma',
    'mobilya taşı',
    'mimari',
    'architecture',
    'veritabanı',
    'database',
    'entegrasyon',
    'integration',
    'backend',
    'deploy',
    'full stack',
  ])) {
    return 5;
  }
  if (_containsAny(normalizedTitle, const [
    'mutfak',
    'mutfa',
    'kitchen',
    'banyo',
    'bathroom',
    'fırın',
    'oven',
    'buzdolabı',
    'fridge',
    'detaylı temizlik',
    'araştırma',
    'research',
    'rapor',
    'report',
    'tasarım',
    'design',
    'ui/ux',
    'prototip',
    'kodlama',
    'implement',
    'api',
  ])) {
    return 4;
  }
  if (_containsAny(normalizedTitle, const [
    'çöp',
    'trash',
    'garbage',
    'geri dönüşüm',
    'recycling',
    'notları',
    'özet',
    'duyuru',
    'mail',
    'check-in',
    'kısa not',
  ])) {
    return 1;
  }
  if (_containsAny(normalizedTitle, const [
    'bulaşık',
    'dish',
    'çamaşır',
    'laundry',
    'süpür',
    'vacuum',
    'paspas',
    'mop',
    'slayt',
    'sunum',
    'slide',
    'kontrol',
    'review',
    'test',
    'doküman',
    'düzenle',
  ])) {
    return 2;
  }
  return 3;
}

bool _containsAny(String text, List<String> keywords) =>
    keywords.any((keyword) => text.contains(keyword));

String effortDifficultyLabel(int effort) {
  if (effort <= 2) return 'Kolay';
  if (effort == 3) return 'Orta';
  return 'Zor';
}
