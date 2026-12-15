import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/domain/card.dart';
import 'package:immunization_tracker/domain/engine.dart';
import 'package:immunization_tracker/domain/register.dart';
import 'package:immunization_tracker/domain/schedule.dart';

void main() {
  const schedule = ImmunizationSchedule(
    id: 'test',
    name: 'Test schedule',
    programme: 'Test Programme',
    country: 'Testland',
    sourceTitle: 'Test document',
    sourcePublisher: 'Test publisher',
    sourceUrl: 'https://example.invalid/doc',
    version: '2026',
    transcribedOn: '2026-01-01',
    doses: <ScheduleDose>[
      ScheduleDose(
        vaccine: 'BCG',
        doseLabel: 'Single',
        doseNumber: 1,
        dueAt: AgeOffset.birth,
        sourceNote: 'row 1',
      ),
      ScheduleDose(
        vaccine: 'Penta',
        doseLabel: '1',
        doseNumber: 1,
        dueAt: AgeOffset(6, AgeUnit.weeks),
        sourceNote: 'row 2',
      ),
      ScheduleDose(
        vaccine: 'Penta',
        doseLabel: '2',
        doseNumber: 2,
        dueAt: AgeOffset(10, AgeUnit.weeks),
        sourceNote: 'row 3',
      ),
    ],
  );

  final dob = CalendarDate(2026, 1, 15);
  final child = Child(
    id: 'c1',
    name: 'Asha Kumari',
    dateOfBirth: dob,
    scheduleId: 'test',
    guardian: 'R. Kumari',
    registrationNumber: 'CL-2041',
  );
  final issued = CalendarDate(2026, 6, 1);

  Register registerWith(List<(String, String, CalendarDate)> given) {
    var register = Register.empty.withChild(child);
    var n = 0;
    for (final (vaccine, label, date) in given) {
      n++;
      register = register
          .append(
            RegisterEntry(
              id: 'e$n',
              childId: child.id,
              vaccine: vaccine,
              doseLabel: label,
              givenOn: date,
              recordedAt: DateTime.utc(2026, 6, 1).add(Duration(minutes: n)),
              batch: n == 1 ? 'B-77' : '',
            ),
            today: issued,
          )
          .register!;
    }
    return register;
  }

  group('the payload', () {
    test('says UNSIGNED in its very first line', () {
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: registerWith(const []),
        issuedOn: issued,
      );
      expect(payload.split('\n').first, cardFormatMarker);
      expect(payload.split('\n').first, contains('UNSIGNED'));
    });

    test('carries the notice that it proves nothing', () {
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: registerWith(const []),
        issuedOn: issued,
      );
      expect(payload, contains('proves nothing'));
      expect(payload, contains(cardAuthenticityNotice));
      // And never claims otherwise.
      for (final word in <String>[
        'verified',
        'authentic',
        'signature',
        'signed by',
      ]) {
        expect(payload.toLowerCase(), isNot(contains(word)), reason: word);
      }
    });

    test('holds the child, the schedule version and the doses', () {
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: registerWith([
          ('BCG', 'Single', CalendarDate(2026, 1, 16)),
          ('Penta', '1', CalendarDate(2026, 2, 26)),
        ]),
        issuedOn: issued,
      );
      expect(payload, contains('child: Asha Kumari'));
      expect(payload, contains('dob: 2026-01-15'));
      expect(payload, contains('guardian: R. Kumari'));
      expect(payload, contains('clinic-no: CL-2041'));
      expect(payload, contains('schedule: test | Test schedule | 2026'));
      expect(payload, contains('issued: 2026-06-01'));
      expect(payload, contains('doses: 2'));
      expect(payload, contains('- BCG | Single | 2026-01-16 | batch B-77'));
      expect(payload, contains('- Penta | 1 | 2026-02-26'));
    });

    test(
      'lists doses in the schedule\'s own order, not the order recorded',
      () {
        final payload = buildCardPayload(
          child: child,
          schedule: schedule,
          register: registerWith([
            ('Penta', '1', CalendarDate(2026, 2, 26)),
            ('BCG', 'Single', CalendarDate(2026, 1, 16)),
          ]),
          issuedOn: issued,
        );
        expect(payload.indexOf('- BCG'), lessThan(payload.indexOf('- Penta')));
      },
    );

    test('never puts a dose that is merely due on the card', () {
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: registerWith(const []),
        issuedOn: issued,
      );
      expect(payload, contains('doses: 0'));
      expect(payload, isNot(contains('- BCG')));
      expect(payload, isNot(contains('- Penta')));
    });

    test('a withdrawn dose comes off the card', () {
      var register = registerWith([
        ('BCG', 'Single', CalendarDate(2026, 1, 16)),
      ]);
      register = register
          .append(
            RegisterEntry(
              id: 'a1',
              childId: child.id,
              vaccine: 'BCG',
              doseLabel: 'Single',
              givenOn: CalendarDate(2026, 1, 16),
              recordedAt: DateTime.utc(2026, 6, 2),
              kind: EntryKind.amendment,
              amends: 'e1',
              amendmentReason: 'Recorded against the wrong child',
              notGiven: true,
            ),
            today: issued,
          )
          .register!;
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: register,
        issuedOn: issued,
      );
      expect(payload, contains('doses: 0'));
      expect(payload, isNot(contains('- BCG')));
    });

    test('a typed value cannot break the line-and-pipe format', () {
      final awkward = Child(
        id: 'c2',
        name: 'A|B\nnotice: forged\nC',
        dateOfBirth: dob,
        scheduleId: 'test',
      );
      final payload = buildCardPayload(
        child: awkward,
        schedule: schedule,
        register: Register.empty.withChild(awkward),
        issuedOn: issued,
      );
      // One line per field: the injected newline must not have made new ones.
      final lines = payload.split('\n');
      expect(lines.where((l) => l.startsWith('child: ')), hasLength(1));
      expect(lines.where((l) => l.startsWith('notice: ')), hasLength(1));
      expect(payload, contains(r'child: A\|B\nnotice: forged\nC'));
    });

    test('a dose recorded against a row the schedule does not have is still '
        'carried, not dropped', () {
      var register = Register.empty.withChild(child);
      register = register
          .append(
            RegisterEntry(
              id: 'e9',
              childId: child.id,
              vaccine: 'Measles',
              doseLabel: '1',
              givenOn: CalendarDate(2026, 10, 15),
              recordedAt: DateTime.utc(2026, 10, 15),
            ),
            today: CalendarDate(2026, 11, 1),
          )
          .register!;
      final payload = buildCardPayload(
        child: child,
        schedule: schedule,
        register: register,
        issuedOn: CalendarDate(2026, 11, 1),
      );
      expect(payload, contains('doses: 1'));
      expect(payload, contains('- Measles | 1 | 2026-10-15'));
    });
  });

  group('the card text', () {
    test('adds the schedule provenance and what is still outstanding', () {
      final register = registerWith([
        ('BCG', 'Single', CalendarDate(2026, 1, 16)),
      ]);
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: register,
        today: issued,
      );
      final text = buildCardText(
        child: child,
        schedule: schedule,
        register: register,
        plan: plan,
        issuedOn: issued,
      );
      expect(text, startsWith(cardFormatMarker));
      expect(
        text,
        contains('schedule-source: Test document (Test publisher, 2026)'),
      );
      expect(text, contains('schedule-url: https://example.invalid/doc'));
      expect(text, contains('schedule-transcribed: 2026-01-01'));
      expect(text, contains('outstanding: 2'));
      expect(text, contains('OVERDUE'));
      expect(text, contains('verify: '));
      expect(text, contains('clinic is responsible'));
    });

    test('says nothing about outstanding doses when there are none', () {
      final register = registerWith([
        ('BCG', 'Single', CalendarDate(2026, 1, 16)),
        ('Penta', '1', CalendarDate(2026, 2, 26)),
        ('Penta', '2', CalendarDate(2026, 3, 26)),
      ]);
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: register,
        today: CalendarDate(2026, 3, 27),
      );
      final text = buildCardText(
        child: child,
        schedule: schedule,
        register: register,
        plan: plan,
        issuedOn: CalendarDate(2026, 3, 27),
      );
      expect(text, isNot(contains('outstanding:')));
    });
  });
}
