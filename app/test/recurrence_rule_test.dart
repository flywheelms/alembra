import 'package:alembra/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // January 4, 2027 is the year's first Monday.
  final monday = DateTime(2027, 1, 4, 2);

  test('the presets are Google Calendar\'s, named for the start day', () {
    expect(RecurrenceRule.presets(monday).map((r) => r.repeatLabel), [
      'Daily',
      'Weekly on Monday',
      'Monthly on the first Monday',
      'Annually on January 4',
      'Every weekday (Monday to Friday)',
    ]);
    // A Monday in a month's last seven days is its last Monday.
    expect(RecurrenceRule.monthlyDayLabel(DateTime(2026, 12, 28), MonthlyBy.weekdayOfMonth), 'the last Monday');
    expect(RecurrenceRule.monthlyDayLabel(DateTime(2026, 12, 28), MonthlyBy.dayOfMonth), 'day 28');
  });

  test('a schedule reads in one line, with its time and its end', () {
    expect(RecurrenceRule(start: monday).label, 'Daily at 2:00 AM');
    expect(
      RecurrenceRule(start: DateTime(2027, 1, 4, 14, 5), interval: 3, unit: RepeatUnit.month).label,
      'Every 3 months on day 4 at 2:05 PM',
    );
    expect(
      RecurrenceRule(start: monday, end: RepeatEnd.onDate, until: DateTime(2027, 3, 1)).label,
      'Daily at 2:00 AM, until Mar 1, 2027',
    );
    expect(RecurrenceRule(start: monday, end: RepeatEnd.afterCount, count: 5).label, 'Daily at 2:00 AM, 5 times');
  });

  test('a preset is recognized whatever the start time; a custom rule is not a preset', () {
    final daily = RecurrenceRule(start: DateTime(2027, 1, 4, 23, 15));
    expect(RecurrenceRule.presets(monday).indexWhere(daily.sameRepeat), 0);
    final custom = RecurrenceRule(start: monday, interval: 2, unit: RepeatUnit.week);
    expect(RecurrenceRule.presets(monday).indexWhere(custom.sameRepeat), -1);
  });

  group('the next run', () {
    test('daily', () {
      final r = RecurrenceRule(start: monday);
      expect(r.nextAfter(DateTime(2027, 1, 1)), monday);
      expect(r.nextAfter(DateTime(2027, 1, 4, 3)), DateTime(2027, 1, 5, 2));
    });

    test('every two weeks, on Monday and Thursday', () {
      final r = RecurrenceRule(
        start: monday,
        interval: 2,
        unit: RepeatUnit.week,
        weekdays: {DateTime.monday, DateTime.thursday},
      );
      expect(r.nextAfter(DateTime(2027, 1, 5)), DateTime(2027, 1, 7, 2));
      expect(r.nextAfter(DateTime(2027, 1, 8)), DateTime(2027, 1, 18, 2));
    });

    test('every weekday skips the weekend', () {
      final friday = DateTime(2027, 1, 8, 2);
      final r = RecurrenceRule(start: friday, unit: RepeatUnit.week, weekdays: RecurrenceRule.weekdaysMonToFri);
      expect(r.nextAfter(DateTime(2027, 1, 8, 3)), DateTime(2027, 1, 11, 2));
    });

    test('monthly on the first Monday, the last Monday, or day 31', () {
      final first = RecurrenceRule(start: monday, unit: RepeatUnit.month, monthlyBy: MonthlyBy.weekdayOfMonth);
      expect(first.nextAfter(DateTime(2027, 1, 5)), DateTime(2027, 2, 1, 2));
      final last = RecurrenceRule(
        start: DateTime(2026, 12, 28, 2),
        unit: RepeatUnit.month,
        monthlyBy: MonthlyBy.weekdayOfMonth,
      );
      expect(last.nextAfter(DateTime(2026, 12, 29)), DateTime(2027, 1, 25, 2));
      final day31 = RecurrenceRule(start: DateTime(2027, 1, 31, 2), unit: RepeatUnit.month);
      expect(day31.nextAfter(DateTime(2027, 2, 1)), DateTime(2027, 3, 31, 2));
    });

    test('annually', () {
      final r = RecurrenceRule(start: monday, unit: RepeatUnit.year);
      expect(r.nextAfter(DateTime(2027, 2, 1)), DateTime(2028, 1, 4, 2));
    });

    test('none once the schedule has ended', () {
      final after3 = RecurrenceRule(start: monday, end: RepeatEnd.afterCount, count: 3);
      expect(after3.nextAfter(DateTime(2027, 1, 5, 3)), DateTime(2027, 1, 6, 2));
      expect(after3.nextAfter(DateTime(2027, 1, 6, 3)), isNull);
      final until = RecurrenceRule(start: monday, end: RepeatEnd.onDate, until: DateTime(2027, 1, 5));
      expect(until.nextAfter(DateTime(2027, 1, 4, 3)), DateTime(2027, 1, 5, 2));
      expect(until.nextAfter(DateTime(2027, 1, 5, 3)), isNull);
    });
  });

  test('a rule and a training run survive storage; damaged values fall back to defaults', () {
    final r = RecurrenceRule(
      start: monday,
      interval: 2,
      unit: RepeatUnit.month,
      monthlyBy: MonthlyBy.weekdayOfMonth,
      end: RepeatEnd.onDate,
      until: DateTime(2027, 6, 30),
    );
    final back = RecurrenceRule.fromJson(r.toJson(), now: monday);
    expect(back.label, r.label);
    expect(back.sameRepeat(r), isTrue);

    final odd = RecurrenceRule.fromJson({
      'unit': 'fortnight',
      'interval': 0,
      'weekdays': [9],
    }, now: monday);
    expect(odd.unit, RepeatUnit.day);
    expect(odd.interval, 1);
    expect(odd.start, DateTime(2027, 1, 5, 2));

    final run = TrainingRun(at: monday, oldestTurnAt: DateTime(2026, 12, 1), newestTurnAt: DateTime(2027, 1, 3));
    final runBack = TrainingRun.fromJson(run.toJson())!;
    expect([runBack.at, runBack.oldestTurnAt, runBack.newestTurnAt], [run.at, run.oldestTurnAt, run.newestTurnAt]);
    expect(TrainingRun.fromJson({'at': 'never'}), isNull);
  });
}
