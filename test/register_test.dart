import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/domain/register.dart';

/// An immunization entry is a medical record. These tests are the check that
/// the register behaves like one: nothing is ever edited, nothing is ever
/// deleted, a correction is an appended entry that references the original,
/// and the original stays readable afterwards.
void main() {
  final dob = CalendarDate(2026, 1, 15);
  final today = CalendarDate(2026, 6, 1);
  const childId = 'c1';
  final child = Child(
    id: childId,
    name: 'Asha',
    dateOfBirth: dob,
    scheduleId: 's',
  );

  RegisterEntry entry({
    String id = 'e1',
    String vaccine = 'Penta',
    String label = '1',
    CalendarDate? givenOn,
    EntryKind kind = EntryKind.administered,
    String? amends,
    String reason = '',
    bool notGiven = false,
    int minute = 0,
  }) => RegisterEntry(
    id: id,
    childId: childId,
    vaccine: vaccine,
    doseLabel: label,
    givenOn: givenOn ?? CalendarDate(2026, 3, 1),
    recordedAt: DateTime.utc(2026, 6, 1).add(Duration(minutes: minute)),
    kind: kind,
    amends: amends,
    amendmentReason: reason,
    notGiven: notGiven,
  );

  Register withOne() {
    final result = Register.empty
        .withChild(child)
        .append(entry(), today: today);
    expect(result.isAccepted, isTrue);
    return result.register!;
  }

  group('append refuses what a medical record must refuse', () {
    test('a dose dated in the future', () {
      final result = Register.empty
          .withChild(child)
          .append(entry(givenOn: today.addDays(1)), today: today);
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.givenInTheFuture);
      expect(result.detail, contains('future'));
    });

    test('but today itself is fine', () {
      expect(
        Register.empty
            .withChild(child)
            .append(entry(givenOn: today), today: today)
            .isAccepted,
        isTrue,
      );
    });

    test('a dose dated before the child was born', () {
      final result = Register.empty
          .withChild(child)
          .append(entry(givenOn: dob.addDays(-1)), today: today);
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.givenBeforeBirth);
      expect(result.detail, contains('Asha'));
    });

    test('the day of birth itself is fine — a birth dose is normal', () {
      expect(
        Register.empty
            .withChild(child)
            .append(entry(givenOn: dob), today: today)
            .isAccepted,
        isTrue,
      );
    });

    test('a dose for a child who is not in the register', () {
      final result = Register.empty.append(entry(), today: today);
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.unknownChild);
    });

    test('the same dose twice', () {
      final result = withOne().append(entry(id: 'e2', minute: 1), today: today);
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.doseAlreadyRecorded);
      expect(result.detail, contains('already recorded'));
    });

    test('but a different dose of the same vaccine is fine', () {
      expect(
        withOne()
            .append(
              entry(id: 'e2', label: '2', minute: 1),
              today: today,
            )
            .isAccepted,
        isTrue,
      );
    });
  });

  group('corrections are appended, never applied in place', () {
    test('an amendment keeps the original entry in the register', () {
      final register = withOne();
      final amended = register.append(
        entry(
          id: 'a1',
          kind: EntryKind.amendment,
          amends: 'e1',
          reason: 'Card says 2 March',
          givenOn: CalendarDate(2026, 3, 2),
          minute: 5,
        ),
        today: today,
      );
      expect(amended.isAccepted, isTrue);
      final next = amended.register!;
      expect(next.entries, hasLength(2));
      // The original is untouched and still readable.
      final original = next.entries.firstWhere((e) => e.id == 'e1');
      expect(original.givenOn, CalendarDate(2026, 3, 1));
      // But it is no longer what the record says.
      expect(next.isSuperseded('e1'), isTrue);
      expect(next.currentVersionOf('e1')!.id, 'a1');
      expect(
        next.effectiveDosesFor(childId)['Penta#1']!.givenOn,
        CalendarDate(2026, 3, 2),
      );
    });

    test('an amendment must say why', () {
      final result = withOne().append(
        entry(id: 'a1', kind: EntryKind.amendment, amends: 'e1', minute: 5),
        today: today,
      );
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.amendmentWithoutReason);
    });

    test('an amendment must reference an entry that exists', () {
      final result = withOne().append(
        entry(
          id: 'a1',
          kind: EntryKind.amendment,
          amends: 'nope',
          reason: 'r',
          minute: 5,
        ),
        today: today,
      );
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.unknownOriginal);
    });

    test('an amendment cannot move the record to a different dose', () {
      final result = withOne().append(
        entry(
          id: 'a1',
          kind: EntryKind.amendment,
          amends: 'e1',
          label: '2',
          reason: 'wrong dose',
          minute: 5,
        ),
        today: today,
      );
      expect(result.isAccepted, isFalse);
      expect(result.refusal, AppendRefusal.amendmentChangesDose);
      expect(result.detail, contains('Withdraw'));
    });

    test(
      'an entry that has already been corrected cannot be corrected again',
      () {
        var register = withOne();
        register = register
            .append(
              entry(
                id: 'a1',
                kind: EntryKind.amendment,
                amends: 'e1',
                reason: 'first',
                minute: 5,
              ),
              today: today,
            )
            .register!;
        final second = register.append(
          entry(
            id: 'a2',
            kind: EntryKind.amendment,
            amends: 'e1',
            reason: 'second',
            minute: 9,
          ),
          today: today,
        );
        expect(second.isAccepted, isFalse);
        expect(second.refusal, AppendRefusal.originalAlreadyAmended);
      },
    );

    test('but the current version can be corrected, making a chain', () {
      var register = withOne();
      register = register
          .append(
            entry(
              id: 'a1',
              kind: EntryKind.amendment,
              amends: 'e1',
              reason: 'first',
              givenOn: CalendarDate(2026, 3, 2),
              minute: 5,
            ),
            today: today,
          )
          .register!;
      register = register
          .append(
            entry(
              id: 'a2',
              kind: EntryKind.amendment,
              amends: 'a1',
              reason: 'second',
              givenOn: CalendarDate(2026, 3, 3),
              minute: 9,
            ),
            today: today,
          )
          .register!;
      expect(register.entries, hasLength(3));
      expect(register.amendmentChain('e1').map((e) => e.id).toList(), <String>[
        'e1',
        'a1',
        'a2',
      ]);
      expect(
        register.currentVersionOf('e1')!.givenOn,
        CalendarDate(2026, 3, 3),
      );
      expect(
        register.effectiveDosesFor(childId)['Penta#1']!.givenOn,
        CalendarDate(2026, 3, 3),
      );
    });

    test('an amendment can withdraw the dose without deleting anything', () {
      final register = withOne()
          .append(
            entry(
              id: 'a1',
              kind: EntryKind.amendment,
              amends: 'e1',
              reason: 'Recorded against the wrong child',
              notGiven: true,
              minute: 5,
            ),
            today: today,
          )
          .register!;
      expect(register.effectiveDosesFor(childId), isEmpty);
      expect(register.entries, hasLength(2));
      expect(register.amendmentChain('e1'), hasLength(2));
      // And the dose can then be recorded again, because it is no longer in
      // force.
      expect(
        register
            .append(
              entry(id: 'e2', givenOn: CalendarDate(2026, 3, 9), minute: 12),
              today: today,
            )
            .isAccepted,
        isTrue,
      );
    });

    test(
      'an amendment is still refused if its clinical date is impossible',
      () {
        final result = withOne().append(
          entry(
            id: 'a1',
            kind: EntryKind.amendment,
            amends: 'e1',
            reason: 'r',
            givenOn: today.addDays(1),
            minute: 5,
          ),
          today: today,
        );
        expect(result.isAccepted, isFalse);
        expect(result.refusal, AppendRefusal.givenInTheFuture);
      },
    );
  });

  group('the audit date is separate from the clinical date', () {
    test('a dose given long ago can still be transcribed today', () {
      // A parent brings in a paper card. The dose was given in March; the
      // entry is written in June. Both facts are kept.
      final register = withOne();
      final stored = register.entries.single;
      expect(stored.givenOn, CalendarDate(2026, 3, 1));
      expect(
        CalendarDate.fromLocal(
          stored.recordedAt.toLocal(),
        ).isAfter(stored.givenOn),
        isTrue,
      );
    });
  });

  group('storage round-trips', () {
    test('a register survives being written and read back', () {
      var register = withOne();
      register = register
          .append(
            entry(
              id: 'a1',
              kind: EntryKind.amendment,
              amends: 'e1',
              reason: 'Card says 2 March',
              givenOn: CalendarDate(2026, 3, 2),
              minute: 5,
            ),
            today: today,
          )
          .register!;
      final restored = Register.fromJson(register.toJson());
      expect(restored.children.single.name, 'Asha');
      expect(restored.children.single.dateOfBirth, dob);
      expect(restored.entries, hasLength(2));
      expect(
        restored.currentVersionOf('e1')!.givenOn,
        CalendarDate(2026, 3, 2),
      );
      expect(restored.entries.last.amendmentReason, 'Card says 2 March');
      expect(
        restored.entries.first.recordedAt.toUtc(),
        register.entries.first.recordedAt.toUtc(),
      );
    });

    test('a corrupt row is skipped rather than losing the whole register', () {
      final raw = <String, Object?>{
        'children': <Object?>[
          child.toJson(),
          'not a child',
          <String, Object?>{
            'id': 'x',
            'name': 'y',
            'dateOfBirth': 'nonsense',
            'scheduleId': 's',
          },
        ],
        'entries': <Object?>[
          entry().toJson(),
          <String, Object?>{'id': 'bad'},
          42,
        ],
      };
      final restored = Register.fromJson(raw);
      expect(restored.children, hasLength(1));
      expect(restored.entries, hasLength(1));
    });

    test('nothing at all reads back as an empty register', () {
      expect(Register.fromJson(null).children, isEmpty);
      expect(Register.fromJson('x').entries, isEmpty);
      expect(Register.fromJson(<String, Object?>{}).entries, isEmpty);
    });
  });

  group('children', () {
    test('withChild adds then replaces by id', () {
      var register = Register.empty.withChild(child);
      expect(register.children, hasLength(1));
      register = register.withChild(child.copyWith(name: 'Asha Kumari'));
      expect(register.children, hasLength(1));
      expect(register.childById(childId)!.name, 'Asha Kumari');
      expect(register.childById('nope'), isNull);
    });

    test('erasing a child removes their entries too', () {
      final register = withOne().withoutChild(childId);
      expect(register.children, isEmpty);
      expect(register.entries, isEmpty);
    });

    test('age reads the way a clinic says it', () {
      expect(child.ageLabelOn(dob), '0 days');
      expect(child.ageLabelOn(dob.addDays(1)), '1 day');
      expect(child.ageLabelOn(dob.addDays(10)), '10 days');
      expect(child.ageLabelOn(dob.addDays(14)), '2 weeks');
      expect(child.ageLabelOn(dob.addDays(29)), '4 weeks');
      // 6 weeks after 15 January is 26 February, which is a completed calendar
      // month. The label is the child's age; the dose rows show the schedule's
      // own age ("6 weeks") separately.
      expect(child.ageLabelOn(dob.addWeeks(6)), '1 month');
      expect(child.ageLabelOn(dob.addMonths(1)), '1 month');
      expect(child.ageLabelOn(dob.addMonths(9)), '9 months');
      expect(child.ageLabelOn(dob.addMonths(12)), '1 year');
      expect(child.ageLabelOn(dob.addMonths(14)), '1 year 2 months');
      expect(child.ageLabelOn(dob.addMonths(24)), '2 years');
      expect(child.ageLabelOn(dob.addDays(-1)), 'not yet born');
    });

    test('a month is not complete until the day of the month comes round', () {
      // Born on the 15th: on the 14th of the next month the child is still in
      // weeks, not "1 month".
      expect(child.ageLabelOn(CalendarDate(2026, 2, 14)), '4 weeks');
      expect(child.ageLabelOn(CalendarDate(2026, 2, 15)), '1 month');
    });

    test('ageInDaysOn counts days', () {
      expect(child.ageInDaysOn(dob.addDays(42)), 42);
      expect(child.ageInDaysOn(dob), 0);
    });
  });
}
