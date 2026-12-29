/// Training Pipelines: how, when and on what data each trained model is
/// trained (D84). There is one pipeline per trained model, held on the model
/// itself: its [TrainingMode](models.dart), its [RecurrenceRule] when it is
/// trained periodically, the tags that select its data, and its last
/// [TrainingRun].
library;

/// What a periodic schedule repeats by, as Google Calendar's custom
/// recurrence names it.
enum RepeatUnit { day, week, month, year }

extension RepeatUnitLabel on RepeatUnit {
  /// The unit after "Repeat every N", singular or plural.
  String label(int n) => switch (this) {
    RepeatUnit.day => n == 1 ? 'day' : 'days',
    RepeatUnit.week => n == 1 ? 'week' : 'weeks',
    RepeatUnit.month => n == 1 ? 'month' : 'months',
    RepeatUnit.year => n == 1 ? 'year' : 'years',
  };
}

/// How a monthly schedule picks its day: the same date ("Monthly on day 28")
/// or the same weekday of the month ("Monthly on the fourth Monday").
enum MonthlyBy { dayOfMonth, weekdayOfMonth }

/// When a periodic schedule stops.
enum RepeatEnd { never, onDate, afterCount }

/// A recurring schedule shaped like Google Calendar's recurring event: it
/// starts at [start] (date and time of day), repeats every [interval]
/// [unit]s, on [weekdays] when weekly, and ends never, on [until] or after
/// [count] runs.
class RecurrenceRule {
  RecurrenceRule({
    required this.start,
    this.interval = 1,
    this.unit = RepeatUnit.day,
    Set<int>? weekdays,
    this.monthlyBy = MonthlyBy.dayOfMonth,
    this.end = RepeatEnd.never,
    this.until,
    this.count = 10,
  }) : weekdays = weekdays == null || weekdays.isEmpty ? {start.weekday} : {...weekdays};

  /// The first run, and the time of day every run starts.
  final DateTime start;

  /// Repeat every this many [unit]s; at least 1.
  final int interval;
  final RepeatUnit unit;

  /// For a weekly schedule: the days it runs, [DateTime.monday] to
  /// [DateTime.sunday]. Never empty: defaults to [start]'s weekday.
  final Set<int> weekdays;

  /// For a monthly schedule: which day of the month.
  final MonthlyBy monthlyBy;

  final RepeatEnd end;

  /// The last day it may run, when [end] is [RepeatEnd.onDate].
  final DateTime? until;

  /// How many runs, when [end] is [RepeatEnd.afterCount].
  final int count;

