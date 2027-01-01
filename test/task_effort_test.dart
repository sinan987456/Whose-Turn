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

  test('summarizeTaskSchedule returns zeroed summary for empty and all-null lists', () {
    final now = DateTime(2027, 1, 10, 12, 0);
    const expected = TaskScheduleSummary(
      overdueCount: 0,
      dueTodayCount: 0,
      upcomingWeekCount: 0,
    );

    final emptySummary = summarizeTaskSchedule(const <DateTime?>[], now: now);
    expect(emptySummary, expected);
    expect(emptySummary.hasUrgent, isFalse);

    final allNullSummary = summarizeTaskSchedule(
      const [null, null, null],
      now: now,
    );
    expect(allNullSummary, expected);
    expect(allNullSummary.hasUrgent, isFalse);
  });

  test('summarizeTaskSchedule handles midnight boundary and time-of-day invariance', () {
    final now = DateTime(2027, 1, 10, 23, 59, 59);
    final summary = summarizeTaskSchedule([
      DateTime(2027, 1, 9, 23, 59, 59),
      DateTime(2027, 1, 10, 0, 0, 0),
      DateTime(2027, 1, 11, 0, 0, 0),
    ], now: now);

    expect(
      summary,
      const TaskScheduleSummary(
        overdueCount: 1,
        dueTodayCount: 1,
        upcomingWeekCount: 1,
      ),
    );
    expect(summary.hasUrgent, isTrue);
  });

  test('summarizeTaskSchedule counts 1..7 day window and ignores dates beyond 7 days', () {
    final now = DateTime(2027, 1, 10, 12, 0);
    final summary = summarizeTaskSchedule([
      DateTime(2027, 1, 11, 9, 0), // +1 day
      DateTime(2027, 1, 17, 23, 59), // +7 days
      DateTime(2027, 1, 18, 0, 0), // +8 days (ignored)
      DateTime(2027, 2, 1, 12, 0), // +22 days (ignored)
    ], now: now);

    expect(
      summary,
      const TaskScheduleSummary(
        overdueCount: 0,
        dueTodayCount: 0,
        upcomingWeekCount: 2,
      ),
    );
    expect(summary.hasUrgent, isFalse);
  });

  test('summarizeTaskSchedule summarizes mixed list with nulls and supports value equality', () {
    final now = DateTime(2027, 1, 10, 15, 30);
    final summary = summarizeTaskSchedule([
      null,
      DateTime(2027, 1, 5), // overdue
      DateTime(2027, 1, 9), // overdue
      DateTime(2027, 1, 10, 8, 0), // due today
      null,
      DateTime(2027, 1, 13), // +3 days
      DateTime(2027, 1, 17), // +7 days
      DateTime(2027, 1, 25), // +15 days (ignored)
    ], now: now);

    const expected = TaskScheduleSummary(
      overdueCount: 2,
      dueTodayCount: 1,
      upcomingWeekCount: 2,
    );
    expect(summary, expected);
    expect(summary == expected, isTrue);
    expect(summary.hashCode, expected.hashCode);
    expect(summary.hasUrgent, isTrue);
    expect(
      summary ==
          const TaskScheduleSummary(
            overdueCount: 1,
            dueTodayCount: 1,
            upcomingWeekCount: 2,
          ),
      isFalse,
    );
  });
}
