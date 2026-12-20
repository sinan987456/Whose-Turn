import 'package:flutter_test/flutter_test.dart';
import 'package:sira_kimde/task_effort.dart';

void main() {
  test('suggests effort from task keywords and uses a moderate default', () {
    expect(suggestTaskEffort('Çöpleri çıkar'), 1);
    expect(suggestTaskEffort('Take out the trash'), 1);
    expect(suggestTaskEffort('Bulaşıkları yıka'), 2);
    expect(suggestTaskEffort('Ortak alanı temizle'), 3);
    expect(suggestTaskEffort('Mutfağı temizle'), 4);
    expect(suggestTaskEffort('Clean kitchen'), 4);
    expect(suggestTaskEffort('Derinlemesine temizlik'), 5);
    expect(suggestTaskEffort('Toplantı notlarını özetle'), 1);
    expect(suggestTaskEffort('Sunum slaytlarını kontrol et'), 2);
    expect(suggestTaskEffort('UI/UX tasarım ve araştırma'), 4);
    expect(suggestTaskEffort('Backend API entegrasyon'), 5);
  });
}