  /// Training runs at night by default: 2:00 AM tomorrow, every day.
  factory RecurrenceRule.nightly(DateTime now) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 2);
    return RecurrenceRule(start: tomorrow);
  }

  RecurrenceRule copyWith({
    DateTime? start,
    int? interval,
    RepeatUnit? unit,
    Set<int>? weekdays,
    MonthlyBy? monthlyBy,
    RepeatEnd? end,
    DateTime? until,
    int? count,
  }) => RecurrenceRule(
    start: start ?? this.start,
    interval: interval ?? this.interval,
    unit: unit ?? this.unit,
    weekdays: weekdays ?? this.weekdays,
    monthlyBy: monthlyBy ?? this.monthlyBy,
    end: end ?? this.end,
    until: until ?? this.until,
    count: count ?? this.count,
  );

  // ── Google Calendar's presets ──────────────────────────────────────────

  /// The presets Google Calendar offers for an event starting on [start]'s
  /// day, in its order: Daily, Weekly on Monday, Monthly on the fourth
  /// Monday, Annually on December 28, Every weekday (Monday to Friday).
  static List<RecurrenceRule> presets(DateTime start) => [
    RecurrenceRule(start: start),
    RecurrenceRule(start: start, unit: RepeatUnit.week),
    RecurrenceRule(start: start, unit: RepeatUnit.month, monthlyBy: MonthlyBy.weekdayOfMonth),
    RecurrenceRule(start: start, unit: RepeatUnit.year),
    RecurrenceRule(start: start, unit: RepeatUnit.week, weekdays: weekdaysMonToFri),
  ];

  static const weekdaysMonToFri = {
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  };

  /// Whether this rule repeats the same way as [other], whatever its start
  /// time: how a preset is recognized.
  bool sameRepeat(RecurrenceRule other) =>
      interval == other.interval &&
      unit == other.unit &&
      (unit != RepeatUnit.week || _sameSet(weekdays, other.weekdays)) &&
      (unit != RepeatUnit.month || monthlyBy == other.monthlyBy) &&
      end == other.end &&
      (end != RepeatEnd.onDate || _sameDay(until, other.until)) &&
      (end != RepeatEnd.afterCount || count == other.count);

  // ── Describing it, as Google Calendar does ─────────────────────────────

  /// How often it repeats, such as "Daily", "Every 2 weeks on Monday,
  /// Thursday", "Monthly on the fourth Monday" or "Every weekday (Monday to
  /// Friday)", then when it ends, if it does.
  String get repeatLabel => '$_base$_ending';

  /// The whole schedule in one line, such as "Daily at 2:00 AM" or "Weekly
  /// on Monday at 1:30 AM, 6 times".
  String get label => '$_base at ${formatTime(start)}$_ending';

  String get _base {
    final every = interval == 1;
    return switch (unit) {
      RepeatUnit.day => every ? 'Daily' : 'Every $interval days',
      RepeatUnit.week =>
        every && _sameSet(weekdays, weekdaysMonToFri)
            ? 'Every weekday (Monday to Friday)'
            : '${every ? 'Weekly' : 'Every $interval weeks'} on ${_weekdayList(weekdays)}',
      RepeatUnit.month => '${every ? 'Monthly' : 'Every $interval months'} on ${monthlyDayLabel(start, monthlyBy)}',
      RepeatUnit.year =>
        '${every ? 'Annually' : 'Every $interval years'} on ${monthNames[start.month - 1]} ${start.day}',
    };
  }

  String get _ending => switch (end) {
    RepeatEnd.never => '',
    RepeatEnd.onDate => ', until ${formatDate(until ?? start)}',
    RepeatEnd.afterCount => ', $count times',
  };

  /// The day a monthly schedule starting on [d] runs: "day 28", or "the
  /// fourth Monday" ("the last Monday" in a month's last seven days).
  static String monthlyDayLabel(DateTime d, MonthlyBy by) {
    if (by == MonthlyBy.dayOfMonth) return 'day ${d.day}';
    final nth = _isLastWeek(d) ? 'last' : _ordinals[(d.day - 1) ~/ 7];
    return 'the $nth ${weekdayNames[d.weekday - 1]}';
  }

  // ── When it runs next ──────────────────────────────────────────────────

  /// The first run strictly after [after], or null once the schedule has
  /// ended.
  DateTime? nextAfter(DateTime after) {
    var n = 0;
    for (final t in _occurrences()) {
      n++;
      if (end == RepeatEnd.afterCount && n > count) return null;
      if (end == RepeatEnd.onDate && until != null && _dayOf(t).isAfter(_dayOf(until!))) return null;
      if (t.isAfter(after)) return t;
      if (n > 100000) return null;
    }
    return null;
  }

  Iterable<DateTime> _occurrences() sync* {
    final s = start;
    final step = interval < 1 ? 1 : interval;
    switch (unit) {
      case RepeatUnit.day:
        for (var i = 0; ; i += step) {
          yield DateTime(s.year, s.month, s.day + i, s.hour, s.minute);
        }
      case RepeatUnit.week:
        // Weeks start on Sunday, as in Google Calendar.
        final weekStart = DateTime(s.year, s.month, s.day - s.weekday % 7);
        final days = weekdays.map((w) => w % 7).toList()..sort();
        for (var w = 0; ; w += step) {
          for (final d in days) {
            final t = DateTime(weekStart.year, weekStart.month, weekStart.day + w * 7 + d, s.hour, s.minute);
            if (!t.isBefore(s)) yield t;
          }
        }
      case RepeatUnit.month:
        for (var m = 0; ; m += step) {
          final t = _monthly(s.year, s.month + m);
          if (t != null && !t.isBefore(s)) yield t;
        }
      case RepeatUnit.year:
        for (var y = 0; ; y += step) {
          final t = DateTime(s.year + y, s.month, s.day, s.hour, s.minute);
          // February 29 runs only in leap years.
          if (t.month == s.month) yield t;
        }
    }
  }

  /// This schedule's day in the month [month] of [year] (month may run past
  /// 12), or null when that month has no such day.
  DateTime? _monthly(int year, int month) {
    final first = DateTime(year, month);
    if (monthlyBy == MonthlyBy.dayOfMonth) {
      final t = DateTime(first.year, first.month, start.day, start.hour, start.minute);
      return t.month == first.month ? t : null;
    }
    final offset = (start.weekday - first.weekday) % 7;
    if (_isLastWeek(start)) {
      final last = DateTime(first.year, first.month + 1, 0);
      final back = (last.weekday - start.weekday) % 7;
      return DateTime(last.year, last.month, last.day - back, start.hour, start.minute);
    }
    final day = 1 + offset + 7 * ((start.day - 1) ~/ 7);
    final t = DateTime(first.year, first.month, day, start.hour, start.minute);
    return t.month == first.month ? t : null;
  }

  // ── Storage ────────────────────────────────────────────────────────────

  Map<String, Object?> toJson() => {
    'start': start.toIso8601String(),
    'interval': interval,
    'unit': unit.name,
    'weekdays': (weekdays.toList()..sort()),
    'monthlyBy': monthlyBy.name,
    'end': end.name,
    if (until != null) 'until': until!.toIso8601String(),
    'count': count,
  };

  /// Reads a stored rule; anything missing or unknown falls back to the
  /// default, so a damaged document still opens.
  static RecurrenceRule fromJson(Map<String, Object?> j, {required DateTime now}) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    final start = DateTime.tryParse(j['start'] as String? ?? '') ?? RecurrenceRule.nightly(now).start;
    return RecurrenceRule(
      start: start,
      interval: (j['interval'] as num?)?.toInt().clamp(1, 999) ?? 1,
      unit: pick(RepeatUnit.values, j['unit'], RepeatUnit.day),
      weekdays: {
        for (final w in (j['weekdays'] as List?) ?? const [])
          if (w is num && w >= 1 && w <= 7) w.toInt(),
      },
      monthlyBy: pick(MonthlyBy.values, j['monthlyBy'], MonthlyBy.dayOfMonth),
      end: pick(RepeatEnd.values, j['end'], RepeatEnd.never),
      until: DateTime.tryParse(j['until'] as String? ?? ''),
      count: (j['count'] as num?)?.toInt().clamp(1, 999) ?? 10,
    );
  }
}

