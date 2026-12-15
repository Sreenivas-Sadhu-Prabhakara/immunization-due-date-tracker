import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';

/// A wrong due date sends a real child for a real injection at the wrong
/// interval, so the date type underneath every due date is tested exhaustively
/// rather than by example.
void main() {
  group('construction', () {
    test('accepts a real day', () {
      final date = CalendarDate(2026, 2, 28);
      expect(date.year, 2026);
      expect(date.month, 2);
      expect(date.day, 28);
    });

    test('accepts 29 February in a leap year', () {
      expect(CalendarDate(2028, 2, 29).toString(), '2028-02-29');
      expect(CalendarDate(2000, 2, 29).toString(), '2000-02-29');
    });

    test('rejects a day that is not on the calendar rather than sliding it', () {
      // 2026-02-30 is a typing mistake. Normalising it to 2 March would hide a
      // wrong date of birth, and every due date is measured from that.
      expect(() => CalendarDate(2026, 2, 30), throwsArgumentError);
      expect(() => CalendarDate(2026, 2, 29), throwsArgumentError);
      expect(() => CalendarDate(1900, 2, 29), throwsArgumentError);
      expect(() => CalendarDate(2026, 4, 31), throwsArgumentError);
      expect(() => CalendarDate(2026, 6, 31), throwsArgumentError);
      expect(() => CalendarDate(2026, 9, 31), throwsArgumentError);
      expect(() => CalendarDate(2026, 11, 31), throwsArgumentError);
      expect(() => CalendarDate(2026, 1, 32), throwsArgumentError);
      expect(() => CalendarDate(2026, 1, 0), throwsArgumentError);
      expect(() => CalendarDate(2026, 0, 1), throwsArgumentError);
      expect(() => CalendarDate(2026, 13, 1), throwsArgumentError);
    });

    test('clamped pulls the day back instead of throwing', () {
      expect(CalendarDate.clamped(2026, 2, 30).toString(), '2026-02-28');
      expect(CalendarDate.clamped(2028, 2, 31).toString(), '2028-02-29');
      expect(CalendarDate.clamped(2026, 4, 31).toString(), '2026-04-30');
      expect(CalendarDate.clamped(2026, 1, 31).toString(), '2026-01-31');
    });

    test('clamped normalises a month outside 1-12', () {
      expect(CalendarDate.clamped(2026, 13, 5).toString(), '2027-01-05');
      expect(CalendarDate.clamped(2026, 0, 5).toString(), '2025-12-05');
      expect(CalendarDate.clamped(2026, 25, 5).toString(), '2028-01-05');
    });
  });

  group('tryParse', () {
    test('reads YYYY-MM-DD', () {
      expect(CalendarDate.tryParse('2026-03-14'), CalendarDate(2026, 3, 14));
      expect(
        CalendarDate.tryParse('  2026-03-14  '),
        CalendarDate(2026, 3, 14),
      );
      expect(CalendarDate.tryParse('2028-02-29'), CalendarDate(2028, 2, 29));
    });

    test('refuses anything else, including a well-formed impossible day', () {
      for (final bad in <String>[
        '',
        '2026-3-14',
        '14-03-2026',
        '2026/03/14',
        '2026-02-30',
        '2026-13-01',
        '2026-00-01',
        '2026-01-00',
        '2026-02-29',
        'today',
        '2026-03-14T00:00:00Z',
      ]) {
        expect(CalendarDate.tryParse(bad), isNull, reason: 'parsed "$bad"');
      }
    });

    test('round-trips its own output', () {
      var date = CalendarDate(1998, 1, 1);
      for (var i = 0; i < 400; i++) {
        expect(CalendarDate.tryParse(date.toString()), date);
        date = date.addDays(37);
      }
    });
  });

  group('epochDay', () {
    test('is zero at the epoch and counts whole days', () {
      expect(CalendarDate(1970, 1, 1).epochDay, 0);
      expect(CalendarDate(1970, 1, 2).epochDay, 1);
      expect(CalendarDate(1969, 12, 31).epochDay, -1);
      expect(CalendarDate(2000, 1, 1).epochDay, 10957);
    });

    test('round-trips every day from 1900 to 2100', () {
      // ~73 000 days. If the day number and the calendar ever disagree by one,
      // every due date in the app is wrong by one, so this is checked for all
      // of them rather than a sample.
      final start = CalendarDate(1900, 1, 1).epochDay;
      final end = CalendarDate(2100, 12, 31).epochDay;
      var previous = CalendarDate.fromEpochDay(start);
      expect(previous, CalendarDate(1900, 1, 1));
      for (var day = start + 1; day <= end; day++) {
        final date = CalendarDate.fromEpochDay(day);
        expect(date.epochDay, day);
        expect(previous.daysUntil(date), 1);
        expect(date.isAfter(previous), isTrue);
        previous = date;
      }
      expect(previous, CalendarDate(2100, 12, 31));
    });

    test('is unaffected by the local time zone', () {
      // Every value below is read through the local zone. If any of it leaked a
      // local instant, a date near midnight would shift by a day.
      for (final hour in <int>[0, 1, 5, 12, 23]) {
        expect(
          CalendarDate.fromLocal(DateTime(2026, 3, 14, hour, 30)),
          CalendarDate(2026, 3, 14),
        );
      }
      expect(
        CalendarDate.fromLocal(DateTime(2026, 3, 14, 0, 0, 0, 0)),
        CalendarDate(2026, 3, 14),
      );
      expect(
        CalendarDate.fromLocal(DateTime(2026, 3, 14, 23, 59, 59, 999)),
        CalendarDate(2026, 3, 14),
      );
    });

    test('a UTC instant is converted to the local day, not read raw', () {
      final instant = DateTime.utc(2026, 3, 14, 12);
      expect(
        CalendarDate.fromLocal(instant),
        CalendarDate.fromLocal(instant.toLocal()),
      );
    });
  });

  group('addDays and addWeeks', () {
    test('cross month, year and leap-day boundaries', () {
      expect(CalendarDate(2026, 1, 31).addDays(1), CalendarDate(2026, 2, 1));
      expect(CalendarDate(2026, 12, 31).addDays(1), CalendarDate(2027, 1, 1));
      expect(CalendarDate(2028, 2, 28).addDays(1), CalendarDate(2028, 2, 29));
      expect(CalendarDate(2026, 2, 28).addDays(1), CalendarDate(2026, 3, 1));
      expect(CalendarDate(2027, 1, 1).addDays(-1), CalendarDate(2026, 12, 31));
    });

    test('a week is exactly seven days', () {
      final dob = CalendarDate(2026, 1, 15);
      expect(dob.addWeeks(6), dob.addDays(42));
      expect(dob.addWeeks(6), CalendarDate(2026, 2, 26));
      expect(dob.addWeeks(10), CalendarDate(2026, 3, 26));
      expect(dob.addWeeks(14), CalendarDate(2026, 4, 23));
    });

    test('is exact across a northern-hemisphere daylight-saving change', () {
      // 29 March 2026 is a European clock change and 8 March 2026 a North
      // American one. Date arithmetic must not notice either.
      expect(CalendarDate(2026, 3, 28).addDays(1), CalendarDate(2026, 3, 29));
      expect(CalendarDate(2026, 3, 29).addDays(1), CalendarDate(2026, 3, 30));
      expect(CalendarDate(2026, 3, 7).addWeeks(1), CalendarDate(2026, 3, 14));
      expect(CalendarDate(2026, 3, 1).addDays(31), CalendarDate(2026, 4, 1));
      expect(
        CalendarDate(2026, 10, 24).addWeeks(1),
        CalendarDate(2026, 10, 31),
      );
      expect(CalendarDate(2026, 10, 25).addDays(1), CalendarDate(2026, 10, 26));
    });

    test('adding and subtracting the same count returns the same day', () {
      var date = CalendarDate(2024, 2, 27);
      for (var i = 0; i < 500; i++) {
        for (final step in <int>[1, 7, 28, 30, 31, 365, 366]) {
          expect(date.addDays(step).addDays(-step), date);
        }
        date = date.addDays(3);
      }
    });

    test('zero days is the same day', () {
      final date = CalendarDate(2026, 6, 15);
      expect(date.addDays(0), date);
      expect(date.addWeeks(0), date);
    });
  });

  group('addMonths', () {
    test('keeps the day of the month where the month is long enough', () {
      expect(
        CalendarDate(2026, 1, 15).addMonths(9),
        CalendarDate(2026, 10, 15),
      );
      expect(CalendarDate(2026, 5, 1).addMonths(1), CalendarDate(2026, 6, 1));
      expect(
        CalendarDate(2026, 11, 20).addMonths(2),
        CalendarDate(2027, 1, 20),
      );
    });

    test('pulls the day back when the target month is shorter', () {
      expect(CalendarDate(2026, 1, 31).addMonths(1), CalendarDate(2026, 2, 28));
      expect(CalendarDate(2028, 1, 31).addMonths(1), CalendarDate(2028, 2, 29));
      expect(CalendarDate(2026, 3, 31).addMonths(1), CalendarDate(2026, 4, 30));
      expect(CalendarDate(2026, 8, 31).addMonths(1), CalendarDate(2026, 9, 30));
    });

    test('goes backwards', () {
      expect(
        CalendarDate(2026, 1, 15).addMonths(-1),
        CalendarDate(2025, 12, 15),
      );
      expect(
        CalendarDate(2026, 3, 31).addMonths(-1),
        CalendarDate(2026, 2, 28),
      );
      expect(
        CalendarDate(2026, 1, 31).addMonths(-12),
        CalendarDate(2025, 1, 31),
      );
    });

    test('twelve months is one year, from every month of a leap year', () {
      for (var month = 1; month <= 12; month++) {
        final date = CalendarDate(2028, month, 1);
        expect(date.addMonths(12), CalendarDate(2029, month, 1));
      }
    });

    test('months are calendar months, never a fixed number of days', () {
      // Nine months from 15 January is 15 October, which is 273 days; nine
      // months from 15 April is 15 January, which is 275. Converting months to
      // days would put both on the same wrong date.
      expect(CalendarDate(2026, 1, 15).addMonths(9).toString(), '2026-10-15');
      expect(
        CalendarDate(
          2026,
          1,
          15,
        ).daysUntil(CalendarDate(2026, 1, 15).addMonths(9)),
        273,
      );
      expect(
        CalendarDate(
          2026,
          4,
          15,
        ).daysUntil(CalendarDate(2026, 4, 15).addMonths(9)),
        275,
      );
    });

    test('is monotonic over 1 200 consecutive months', () {
      final start = CalendarDate(2000, 1, 15);
      var previous = start;
      for (var m = 1; m <= 1200; m++) {
        final next = start.addMonths(m);
        expect(
          next.isAfter(previous),
          isTrue,
          reason: 'month $m went backwards',
        );
        previous = next;
      }
    });
  });

  group('addYears', () {
    test('keeps the date', () {
      expect(CalendarDate(2026, 6, 15).addYears(5), CalendarDate(2031, 6, 15));
      expect(CalendarDate(2026, 6, 15).addYears(-1), CalendarDate(2025, 6, 15));
    });

    test('pulls 29 February back to the 28th in a common year', () {
      expect(CalendarDate(2028, 2, 29).addYears(1), CalendarDate(2029, 2, 28));
      expect(CalendarDate(2028, 2, 29).addYears(4), CalendarDate(2032, 2, 29));
      expect(CalendarDate(2028, 2, 29).addYears(72), CalendarDate(2100, 2, 28));
    });
  });

  group('daysUntil and comparison', () {
    test('counts whole days in both directions', () {
      final a = CalendarDate(2026, 1, 1);
      final b = CalendarDate(2026, 3, 1);
      expect(a.daysUntil(b), 59);
      expect(b.daysUntil(a), -59);
      expect(a.daysUntil(a), 0);
    });

    test('counts a leap day', () {
      expect(CalendarDate(2028, 1, 1).daysUntil(CalendarDate(2028, 3, 1)), 60);
      expect(CalendarDate(2026, 1, 1).daysUntil(CalendarDate(2027, 1, 1)), 365);
      expect(CalendarDate(2028, 1, 1).daysUntil(CalendarDate(2029, 1, 1)), 366);
    });

    test('orders dates', () {
      final early = CalendarDate(2026, 1, 1);
      final late = CalendarDate(2026, 1, 2);
      expect(early.isBefore(late), isTrue);
      expect(late.isAfter(early), isTrue);
      expect(early.isOnOrBefore(early), isTrue);
      expect(early.isOnOrAfter(early), isTrue);
      expect(early.isBefore(early), isFalse);
      expect(early.isAfter(early), isFalse);
      expect(CalendarDate.max(early, late), late);
      expect(CalendarDate.min(early, late), early);
      expect(CalendarDate.max(late, early), late);
      expect(early.compareTo(late), lessThan(0));
      expect(<CalendarDate>[late, early]..sort(), <CalendarDate>[early, late]);
    });

    test('equality and hashing are by value', () {
      expect(CalendarDate(2026, 1, 1), CalendarDate(2026, 1, 1));
      expect(
        CalendarDate(2026, 1, 1).hashCode,
        CalendarDate(2026, 1, 1).hashCode,
      );
      expect(CalendarDate(2026, 1, 1), isNot(CalendarDate(2026, 1, 2)));
      expect(<CalendarDate>{
        CalendarDate(2026, 1, 1),
        CalendarDate(2026, 1, 1),
      }, hasLength(1));
    });
  });

  group('calendar facts', () {
    test('leap years follow the Gregorian rule', () {
      expect(CalendarDate.isLeapYear(2024), isTrue);
      expect(CalendarDate.isLeapYear(2026), isFalse);
      expect(CalendarDate.isLeapYear(2000), isTrue);
      expect(CalendarDate.isLeapYear(1900), isFalse);
      expect(CalendarDate.isLeapYear(2100), isFalse);
      expect(CalendarDate.isLeapYear(2400), isTrue);
    });

    test('month lengths match the calendar for every month of four years', () {
      for (var year = 2024; year <= 2027; year++) {
        var counted = 0;
        for (var month = 1; month <= 12; month++) {
          final length = CalendarDate.daysInMonth(year, month);
          // The last day of the month plus one day must be the 1st of the next.
          expect(CalendarDate(year, month, length).addDays(1).day, 1);
          counted += length;
        }
        expect(counted, CalendarDate.isLeapYear(year) ? 366 : 365);
      }
      expect(() => CalendarDate.daysInMonth(2026, 13), throwsArgumentError);
    });

    test('formats for reading and for storage', () {
      expect(CalendarDate(2026, 3, 4).toString(), '2026-03-04');
      expect(CalendarDate(2026, 3, 4).readable, '4 Mar 2026');
      expect(CalendarDate(2026, 12, 31).readable, '31 Dec 2026');
      expect(monthNames, hasLength(12));
    });
  });

  group('AgeOffset', () {
    test('at birth is the date of birth itself', () {
      final dob = CalendarDate(2026, 3, 14);
      expect(AgeOffset.birth.from(dob), dob);
      expect(AgeOffset.birth.label, 'At birth');
    });

    test('weeks are exact days and months are calendar months', () {
      final dob = CalendarDate(2026, 1, 31);
      expect(
        const AgeOffset(6, AgeUnit.weeks).from(dob),
        CalendarDate(2026, 3, 14),
      );
      expect(
        const AgeOffset(1, AgeUnit.months).from(dob),
        CalendarDate(2026, 2, 28),
      );
      expect(
        const AgeOffset(9, AgeUnit.months).from(dob),
        CalendarDate(2026, 10, 31),
      );
      expect(
        const AgeOffset(5, AgeUnit.years).from(dob),
        CalendarDate(2031, 1, 31),
      );
      expect(const AgeOffset(42, AgeUnit.days).from(dob), dob.addDays(42));
    });

    test(
      '6 weeks and 6 weeks of days land on the same day for any birthday',
      () {
        var dob = CalendarDate(2024, 1, 1);
        for (var i = 0; i < 800; i++) {
          expect(
            const AgeOffset(6, AgeUnit.weeks).from(dob),
            const AgeOffset(42, AgeUnit.days).from(dob),
          );
          dob = dob.addDays(1);
        }
      },
    );

    test('labels read the way a schedule prints them', () {
      expect(const AgeOffset(6, AgeUnit.weeks).label, '6 weeks');
      expect(const AgeOffset(1, AgeUnit.weeks).label, '1 week');
      expect(const AgeOffset(9, AgeUnit.months).label, '9 months');
      expect(const AgeOffset(1, AgeUnit.months).label, '1 month');
      expect(const AgeOffset(5, AgeUnit.years).label, '5 years');
      expect(const AgeOffset(1, AgeUnit.years).label, '1 year');
      expect(const AgeOffset(3, AgeUnit.days).label, '3 days');
    });

    test('sorts by approximate length', () {
      final ages = <AgeOffset>[
        const AgeOffset(5, AgeUnit.years),
        const AgeOffset(6, AgeUnit.weeks),
        AgeOffset.birth,
        const AgeOffset(9, AgeUnit.months),
      ]..sort();
      expect(ages.map((a) => a.label).toList(), <String>[
        'At birth',
        '6 weeks',
        '9 months',
        '5 years',
      ]);
    });

    test('reads and writes JSON, and refuses a malformed age', () {
      const age = AgeOffset(6, AgeUnit.weeks);
      expect(AgeOffset.fromJson(age.toJson()), age);
      for (final bad in <Object?>[
        null,
        'six weeks',
        <String, Object?>{'amount': 6},
        <String, Object?>{'unit': 'weeks'},
        <String, Object?>{'amount': '6', 'unit': 'weeks'},
        <String, Object?>{'amount': 6, 'unit': 'fortnights'},
        <String, Object?>{'amount': -1, 'unit': 'weeks'},
        <String, Object?>{'amount': 6.5, 'unit': 'weeks'},
      ]) {
        expect(AgeOffset.fromJson(bad), isNull, reason: 'accepted $bad');
      }
    });

    test('equality is by value', () {
      expect(
        const AgeOffset(6, AgeUnit.weeks),
        const AgeOffset(6, AgeUnit.weeks),
      );
      expect(
        const AgeOffset(6, AgeUnit.weeks).hashCode,
        const AgeOffset(6, AgeUnit.weeks).hashCode,
      );
      expect(
        const AgeOffset(6, AgeUnit.weeks),
        isNot(const AgeOffset(42, AgeUnit.days)),
      );
    });
  });
}
