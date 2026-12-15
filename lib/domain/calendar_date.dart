/// A date with no time and no time zone, and age arithmetic on top of it.
///
/// Every clinical date in this app — a date of birth, a due date, the day a
/// dose was given — is a day on a wall calendar, not an instant. Holding them
/// as `DateTime` would be a bug waiting to happen: a local `DateTime` carries a
/// time zone, and adding `Duration(days: 7)` across a daylight-saving boundary
/// moves the clock by 7×24 hours, which can land on the day before or the day
/// after the intended one. One day either way is a real child injected at the
/// wrong interval.
///
/// So the whole app works in [CalendarDate]. The arithmetic underneath is
/// `DateTime.utc`, which has no daylight saving anywhere and no offset, used
/// only as a calendar table: *no UTC instant ever escapes this file*.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// A single day on the calendar: year, month, day, nothing else.
final class CalendarDate implements Comparable<CalendarDate> {
  /// A real calendar day. Throws [ArgumentError] if [year], [month] and [day]
  /// do not name one — `2026-02-30` is a typing mistake, not the 2nd of March,
  /// and silently sliding it forward would hide the mistake.
  factory CalendarDate(int year, int month, int day) {
    if (month < 1 || month > 12) {
      throw ArgumentError.value(month, 'month', 'must be 1-12');
    }
    if (day < 1 || day > daysInMonth(year, month)) {
      throw ArgumentError.value(
        day,
        'day',
        'must be 1-${daysInMonth(year, month)} for $year-$month',
      );
    }
    return CalendarDate._(year, month, day);
  }

  /// Like the default constructor but pulls [day] back to the last day of the
  /// month instead of rejecting it, so that "one month after 31 January" is
  /// 28 or 29 February rather than an error. Used by [addMonths] and
  /// [addYears]; not for anything a user typed.
  factory CalendarDate.clamped(int year, int month, int day) {
    final normalisedMonth = _normaliseMonth(year, month);
    final maxDay = daysInMonth(normalisedMonth.$1, normalisedMonth.$2);
    return CalendarDate._(
      normalisedMonth.$1,
      normalisedMonth.$2,
      day < 1 ? 1 : (day > maxDay ? maxDay : day),
    );
  }

  const CalendarDate._(this.year, this.month, this.day);

  /// The calendar day [at] falls on **in the device's own time zone**.
  ///
  /// This is the only sanctioned way in from a `DateTime`. It reads the local
  /// year, month and day and drops the clock, so a dose recorded at 00:30 and
  /// one recorded at 23:30 on the same local day are the same date.
  factory CalendarDate.fromLocal(DateTime at) {
    final local = at.isUtc ? at.toLocal() : at;
    return CalendarDate._(local.year, local.month, local.day);
  }

  /// Today, in the device's own time zone.
  factory CalendarDate.today() => CalendarDate.fromLocal(DateTime.now());

