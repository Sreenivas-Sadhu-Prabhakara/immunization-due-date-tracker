import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/domain/engine.dart';
import 'package:immunization_tracker/domain/register.dart';
import 'package:immunization_tracker/domain/schedule.dart';

/// The December 2026 corrections, checked against the files actually shipped:
/// the IAP-ACVIP 2023 timetable (HPV for girls and boys at 9-14 years in two
/// doses 6 months apart, Td at 16-18 years) and the UIP's single HPV dose for
/// girls aged 14, offered from 28 February 2026.
void main() {
  ImmunizationSchedule shipped(String id) => ImmunizationSchedule.fromJson(
    jsonDecode(File('assets/schedules/$id.json').readAsStringSync()),
  );

  final iap = shipped('in-iap');
  final uip = shipped('in-uip');

  Child child(
    CalendarDate dob, {
    String sex = '',
    String schedule = 'in-uip',
  }) => Child(
    id: 'c',
    name: 'Test',
    dateOfBirth: dob,
    scheduleId: schedule,
    sex: sex,
  );

  Register withDoses(Child c, List<(String, String, CalendarDate)> given) {
    var register = Register.empty.withChild(c);
    var n = 0;
    for (final (vaccine, label, date) in given) {
      n++;
      register = register
          .append(
            RegisterEntry(
              id: 'e$n',
              childId: c.id,
              vaccine: vaccine,
              doseLabel: label,
              givenOn: date,
              recordedAt: DateTime.utc(2026, 1, 1).add(Duration(minutes: n)),
            ),
            today: CalendarDate(2040, 1, 1),
          )
          .register!;
    }
    return register;
  }

  DosePlan? hpv(
    ImmunizationSchedule schedule,
    Child c,
    CalendarDate today, {
    String label = '',
    List<(String, String, CalendarDate)> given = const [],
  }) {
    final plan = buildPlan(
      child: c,
      schedule: schedule,
      register: withDoses(c, given),
      today: today,
    );
    for (final d in plan.doses) {
      if (d.dose.vaccine == 'HPV' &&
          (label.isEmpty || d.dose.doseLabel == label)) {
        return d;
      }
    }
    return null;
  }

  group('IAP-ACVIP 2023', () {
    test(
      'says it is the 2023 timetable and claims to be the newest nowhere',
      () {
        expect(iap.version, contains('2023'));
        expect(
          iap.sourceUrl,
          'https://www.indianpediatrics.net/feb2024/113.pdf',
        );
        for (final note in iap.sourceNotes) {
          expect(note.toUpperCase(), isNot(contains('IS THE NEWEST')));
        }
        for (final dose in iap.doses) {
          expect(dose.sourceNote, contains('2023'), reason: dose.key);
        }
      },
    );

    test('rows saved under the 2020/21 file keep their keys', () {
      // Doses already recorded are keyed vaccine#label; none may vanish.
      for (final key in <String>[
        'HPV#1',
        'Tdap#Single',
        'MMR#3',
        'BCG#Single',
      ]) {
        expect(iap.doses.any((d) => d.key == key), isTrue, reason: key);
      }
    });

    test('HPV dose 1 at 9-14 years, dose 2 six months after dose 1', () {
      final boy = child(
        CalendarDate(2016, 3, 10),
        sex: 'M',
        schedule: 'in-iap',
      );
      final first = hpv(iap, boy, CalendarDate(2025, 3, 10), label: '1')!;
      expect(first.dueOn, CalendarDate(2025, 3, 10), reason: 'due at 9 years');
      expect(first.latestOn, CalendarDate(2030, 3, 10), reason: 'to 14 years');
      expect(first.state, DoseState.due, reason: 'boys too, since 2023');

      // Dose 1 given at 11 years: dose 2 is due 6 months after that day.
      final given = <(String, String, CalendarDate)>[
        ('HPV', '1', CalendarDate(2027, 5, 2)),
      ];
      final second = hpv(
        iap,
        boy,
        CalendarDate(2027, 6, 1),
        label: '2',
        given: given,
      )!;
      expect(second.dueOn, CalendarDate(2027, 11, 2));
      expect(second.state, DoseState.notYetDue);
      // Given at 5 months: flagged to check, never called invalid, because
      // the timetable states no minimum interval.
      final early = hpv(
        iap,
        boy,
        CalendarDate(2027, 12, 1),
        label: '2',
        given: <(String, String, CalendarDate)>[
          ...given,
          ('HPV', '2', CalendarDate(2027, 10, 2)),
        ],
      )!;
      expect(early.state, DoseState.givenEarlyUnverifiable);
      // The warning names the gap it was early against, not the row's
      // placeholder age of 9 years 6 months, which this boy was long past.
      expect(early.warning, contains('6 months after HPV 1'));
      expect(early.warning, isNot(contains('114 months')));
    });

    // Footnote k: from 15 years the timetable gives HPV as 3 doses at 0-2-6
    // months, which this plan does not generate. A series begun at 15 or
    // later must never read as two doses and done.
    test('an HPV series begun at 15 or later is flagged on every dose', () {
      final girl = child(
        CalendarDate(2011, 6, 29),
        sex: 'F',
        schedule: 'in-iap',
      );
      final notStarted = hpv(
        iap,
        girl,
        CalendarDate(2026, 12, 29),
        label: '1',
      )!;
      expect(notStarted.warning, contains('different schedule'));

      final both = <(String, String, CalendarDate)>[
        ('HPV', '1', CalendarDate(2026, 6, 29)), // her 15th birthday
        ('HPV', '2', CalendarDate(2026, 12, 29)),
      ];
      for (final label in <String>['1', '2']) {
        final d = hpv(
          iap,
          girl,
          CalendarDate(2027, 1, 5),
          label: label,
          given: both,
        )!;
        expect(d.state, DoseState.given, reason: label);
        expect(d.warning, contains('different schedule'), reason: label);
      }

      // Begun the day before the 15th birthday: the 2-dose schedule, no flag.
      final younger = hpv(
        iap,
        girl,
        CalendarDate(2027, 1, 5),
        label: '2',
        given: <(String, String, CalendarDate)>[
          ('HPV', '1', CalendarDate(2026, 6, 28)),
          ('HPV', '2', CalendarDate(2026, 12, 28)),
        ],
      )!;
      expect(younger.warning, isEmpty);

      // The notes the warning points to say what that schedule is.
      for (final d in iap.doses.where((d) => d.vaccine == 'HPV')) {
        expect(d.note, contains('0-2-6 months'), reason: d.key);
        expect(d.otherScheduleFrom, const AgeOffset(15, AgeUnit.years));
      }
    });

    test(
      'HPV dose 2 is shown as 6 months after dose 1, not its placeholder age',
      () {
        final second = iap.doses.singleWhere((d) => d.key == 'HPV#2');
        expect(second.scheduleAgeLabel, '6 months after the previous dose');
        expect(
          iap.doses.singleWhere((d) => d.key == 'HPV#1').scheduleAgeLabel,
          '9 years',
        );
      },
    );

    test('Td at 16-18 years is in the plan', () {
      final td = iap.doses.where((d) => d.vaccine == 'Td').single;
      expect(td.dueAt, const AgeOffset(16, AgeUnit.years));
      expect(td.dueAtLatest, const AgeOffset(18, AgeUnit.years));
    });
  });

  group('UIP HPV, girls aged 14, from 28 February 2026', () {
    test(
      'a girl turning 14 is due from her 14th birthday to the day before her 15th',
      () {
        final girl = child(CalendarDate(2012, 6, 15), sex: 'Female');
        final before = hpv(uip, girl, CalendarDate(2026, 6, 14))!;
        expect(before.state, DoseState.notYetDue);
        final on = hpv(uip, girl, CalendarDate(2026, 6, 15))!;
        expect(on.state, DoseState.due);
        final lastDay = hpv(uip, girl, CalendarDate(2027, 6, 14))!;
        expect(lastDay.state, DoseState.due);
        expect(lastDay.warning, isEmpty);
        final fifteen = hpv(uip, girl, CalendarDate(2027, 6, 15))!;
        expect(fifteen.state, DoseState.overdue);
        expect(fifteen.warning, contains('only before 15 years'));
      },
    );

    test(
      'a girl already 14 before the launch is due from 28 February 2026, not before',
      () {
        final girl = child(CalendarDate(2011, 9, 1), sex: 'F');
        final dayBefore = hpv(uip, girl, CalendarDate(2026, 2, 27))!;
        expect(dayBefore.state, DoseState.notYetDue);
        expect(dayBefore.giveableFrom, CalendarDate(2026, 2, 28));
        expect(hpv(uip, girl, CalendarDate(2026, 2, 28))!.state, DoseState.due);
      },
    );

    test(
      'a girl who turned 15 on or before 28 February 2026 never had the dose',
      () {
        final on = child(CalendarDate(2011, 2, 28), sex: 'girl');
        expect(hpv(uip, on, CalendarDate(2026, 12, 28)), isNull);
        // Her 15th birthday the day after the launch: she had one day.
        final after = child(CalendarDate(2011, 3, 1), sex: 'girl');
        final plan = hpv(uip, after, CalendarDate(2026, 2, 28))!;
        expect(plan.state, DoseState.due);
      },
    );

    test(
      'not shown for a boy; shown with a warning when sex is not recorded',
      () {
        final dob = CalendarDate(2012, 6, 15);
        expect(
          hpv(uip, child(dob, sex: ' m. '), CalendarDate(2026, 7, 1)),
          isNull,
        );
        final unknown = hpv(uip, child(dob), CalendarDate(2026, 7, 1))!;
        expect(unknown.state, DoseState.due);
        expect(unknown.warning, contains('girls only'));
      },
    );

    test(
      'a dose already recorded is never dropped, whatever the sex field says',
      () {
        final boy = child(CalendarDate(2012, 6, 15), sex: 'Male');
        final plan = hpv(
          uip,
          boy,
          CalendarDate(2026, 8, 1),
          given: <(String, String, CalendarDate)>[
            ('HPV', 'Single (girls, age 14)', CalendarDate(2026, 7, 1)),
          ],
        );
        expect(plan, isNotNull);
        expect(plan!.isGiven, isTrue);
      },
    );

    test('the file no longer calls HPV planned', () {
      for (final note in uip.sourceNotes) {
        expect(note, isNot(contains('PLANNED')));
      }
    });
  });

  test('a malformed forSex, offeredFrom or endsBefore is refused', () {
    Map<String, Object?> row(Map<String, Object?> extra) => <String, Object?>{
      'vaccine': 'X',
      'doseLabel': '1',
      'doseNumber': 1,
      'dueAt': <String, Object?>{'amount': 1, 'unit': 'years'},
      'sourceNote': 'r',
      ...extra,
    };
    expect(
      ScheduleDose.fromJson(row(<String, Object?>{'forSex': 'girls'})),
      isNull,
    );
    expect(
      ScheduleDose.fromJson(
        row(<String, Object?>{'offeredFrom': '28/02/2026'}),
      ),
      isNull,
    );
    expect(
      ScheduleDose.fromJson(row(<String, Object?>{'endsBefore': 15})),
      isNull,
    );
    expect(
      ScheduleDose.fromJson(row(<String, Object?>{'afterPrevious': 'x'})),
      isNull,
    );
    expect(ScheduleDose.fromJson(row(<String, Object?>{})), isNotNull);
  });

  test('sexOf reads the free-text field without guessing', () {
    expect(sexOf('Female'), 'female');
    expect(sexOf(' F '), 'female');
    expect(sexOf('MALE'), 'male');
    expect(sexOf('Fem'), '');
    expect(sexOf(''), '');
  });
}
