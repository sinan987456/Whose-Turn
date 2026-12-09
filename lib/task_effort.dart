int suggestTaskEffort(String title) {
  final normalizedTitle = title.toLowerCase();

  if (_containsAny(normalizedTitle, const [
    'deep clean',
    'derinlemesine',
    'ağır temizlik',
    'taşıma',
    'mobilya taşı',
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
  ])) {
    return 4;
  }
  if (_containsAny(normalizedTitle, const [
    'çöp',
    'trash',
    'garbage',
    'geri dönüşüm',
    'recycling',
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
  ])) {
    return 2;
  }
  return 3;
}

bool _containsAny(String text, List<String> keywords) =>
    keywords.any((keyword) => text.contains(keyword));
