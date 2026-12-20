/// Standard 5-field cron expression parser/matcher:
/// `minute hour day-of-month month day-of-week` (0-59, 0-23, 1-31, 1-12, 0-6 where 0=Sunday).
final class CronSchedule {
  CronSchedule._({
    required this.minutes,
    required this.hours,
    required this.daysOfMonth,
    required this.months,
    required this.daysOfWeek,
  });

  factory CronSchedule.parse(String expression) {
    final parts = expression
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length != 5) {
      throw FormatException(
        'Cron expression must have exactly 5 fields: "$expression".',
      );
    }
    return CronSchedule._(
      minutes: _parseField(parts[0], 0, 59, 'minute'),
      hours: _parseField(parts[1], 0, 23, 'hour'),
      daysOfMonth: _parseField(parts[2], 1, 31, 'day-of-month'),
      months: _parseField(parts[3], 1, 12, 'month'),
      daysOfWeek: _parseField(
        parts[4],
        0,
        6,
        'day-of-week',
        allowSevenAsZero: true,
      ),
    );
  }

  final Set<int> minutes;
  final Set<int> hours;
  final Set<int> daysOfMonth;
  final Set<int> months;
  final Set<int> daysOfWeek;

  bool matches(DateTime time) {
    final dow = time.weekday % 7; // DateTime.sunday (7) -> 0
    return minutes.contains(time.minute) &&
        hours.contains(time.hour) &&
        daysOfMonth.contains(time.day) &&
        months.contains(time.month) &&
        daysOfWeek.contains(dow);
  }
}

bool matchesCronExpression(String expression, DateTime time) =>
    CronSchedule.parse(expression).matches(time);

Set<int> _parseField(
  String raw,
  int min,
  int max,
  String name, {
  bool allowSevenAsZero = false,
}) {
  final values = <int>{};
  for (final token in raw.split(',')) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw FormatException('Empty cron $name token.');
    }
    final stepParts = trimmed.split('/');
    if (stepParts.length > 2) {
      throw FormatException('Invalid cron $name step: "$trimmed".');
    }
    final step = stepParts.length == 2 ? int.tryParse(stepParts[1]) : 1;
    if (step == null || step <= 0) {
      throw FormatException('Invalid cron $name step: "$trimmed".');
    }
    final rangeExpr = stepParts[0];
    int start;
    int end;
    if (rangeExpr == '*') {
      start = min;
      end = max;
    } else if (rangeExpr.contains('-')) {
      final bounds = rangeExpr.split('-');
      if (bounds.length != 2) {
        throw FormatException('Invalid cron $name range: "$trimmed".');
      }
      final parsedStart = int.tryParse(bounds[0]);
      final parsedEnd = int.tryParse(bounds[1]);
      if (parsedStart == null || parsedEnd == null) {
        throw FormatException('Invalid cron $name range: "$trimmed".');
      }
      start = parsedStart;
      end = parsedEnd;
    } else {
      final single = int.tryParse(rangeExpr);
      if (single == null) {
        throw FormatException('Invalid cron $name value: "$trimmed".');
      }
      start = single;
      end = stepParts.length == 2 ? max : single;
    }
    if (allowSevenAsZero && start == 7) start = 0;
    if (allowSevenAsZero && end == 7) end = 6;
    if (start < min || end > max || start > end) {
      throw FormatException('Cron $name value out of range: "$trimmed".');
    }
    for (var v = start; v <= end; v += step) {
      values.add(v);
    }
  }
  return values;
}
