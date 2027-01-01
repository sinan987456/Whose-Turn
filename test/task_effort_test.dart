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

  test('formatTaskDueStatus returns clear overdue, today, tomorrow, and upcoming labels', () {
    final now = DateTime(2027, 1, 1, 12, 0);
    expect(formatTaskDueStatus(DateTime(2026, 12, 30), now: now), '2 gün gecikti');
    expect(formatTaskDueStatus(DateTime(2027, 1, 1), now: now), 'Bugün son gün');
    expect(formatTaskDueStatus(DateTime(2027, 1, 2), now: now), 'Yarın');
    expect(formatTaskDueStatus(DateTime(2027, 1, 5), now: now), '4 gün kaldı');
    expect(formatTaskDueStatus(DateTime(2027, 1, 20), now: now), '20.01');
  });
}