/// A model's last training run: when it ran, and the span of the data dates
/// of what it trained on (null when it had none). A pair's data date is when
/// its turn was made or, once refined, when its Refinement was last saved.
class TrainingRun {
  const TrainingRun({required this.at, this.oldestTurnAt, this.newestTurnAt});

  final DateTime at;
  final DateTime? oldestTurnAt;
  final DateTime? newestTurnAt;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    if (oldestTurnAt != null) 'oldestTurnAt': oldestTurnAt!.toIso8601String(),
    if (newestTurnAt != null) 'newestTurnAt': newestTurnAt!.toIso8601String(),
  };

  static TrainingRun? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse(j['at'] as String? ?? '');
    if (at == null) return null;
    return TrainingRun(
      at: at,
      oldestTurnAt: DateTime.tryParse(j['oldestTurnAt'] as String? ?? ''),
      newestTurnAt: DateTime.tryParse(j['newestTurnAt'] as String? ?? ''),
    );
  }
}

// ── Formatting (no intl dependency) ────────────────────────────────────────

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _ordinals = ['first', 'second', 'third', 'fourth', 'fifth'];

/// "2:00 AM".
String formatTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "Dec 28, 2026".
String formatDate(DateTime t) => '${monthNames[t.month - 1].substring(0, 3)} ${t.day}, ${t.year}';

/// "Dec 28, 2026, 2:00 AM".
String formatDateTime(DateTime t) => '${formatDate(t)}, ${formatTime(t)}';

String _weekdayList(Set<int> days) {
  // Listed from Sunday, as Google Calendar lists them.
  final sorted = days.toList()..sort((a, b) => (a % 7).compareTo(b % 7));
  return sorted.map((d) => weekdayNames[d - 1]).join(', ');
}

bool _isLastWeek(DateTime d) => DateTime(d.year, d.month, d.day + 7).month != d.month;

bool _sameSet(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

bool _sameDay(DateTime? a, DateTime? b) => a == null || b == null ? a == b : _dayOf(a) == _dayOf(b);
