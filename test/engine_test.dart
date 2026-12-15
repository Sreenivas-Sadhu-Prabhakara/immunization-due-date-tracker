import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/domain/engine.dart';
import 'package:immunization_tracker/domain/register.dart';
import 'package:immunization_tracker/domain/schedule.dart';

/// The scheduling engine is what this tool actually is, so it is tested on a
/// schedule invented **for the test** rather than on a published one. That
/// keeps the arithmetic under test separate from the data files, which the
/// clinic may replace, and lets the test cover rows a real schedule may not
/// have — a stated minimum age, a stated minimum interval, a dose range, and a
/// row with none of those.
///
/// Dates in this file are chosen by hand and checked by hand.
void main() {
  /// Dose 1 at 6 weeks, minimum age 6 weeks, no interval (it is the first).
  /// Doses 2 and 3 at 10 and 14 weeks with a stated 28-day minimum interval.
  /// `Measles` at 9 months with a stated minimum age and a 9-12 month range.
  /// `Vitamin` at 9 months with nothing stated at all.
  const schedule = ImmunizationSchedule(
    id: 'test',
    name: 'Test schedule',
    programme: 'Test Programme',
    country: 'Testland',
    sourceTitle: 'Test document',
    sourcePublisher: 'Test publisher',
    sourceUrl: '',
    version: '2026',
    transcribedOn: '2026-01-01',
    statesMinimumIntervals: true,
    statesMinimumAges: true,
    doses: <ScheduleDose>[
      ScheduleDose(
        vaccine: 'Penta',
        doseLabel: '1',
        doseNumber: 1,
        dueAt: AgeOffset(6, AgeUnit.weeks),
        minimumAge: AgeOffset(6, AgeUnit.weeks),
        sourceNote: 'row 1',
      ),
      ScheduleDose(
        vaccine: 'Penta',
        doseLabel: '2',
        doseNumber: 2,
        dueAt: AgeOffset(10, AgeUnit.weeks),
        minimumInterval: AgeOffset(4, AgeUnit.weeks),
        sourceNote: 'row 2',
      ),
      ScheduleDose(
        vaccine: 'Penta',
        doseLabel: '3',
        doseNumber: 3,
        dueAt: AgeOffset(14, AgeUnit.weeks),
        minimumInterval: AgeOffset(4, AgeUnit.weeks),
        sourceNote: 'row 3',
      ),
      ScheduleDose(
        vaccine: 'Measles',
        doseLabel: '1',
        doseNumber: 1,
        dueAt: AgeOffset(9, AgeUnit.months),
        dueAtLatest: AgeOffset(12, AgeUnit.months),
        minimumAge: AgeOffset(9, AgeUnit.months),
        sourceNote: 'row 4',
      ),
      ScheduleDose(
        vaccine: 'Vitamin',
        doseLabel: '1',
        doseNumber: 1,
        dueAt: AgeOffset(9, AgeUnit.months),
        sourceNote: 'row 5',
      ),
    ],
  );

  final dob = CalendarDate(2026, 1, 15);
  final child = Child(
    id: 'c1',
    name: 'Test child',
    dateOfBirth: dob,
    scheduleId: 'test',
  );

  Register registerWith(List<(String, String, CalendarDate)> given) {
    var register = Register.empty.withChild(child);
    var n = 0;
    for (final (vaccine, label, date) in given) {
      n++;
      final result = register.append(
        RegisterEntry(
          id: 'e$n',
          childId: child.id,
          vaccine: vaccine,
          doseLabel: label,
          givenOn: date,
          recordedAt: DateTime.utc(2026, 1, 1).add(Duration(minutes: n)),
        ),
        // The test appends historic doses, so "today" for the append check is
        // late enough to accept them all.
        today: CalendarDate(2030, 1, 1),
      );
      expect(
        result.isAccepted,
        isTrue,
        reason: '$vaccine $label: ${result.detail}',
      );
      register = result.register!;
    }
    return register;
  }

  DosePlan planFor(
    String vaccine,
    String label, {
    List<(String, String, CalendarDate)> given = const [],
    required CalendarDate today,
    int graceDays = defaultGraceDays,
  }) {
    final plan = buildPlan(
      child: child,
      schedule: schedule,
      register: registerWith(given),
      today: today,
      graceDays: graceDays,
    );
    return plan.doses.firstWhere(
      (d) => d.dose.vaccine == vaccine && d.dose.doseLabel == label,
    );
  }

  group('due dates come from the date of birth and the published age', () {
    test('weeks are exact days from birth', () {
      final today = CalendarDate(2026, 1, 15);
      expect(
        planFor('Penta', '1', today: today).dueOn,
        CalendarDate(2026, 2, 26),
      );
      expect(
        planFor('Penta', '2', today: today).dueOn,
        CalendarDate(2026, 3, 26),
      );
      expect(
        planFor('Penta', '3', today: today).dueOn,
        CalendarDate(2026, 4, 23),
      );
      expect(dob.daysUntil(CalendarDate(2026, 2, 26)), 42);
    });

    test('months are calendar months from birth', () {
      final today = CalendarDate(2026, 1, 15);
      expect(
        planFor('Measles', '1', today: today).dueOn,
        CalendarDate(2026, 10, 15),
      );
      expect(
        planFor('Measles', '1', today: today).latestOn,
        CalendarDate(2027, 1, 15),
      );
    });

    test('a date of birth on the 31st still produces a real due date', () {
      final lateChild = Child(
        id: 'c2',
        name: 'Edge',
        dateOfBirth: CalendarDate(2026, 1, 31),
        scheduleId: 'test',
      );
      final plan = buildPlan(
        child: lateChild,
        schedule: schedule,
        register: Register.empty.withChild(lateChild),
        today: CalendarDate(2026, 1, 31),
      );
      final measles = plan.doses.firstWhere((d) => d.dose.vaccine == 'Measles');
      // Nine calendar months after 31 January is 31 October.
      expect(measles.dueOn, CalendarDate(2026, 10, 31));
    });

    test('a child born on 29 February gets a real first birthday', () {
      final leapChild = Child(
        id: 'c3',
        name: 'Leap',
        dateOfBirth: CalendarDate(2028, 2, 29),
        scheduleId: 'test',
      );
      final plan = buildPlan(
        child: leapChild,
        schedule: schedule,
        register: Register.empty.withChild(leapChild),
        today: CalendarDate(2028, 2, 29),
      );
      final measles = plan.doses.firstWhere((d) => d.dose.vaccine == 'Measles');
      expect(measles.dueOn, CalendarDate(2028, 11, 29));
      // Twelve months on is 28 February 2029: 2029 is not a leap year.
      expect(measles.latestOn, CalendarDate(2029, 2, 28));
    });
  });

  group('the window: earliest valid, due, overdue', () {
    test('a dose is not yet due the day before its due date', () {
      final plan = planFor('Penta', '1', today: CalendarDate(2026, 2, 25));
      expect(plan.state, DoseState.notYetDue);
      expect(plan.daysUntilGiveable(CalendarDate(2026, 2, 25)), 1);
    });

    test('a dose is due on its due date, not the day after', () {
      expect(
        planFor('Penta', '1', today: CalendarDate(2026, 2, 26)).state,
        DoseState.due,
      );
    });

    test('it stays due to the last day of the grace period', () {
      // Due 26 Feb, 14 days of grace: overdue from 12 March.
      expect(
        planFor('Penta', '1', today: CalendarDate(2026, 3, 11)).state,
        DoseState.due,
      );
      expect(
        planFor('Penta', '1', today: CalendarDate(2026, 3, 12)).state,
        DoseState.overdue,
      );
      expect(
        planFor('Penta', '1', today: CalendarDate(2026, 3, 12)).overdueFrom,
        CalendarDate(2026, 3, 12),
      );
    });

    test('the grace period is this app\'s setting and is honoured', () {
      expect(
        planFor(
          'Penta',
          '1',
          today: CalendarDate(2026, 2, 27),
          graceDays: 0,
        ).state,
        DoseState.overdue,
      );
      expect(
        planFor(
          'Penta',
          '1',
          today: CalendarDate(2026, 4, 1),
          graceDays: 60,
        ).state,
        DoseState.due,
      );
    });

    test('a published range closes the window instead of the grace period', () {
      // Measles is due at 9 months and the source gives 9-12 months, so it goes
      // overdue the day after 12 months, not 14 days after 9 months.
      expect(
        planFor('Measles', '1', today: CalendarDate(2026, 11, 1)).state,
        DoseState.due,
      );
      expect(
        planFor('Measles', '1', today: CalendarDate(2027, 1, 15)).state,
        DoseState.due,
      );
      expect(
        planFor('Measles', '1', today: CalendarDate(2027, 1, 16)).state,
        DoseState.overdue,
      );
    });

    test(
      'the earliest valid date is the stated minimum age where there is one',
      () {
        final plan = planFor('Penta', '1', today: CalendarDate(2026, 1, 20));
        expect(plan.minimumAgeOn, CalendarDate(2026, 2, 26));
        expect(plan.giveableFrom, CalendarDate(2026, 2, 26));
      },
    );

    test('a row that states nothing has no minimum, only a planned date', () {
      final plan = planFor('Vitamin', '1', today: CalendarDate(2026, 1, 20));
      expect(plan.minimumAgeOn, isNull);
      expect(plan.earliestByInterval, isNull);
      expect(plan.giveableFrom, plan.dueOn);
    });

    test('days overdue counts from the day the window closed', () {
      final plan = planFor('Penta', '1', today: CalendarDate(2026, 3, 15));
      expect(plan.state, DoseState.overdue);
      expect(plan.daysOverdueOn(CalendarDate(2026, 3, 15)), 4);
      expect(
        planFor(
          'Penta',
          '1',
          today: CalendarDate(2026, 3, 11),
        ).daysOverdueOn(CalendarDate(2026, 3, 11)),
        0,
      );
    });
  });

  group('minimum interval between doses of the same vaccine', () {
    test('dose 2 cannot be given until the interval has passed', () {
      // Dose 1 given late, on 1 April. Dose 2 is then not giveable until
      // 29 April whatever its published 10-week age says.
      final given = [('Penta', '1', CalendarDate(2026, 4, 1))];
      final plan = planFor(
        'Penta',
        '2',
        given: given,
        today: CalendarDate(2026, 4, 20),
      );
      expect(plan.earliestByInterval, CalendarDate(2026, 4, 29));
      expect(plan.giveableFrom, CalendarDate(2026, 4, 29));
      expect(plan.state, DoseState.notYetDue);
      expect(plan.daysUntilGiveable(CalendarDate(2026, 4, 20)), 9);
    });

    test('dose 2 becomes giveable exactly on the interval day', () {
      final given = [('Penta', '1', CalendarDate(2026, 4, 1))];
      expect(
        planFor(
          'Penta',
          '2',
          given: given,
          today: CalendarDate(2026, 4, 28),
        ).state,
        DoseState.notYetDue,
      );
      expect(
        planFor(
          'Penta',
          '2',
          given: given,
          today: CalendarDate(2026, 4, 29),
        ).state,
        isNot(DoseState.notYetDue),
      );
    });

    test(
      'the interval is measured from the dose actually given, not the plan',
      () {
        // Dose 1 given early-but-valid at the minimum age; dose 2 is measured
        // from that real date.
        final given = [('Penta', '1', CalendarDate(2026, 2, 26))];
        expect(
          planFor(
            'Penta',
            '2',
            given: given,
            today: CalendarDate(2026, 3, 1),
          ).earliestByInterval,
          CalendarDate(2026, 3, 26),
        );
      },
    );

    test('a dose with no previous dose recorded has no interval date', () {
      final plan = planFor('Penta', '2', today: CalendarDate(2026, 3, 26));
      expect(plan.earliestByInterval, isNull);
      expect(plan.blockedByPreviousDose, isTrue);
      expect(plan.warning, contains('Penta 1'));
    });

    test('the first dose of a series is never blocked', () {
      expect(
        planFor(
          'Penta',
          '1',
          today: CalendarDate(2026, 2, 26),
        ).blockedByPreviousDose,
        isFalse,
      );
      expect(
        planFor(
          'Measles',
          '1',
          today: CalendarDate(2026, 10, 15),
        ).blockedByPreviousDose,
        isFalse,
      );
    });
  });

  group('catch-up for a child who started late', () {
    test(
      'every missed dose is overdue and the first one is giveable today',
      () {
        // A two-year-old with nothing recorded.
        final today = CalendarDate(2028, 1, 15);
        final plan = buildPlan(
          child: child,
          schedule: schedule,
          register: Register.empty.withChild(child),
          today: today,
        );
        expect(plan.overdue, hasLength(5));
        expect(plan.dueNow, isEmpty);
        expect(plan.recorded, isEmpty);
        // Only the three first doses can actually be given today; doses 2 and 3
        // of Penta wait on dose 1.
        expect(plan.giveableToday.map((d) => d.dose.key).toList(), <String>[
          'Penta#1',
          'Measles#1',
          'Vitamin#1',
        ]);
        expect(plan.nextVisit, isNull);
      },
    );

    test('the catch-up chain walks forward from each dose as it is given', () {
      final today = CalendarDate(2028, 1, 15);
      // Dose 1 given today, at two years old.
      final afterFirst = planFor(
        'Penta',
        '2',
        given: [('Penta', '1', today)],
        today: today,
      );
      expect(afterFirst.giveableFrom, CalendarDate(2028, 2, 12));
      expect(afterFirst.state, DoseState.notYetDue);
      expect(
        afterFirst.dueOn,
        CalendarDate(2026, 3, 26),
        reason: 'the published age does not move',
      );

      // Dose 2 given on that date; dose 3 then follows 28 days later again.
      final afterSecond = planFor(
        'Penta',
        '3',
        given: [
          ('Penta', '1', today),
          ('Penta', '2', CalendarDate(2028, 2, 12)),
        ],
        today: CalendarDate(2028, 2, 12),
      );
      expect(afterSecond.giveableFrom, CalendarDate(2028, 3, 11));
      expect(afterSecond.state, DoseState.notYetDue);
    });

    test(
      'a dose that is late but not yet giveable is never shown as overdue',
      () {
        final today = CalendarDate(2028, 1, 15);
        final plan = planFor(
          'Penta',
          '2',
          given: [('Penta', '1', today)],
          today: today,
        );
        // Its published age passed two years ago, but it cannot be given for
        // another 28 days, so calling it overdue would be telling the clinic to
        // do something unsafe.
        expect(plan.state, DoseState.notYetDue);
        expect(plan.overdueFrom.isAfter(plan.giveableFrom), isTrue);
      },
    );

    test('nextVisit is the soonest date anything becomes giveable', () {
      final today = CalendarDate(2028, 1, 15);
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: registerWith([
          ('Penta', '1', today),
          ('Measles', '1', today),
          ('Vitamin', '1', today),
        ]),
        today: today,
      );
      expect(plan.nextVisit, CalendarDate(2028, 2, 12));
    });

    test('an on-time child has nothing overdue', () {
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: registerWith([
          ('Penta', '1', CalendarDate(2026, 2, 26)),
          ('Penta', '2', CalendarDate(2026, 3, 26)),
          ('Penta', '3', CalendarDate(2026, 4, 23)),
        ]),
        today: CalendarDate(2026, 4, 24),
      );
      expect(plan.overdue, isEmpty);
      expect(plan.flagged, isEmpty);
      expect(plan.recorded, hasLength(3));
      expect(plan.upcoming.map((d) => d.dose.vaccine).toSet(), <String>{
        'Measles',
        'Vitamin',
      });
    });
  });

  group('a dose given early is flagged, never silently accepted', () {
    test('before a stated minimum age it is invalid', () {
      final plan = planFor(
        'Penta',
        '1',
        given: [('Penta', '1', CalendarDate(2026, 2, 20))],
        today: CalendarDate(2026, 3, 1),
      );
      expect(plan.state, DoseState.givenTooEarly);
      expect(plan.daysEarly, 6);
      expect(plan.warning, contains('minimum age'));
      expect(plan.warning, contains('may not count'));
    });

    test('one day before the minimum age is still invalid', () {
      expect(
        planFor(
          'Penta',
          '1',
          given: [('Penta', '1', CalendarDate(2026, 2, 25))],
          today: CalendarDate(2026, 3, 1),
        ).state,
        DoseState.givenTooEarly,
      );
    });

    test('exactly on the minimum age is valid', () {
      expect(
        planFor(
          'Penta',
          '1',
          given: [('Penta', '1', CalendarDate(2026, 2, 26))],
          today: CalendarDate(2026, 3, 1),
        ).state,
        DoseState.given,
      );
    });

    test(
      'less than the stated interval after the previous dose is invalid',
      () {
        final given = [
          ('Penta', '1', CalendarDate(2026, 2, 26)),
          ('Penta', '2', CalendarDate(2026, 3, 10)),
        ];
        final plan = planFor(
          'Penta',
          '2',
          given: given,
          today: CalendarDate(2026, 4, 1),
        );
        expect(plan.state, DoseState.givenTooEarly);
        // 12 days after dose 1 where 28 are required: 16 days too soon.
        expect(plan.daysEarly, 16);
        expect(plan.warning, contains('minimum interval of 4 weeks'));
      },
    );

    test('exactly the stated interval after the previous dose is valid', () {
      final given = [
        ('Penta', '1', CalendarDate(2026, 2, 26)),
        ('Penta', '2', CalendarDate(2026, 3, 26)),
      ];
      expect(
        planFor(
          'Penta',
          '2',
          given: given,
          today: CalendarDate(2026, 4, 1),
        ).state,
        DoseState.given,
      );
    });

    test(
      'early against the planned age but inside every stated minimum is fine',
      () {
        // Penta 2 is due at 10 weeks (26 March) but dose 1 was given at the
        // minimum age, so 28 days later is 26 March too — give it a day late and
        // there is nothing to flag; give it at 10 weeks exactly and likewise.
        final given = [
          ('Penta', '1', CalendarDate(2026, 2, 20)),
          ('Penta', '2', CalendarDate(2026, 3, 21)),
        ];
        final plan = planFor(
          'Penta',
          '2',
          given: given,
          today: CalendarDate(2026, 4, 1),
        );
        expect(plan.state, DoseState.given);
        expect(
          plan.daysEarly,
          5,
          reason: 'five days before the published 10-week age',
        );
        expect(plan.warning, isEmpty);
      },
    );

    test(
      'early on a row with no stated minimum is flagged as unverifiable, not valid',
      () {
        final plan = planFor(
          'Vitamin',
          '1',
          given: [('Vitamin', '1', CalendarDate(2026, 8, 1))],
          today: CalendarDate(2026, 9, 1),
        );
        expect(plan.state, DoseState.givenEarlyUnverifiable);
        expect(plan.state.needsAttention, isTrue);
        expect(plan.daysEarly, 75);
        expect(plan.warning, contains('states no minimum age'));
        expect(plan.warning, contains('Check the published'));
      },
    );

    test('on or after the due date is simply given', () {
      for (final day in <CalendarDate>[
        CalendarDate(2026, 10, 15),
        CalendarDate(2026, 11, 1),
        CalendarDate(2027, 6, 1),
      ]) {
        final plan = planFor(
          'Vitamin',
          '1',
          given: [('Vitamin', '1', day)],
          today: CalendarDate(2027, 7, 1),
        );
        expect(plan.state, DoseState.given, reason: '$day');
        expect(plan.warning, isEmpty);
      }
    });

    test('a recorded dose is never reported as due or overdue', () {
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: registerWith([('Penta', '1', CalendarDate(2026, 2, 20))]),
        today: CalendarDate(2030, 1, 1),
      );
      expect(plan.overdue.map((d) => d.dose.key), isNot(contains('Penta#1')));
      expect(plan.flagged.map((d) => d.dose.key), contains('Penta#1'));
      expect(
        plan.giveableToday.map((d) => d.dose.key),
        isNot(contains('Penta#1')),
      );
    });
  });

  group('no off-by-one at a day boundary', () {
    test('the state of a dose depends only on the calendar day', () {
      // Walk every day across the whole window of Penta 1 and check the state
      // changes exactly once at each boundary.
      final boundaries = <CalendarDate, DoseState>{};
      var day = CalendarDate(2026, 1, 15);
      while (day.isOnOrBefore(CalendarDate(2026, 4, 1))) {
        boundaries[day] = planFor('Penta', '1', today: day).state;
        day = day.addDays(1);
      }
      expect(boundaries[CalendarDate(2026, 2, 25)], DoseState.notYetDue);
      expect(boundaries[CalendarDate(2026, 2, 26)], DoseState.due);
      expect(boundaries[CalendarDate(2026, 3, 11)], DoseState.due);
      expect(boundaries[CalendarDate(2026, 3, 12)], DoseState.overdue);
      // Exactly two transitions over the whole range.
      var transitions = 0;
      final days = boundaries.keys.toList()..sort();
      for (var i = 1; i < days.length; i++) {
        if (boundaries[days[i]] != boundaries[days[i - 1]]) transitions++;
      }
      expect(transitions, 2);
    });

    test('the same plan comes out for every birthday in a year', () {
      // The gap from birth to the 6-week dose must be 42 days for a child born
      // on any day of the year, including across a daylight-saving change.
      var birth = CalendarDate(2026, 1, 1);
      for (var i = 0; i < 365; i++) {
        final c = Child(
          id: 'x',
          name: 'x',
          dateOfBirth: birth,
          scheduleId: 'test',
        );
        final plan = buildPlan(
          child: c,
          schedule: schedule,
          register: Register.empty.withChild(c),
          today: birth,
        );
        final penta1 = plan.doses.firstWhere((d) => d.dose.key == 'Penta#1');
        expect(birth.daysUntil(penta1.dueOn), 42, reason: 'born $birth');
        birth = birth.addDays(1);
      }
    });
  });

  group('the plan as a whole', () {
    test('has one row per published dose', () {
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: Register.empty.withChild(child),
        today: CalendarDate(2026, 1, 15),
      );
      expect(plan.doses, hasLength(schedule.doses.length));
      expect(plan.child, child);
      expect(plan.schedule, schedule);
      expect(plan.today, CalendarDate(2026, 1, 15));
    });

    test('puts what to do next at the top', () {
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: registerWith([('Vitamin', '1', CalendarDate(2026, 10, 20))]),
        today: CalendarDate(2026, 11, 1),
      );
      expect(plan.doses.first.state, DoseState.overdue);
      expect(plan.doses.last.state, DoseState.given);
      // Inside the overdue group, the earliest published date first.
      final overdueKeys = plan.overdue.map((d) => d.dose.key).toList();
      expect(overdueKeys.first, 'Penta#1');
    });

    test('an empty schedule produces an empty plan and no crash', () {
      final plan = buildPlan(
        child: child,
        schedule: ImmunizationSchedule.empty(
          id: 'none',
          name: 'Nothing loaded',
          programme: 'Test Programme',
          country: 'Testland',
          reason: 'no attributable source',
        ),
        register: Register.empty.withChild(child),
        today: CalendarDate(2026, 6, 1),
      );
      expect(plan.doses, isEmpty);
      expect(plan.overdue, isEmpty);
      expect(plan.dueNow, isEmpty);
      expect(plan.giveableToday, isEmpty);
      expect(plan.nextVisit, isNull);
      expect(plan.schedule.isEmpty, isTrue);
    });

    test('a dose recorded against a row the schedule does not have is ignored '
        'by the plan, not crashed on', () {
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: registerWith([('Unknown', '1', CalendarDate(2026, 6, 1))]),
        today: CalendarDate(2026, 6, 2),
      );
      expect(plan.doses, hasLength(schedule.doses.length));
      expect(plan.recorded, isEmpty);
    });
  });
}