  /// Reads `YYYY-MM-DD`. Returns `null` for anything else, including a
  /// well-formed string that is not a real day.
  static CalendarDate? tryParse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > daysInMonth(year, month)) return null;
    return CalendarDate._(year, month, day);
  }

  /// The day this many days after 1970-01-01, which is how two dates are
  /// compared and subtracted. Negative before 1970.
  factory CalendarDate.fromEpochDay(int epochDay) {
    final at = DateTime.utc(1970, 1, 1 + epochDay);
    return CalendarDate._(at.year, at.month, at.day);
  }

  final int year;
  final int month;
  final int day;

  /// Days since 1970-01-01. Exact: `DateTime.utc` has no daylight saving, so
  /// every UTC day is exactly 86 400 000 ms long.
  int get epochDay =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  /// [count] days later (or earlier, when negative).
  CalendarDate addDays(int count) =>
      CalendarDate.fromEpochDay(epochDay + count);

  /// [count] weeks later. Schedules written in weeks — "6 weeks", "10 weeks" —
  /// mean exactly 7 days each, so this is day arithmetic, not month
  /// arithmetic.
  CalendarDate addWeeks(int count) => addDays(count * 7);

  /// [count] calendar months later, keeping the day of the month where the
  /// month is long enough and pulling it back to the month's last day where it
  /// is not.
  ///
  /// Calendar months, deliberately: a schedule that says "9 months" means the
  /// same date nine months on, not 274 days. 31 Mar + 1 month is 30 Apr.
  CalendarDate addMonths(int count) {
    final total = (year * 12 + (month - 1)) + count;
    return CalendarDate.clamped(total ~/ 12, (total % 12) + 1, day);
  }

  /// [count] years later, with 29 February pulled back to the 28th in a
  /// common year.
  CalendarDate addYears(int count) =>
      CalendarDate.clamped(year + count, month, day);

  /// Whole days from this date to [other]; negative when [other] is earlier.
  int daysUntil(CalendarDate other) => other.epochDay - epochDay;

  bool isBefore(CalendarDate other) => epochDay < other.epochDay;
  bool isAfter(CalendarDate other) => epochDay > other.epochDay;
  bool isOnOrBefore(CalendarDate other) => epochDay <= other.epochDay;
  bool isOnOrAfter(CalendarDate other) => epochDay >= other.epochDay;

  /// The later of the two.
  static CalendarDate max(CalendarDate a, CalendarDate b) =>
      a.isAfter(b) ? a : b;

  /// The earlier of the two.
  static CalendarDate min(CalendarDate a, CalendarDate b) =>
      a.isBefore(b) ? a : b;

  @override
  int compareTo(CalendarDate other) => epochDay.compareTo(other.epochDay);

  @override
  bool operator ==(Object other) =>
      other is CalendarDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  /// `YYYY-MM-DD`. This is also the storage and QR format.
  @override
  String toString() =>
      '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  /// `15 Jan 2026`, for reading on screen.
  String get readable => '$day ${monthNames[month - 1]} $year';

  /// Days in [month] of [year], 29 for February in a leap year.
  static int daysInMonth(int year, int month) {
    const lengths = <int>[31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (month < 1 || month > 12) {
      throw ArgumentError.value(month, 'month', 'must be 1-12');
    }
    if (month == 2 && isLeapYear(year)) return 29;
    return lengths[month - 1];
  }

  /// The proleptic Gregorian leap-year rule.
  static bool isLeapYear(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  static (int, int) _normaliseMonth(int year, int month) {
    final total = year * 12 + (month - 1);
    return (total ~/ 12, (total % 12) + 1);
  }
}

/// Short month names, January first.
const List<String> monthNames = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The units a published schedule uses to say when a dose is due.
///
/// Weeks and days are exact day counts; months and years are calendar
/// arithmetic. Which one a row uses is taken from the published schedule and
/// never converted — "6 weeks" is 42 days, "6 months" is the same date six
/// months on, and the two are different days.
enum AgeUnit {
  days('day', 'days'),
  weeks('week', 'weeks'),
  months('month', 'months'),
  years('year', 'years');

  const AgeUnit(this.singular, this.plural);

  final String singular;
  final String plural;

  static AgeUnit? fromName(String? name) {
    for (final unit in AgeUnit.values) {
      if (unit.name == name) return unit;
    }
    return null;
  }
}

/// An age, as a published schedule writes it: `0 days` (at birth), `6 weeks`,
/// `9 months`, `5 years`.
final class AgeOffset implements Comparable<AgeOffset> {
  const AgeOffset(this.amount, this.unit);

  /// At birth.
  static const AgeOffset birth = AgeOffset(0, AgeUnit.days);

  final int amount;
  final AgeUnit unit;

  /// The date a child born on [dob] reaches this age.
  CalendarDate from(CalendarDate dob) {
    switch (unit) {
      case AgeUnit.days:
        return dob.addDays(amount);
      case AgeUnit.weeks:
        return dob.addWeeks(amount);
      case AgeUnit.months:
        return dob.addMonths(amount);
      case AgeUnit.years:
        return dob.addYears(amount);
    }
  }

  /// A rough length in days, for **sorting and display only**.
  ///
  /// Months and years have no fixed length, so this is an approximation and
  /// must never reach a due date. [from] is the only way to get a date.
  int get approximateDays {
    switch (unit) {
      case AgeUnit.days:
        return amount;
      case AgeUnit.weeks:
        return amount * 7;
      case AgeUnit.months:
        return (amount * 30.436875).round();
      case AgeUnit.years:
        return (amount * 365.2425).round();
    }
  }

  /// `At birth`, `6 weeks`, `9 months`.
  String get label {
    if (amount == 0 && unit == AgeUnit.days) return 'At birth';
    return '$amount ${amount == 1 ? unit.singular : unit.plural}';
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'amount': amount,
    'unit': unit.name,
  };

  /// Reads `{"amount": 6, "unit": "weeks"}`. Returns `null` for anything that
  /// is not a well-formed age, so a malformed schedule file is rejected rather
  /// than guessed at.
  static AgeOffset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final amount = raw['amount'];
    final unit = AgeUnit.fromName(
      raw['unit'] is String ? raw['unit'] as String : null,
    );
    if (amount is! int || amount < 0 || unit == null) return null;
    return AgeOffset(amount, unit);
  }

  @override
  int compareTo(AgeOffset other) =>
      approximateDays.compareTo(other.approximateDays);

  @override
  bool operator ==(Object other) =>
      other is AgeOffset && other.amount == amount && other.unit == unit;

  @override
  int get hashCode => Object.hash(amount, unit);

  @override
  String toString() => label;
}
