import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/data/schedule_library.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/domain/schedule.dart';

/// Two separate jobs here:
///
/// 1. That the parser refuses a schedule it cannot attribute. That gate is what
///    keeps a schedule somebody wrote from memory out of the engine.
/// 2. That the files actually shipped in `assets/schedules/` pass it, and are
///    internally consistent.
void main() {
  Map<String, Object?> wellFormed() => <String, Object?>{
    'id': 'x',
    'name': 'X schedule',
    'programme': 'X Programme',
    'country': 'Xland',
    'sourceTitle': 'X document',
    'sourcePublisher': 'X publisher',
    'sourceUrl': 'https://example.invalid/x',
    'version': '2026',
    'transcribedOn': '2026-01-01',
    'doses': <Object?>[
      <String, Object?>{
        'vaccine': 'V',
        'doseLabel': '1',
        'doseNumber': 1,
        'dueAt': <String, Object?>{'amount': 6, 'unit': 'weeks'},
        'sourceNote': 'row 1',
      },
    ],
  };

  group('the parser refuses an unattributable schedule', () {
    test('accepts a well-formed one', () {
      final schedule = ImmunizationSchedule.fromJson(wellFormed());
      expect(schedule.id, 'x');
      expect(schedule.doses, hasLength(1));
      expect(schedule.isEmpty, isFalse);
    });

    test('refuses a missing provenance field', () {
      for (final field in <String>[
        'id',
        'name',
        'programme',
        'country',
        'sourceTitle',
        'sourcePublisher',
        'version',
      ]) {
        final raw = wellFormed()..remove(field);
        expect(
          () => ImmunizationSchedule.fromJson(raw),
          throwsFormatException,
          reason: 'accepted a schedule with no "$field"',
        );
        expect(
          () => ImmunizationSchedule.fromJson(wellFormed()..[field] = '  '),
          throwsFormatException,
          reason: 'accepted a blank "$field"',
        );
      }
    });

    test('refuses rows without a transcription date', () {
      expect(
        () => ImmunizationSchedule.fromJson(
          wellFormed()..remove('transcribedOn'),
        ),
        throwsFormatException,
      );
      expect(
        () => ImmunizationSchedule.fromJson(
          wellFormed()..['transcribedOn'] = 'last year',
        ),
        throwsFormatException,
      );
      expect(
        () => ImmunizationSchedule.fromJson(
          wellFormed()..['transcribedOn'] = '2026-02-30',
        ),
        throwsFormatException,
      );
    });

    test('refuses a row that does not say where it was read', () {
      final raw = wellFormed();
      (raw['doses']! as List).first as Map;
      ((raw['doses']! as List).first as Map).remove('sourceNote');
      expect(() => ImmunizationSchedule.fromJson(raw), throwsFormatException);
    });

    test('refuses a malformed row rather than dropping it', () {
      for (final broken in <Map<String, Object?>>[
        <String, Object?>{
          'doseLabel': '1',
          'doseNumber': 1,
          'dueAt': <String, Object?>{'amount': 1, 'unit': 'weeks'},
          'sourceNote': 'r',
        },
        <String, Object?>{
          'vaccine': 'V',
          'doseNumber': 1,
          'dueAt': <String, Object?>{'amount': 1, 'unit': 'weeks'},
          'sourceNote': 'r',
        },
        <String, Object?>{
          'vaccine': 'V',
          'doseLabel': '1',
          'dueAt': <String, Object?>{'amount': 1, 'unit': 'weeks'},
          'sourceNote': 'r',
        },
        <String, Object?>{
          'vaccine': 'V',
          'doseLabel': '1',
          'doseNumber': 0,
          'dueAt': <String, Object?>{'amount': 1, 'unit': 'weeks'},
          'sourceNote': 'r',
        },
        <String, Object?>{
          'vaccine': 'V',
          'doseLabel': '1',
          'doseNumber': 1,
          'sourceNote': 'r',
        },
        <String, Object?>{
          'vaccine': 'V',
          'doseLabel': '1',
          'doseNumber': 1,
          'dueAt': '6 weeks',
          'sourceNote': 'r',
        },
      ]) {
        final raw = wellFormed()..['doses'] = <Object?>[broken];
        expect(
          () => ImmunizationSchedule.fromJson(raw),
          throwsFormatException,
          reason: 'accepted $broken',
        );
      }
    });

    test('refuses a row whose stated minimum will not parse, rather than '
        'quietly dropping the rule', () {
      // Silently reading a corrupt "minimumInterval" as "no interval stated"
      // would turn an invalid dose into an accepted one.
      for (final field in <String>[
        'minimumInterval',
        'minimumAge',
        'upperAgeLimit',
        'dueAtLatest',
      ]) {
        final raw = wellFormed();
        ((raw['doses']! as List).first as Map)[field] = 'four weeks';
        expect(
          () => ImmunizationSchedule.fromJson(raw),
          throwsFormatException,
          reason: 'accepted a corrupt "$field"',
        );
      }
    });

    test('allows a schedule with no rows at all', () {
      // An empty schedule a clinic has to fill in is a legitimate outcome and
      // must not be treated as an error.
      final schedule = ImmunizationSchedule.fromJson(
        wellFormed()
          ..['doses'] = <Object?>[]
          ..remove('transcribedOn'),
      );
      expect(schedule.isEmpty, isTrue);
      expect(schedule.doses, isEmpty);
    });

    test('refuses something that is not a schedule at all', () {
      expect(() => ImmunizationSchedule.fromJson(null), throwsFormatException);
      expect(() => ImmunizationSchedule.fromJson('x'), throwsFormatException);
      expect(
        () => ImmunizationSchedule.fromJson(wellFormed()..remove('doses')),
        throwsFormatException,
      );
    });
  });

  group('series navigation', () {
    const schedule = ImmunizationSchedule(
      id: 'x',
      name: 'X',
      programme: 'X',
      country: 'X',
      sourceTitle: 'X',
      sourcePublisher: 'X',
      sourceUrl: '',
      version: '1',
      transcribedOn: '2026-01-01',
      doses: <ScheduleDose>[
        ScheduleDose(
          vaccine: 'A',
          doseLabel: '1',
          doseNumber: 1,
          dueAt: AgeOffset(6, AgeUnit.weeks),
        ),
        ScheduleDose(
          vaccine: 'B',
          doseLabel: '1',
          doseNumber: 1,
          dueAt: AgeOffset(6, AgeUnit.weeks),
        ),
        ScheduleDose(
          vaccine: 'A',
          doseLabel: '3',
          doseNumber: 3,
          dueAt: AgeOffset(14, AgeUnit.weeks),
        ),
        ScheduleDose(
          vaccine: 'A',
          doseLabel: '2',
          doseNumber: 2,
          dueAt: AgeOffset(10, AgeUnit.weeks),
        ),
      ],
    );

    test('lists vaccines in first-appearance order', () {
      expect(schedule.vaccines, <String>['A', 'B']);
    });

    test('orders a series by dose number whatever order the file is in', () {
      expect(schedule.seriesFor('A').map((d) => d.doseLabel).toList(), <String>[
        '1',
        '2',
        '3',
      ]);
    });

    test('finds the previous dose by number, not by file position', () {
      final three = schedule.doses.firstWhere((d) => d.doseLabel == '3');
      expect(schedule.previousInSeries(three)?.doseLabel, '2');
      final one = schedule.doses.firstWhere(
        (d) => d.vaccine == 'A' && d.doseLabel == '1',
      );
      expect(schedule.previousInSeries(one), isNull);
      expect(schedule.previousInSeries(schedule.doses[1]), isNull);
    });

    test('the verify notice names the source and whose job it is', () {
      expect(schedule.verifyNotice, contains('X'));
      expect(schedule.verifyNotice, contains('clinic is responsible'));
      expect(schedule.verifyNotice, contains('current published'));
    });
  });

  group('the schedule files actually shipped', () {
    // Read from disk rather than through rootBundle so the files are checked
    // as they sit in the repository.
    final files = <String, ImmunizationSchedule>{};

    setUpAll(() {
      for (final path in bundledSchedulePaths) {
        final file = File(path);
        expect(
          file.existsSync(),
          isTrue,
          reason: '$path is listed but missing',
        );
        files[path] = ImmunizationSchedule.fromJson(
          jsonDecode(file.readAsStringSync()) as Object?,
        );
      }
    });

    test('every bundled path is listed in the pubspec assets', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/schedules/'));
      for (final path in bundledSchedulePaths) {
        expect(path, startsWith('assets/schedules/'));
      }
    });

    test('there is no schedule file that is not listed', () {
      final onDisk = Directory('assets/schedules')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .map((f) => f.path.replaceAll(r'\', '/'))
          .toSet();
      expect(onDisk, bundledSchedulePaths.toSet());
    });

    test('each one parses, and so carries its full provenance', () {
      expect(files, hasLength(bundledSchedulePaths.length));
      for (final entry in files.entries) {
        final schedule = entry.value;
        expect(schedule.sourceTitle, isNotEmpty, reason: entry.key);
        expect(schedule.sourcePublisher, isNotEmpty, reason: entry.key);
        expect(schedule.version, isNotEmpty, reason: entry.key);
        expect(
          CalendarDate.tryParse(schedule.transcribedOn),
          isNotNull,
          reason: entry.key,
        );
        expect(schedule.sourceNotes, isNotEmpty, reason: entry.key);
      }
    });

    test('ids are unique', () {
      final ids = files.values.map((s) => s.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('every row says where it was read', () {
      for (final entry in files.entries) {
        for (final dose in entry.value.doses) {
          expect(
            dose.sourceNote,
            isNotEmpty,
            reason: '${entry.key}: ${dose.key}',
          );
        }
      }
    });

    test('dose numbers inside a series run 1..n with no gap and no repeat', () {
      for (final entry in files.entries) {
        for (final vaccine in entry.value.vaccines) {
          final numbers = entry.value
              .seriesFor(vaccine)
              .map((d) => d.doseNumber)
              .toList();
          expect(
            numbers,
            List<int>.generate(numbers.length, (i) => i + 1),
            reason: '${entry.key}: $vaccine',
          );
        }
      }
    });

    test('dose labels inside a series are distinct', () {
      for (final entry in files.entries) {
        for (final vaccine in entry.value.vaccines) {
          final labels = entry.value
              .seriesFor(vaccine)
              .map((d) => d.doseLabel)
              .toList();
          expect(
            labels.toSet(),
            hasLength(labels.length),
            reason: '${entry.key}: $vaccine',
          );
        }
      }
    });

    test('a series never goes backwards in age', () {
      for (final entry in files.entries) {
        for (final vaccine in entry.value.vaccines) {
          final series = entry.value.seriesFor(vaccine);
          for (var i = 1; i < series.length; i++) {
            expect(
              series[i].dueAt.approximateDays,
              greaterThanOrEqualTo(series[i - 1].dueAt.approximateDays),
              reason:
                  '${entry.key}: $vaccine dose ${series[i].doseLabel} is '
                  'scheduled before dose ${series[i - 1].doseLabel}',
            );
          }
        }
      }
    });

    test('a range never ends before it begins', () {
      for (final entry in files.entries) {
        for (final dose in entry.value.doses) {
          final latest = dose.dueAtLatest;
          if (latest == null) continue;
          expect(
            latest.approximateDays,
            greaterThan(dose.dueAt.approximateDays),
            reason: '${entry.key}: ${dose.key}',
          );
        }
      }
    });

    test('a minimum age is never later than the age the dose is due', () {
      for (final entry in files.entries) {
        for (final dose in entry.value.doses) {
          final minimum = dose.minimumAge;
          if (minimum == null) continue;
          expect(
            minimum.approximateDays,
            lessThanOrEqualTo(dose.dueAt.approximateDays),
            reason:
                '${entry.key}: ${dose.key} cannot be given at the age it '
                'is due',
          );
        }
      }
    });

    test('an upper age limit is never before the age the dose is due', () {
      for (final entry in files.entries) {
        for (final dose in entry.value.doses) {
          final upper = dose.upperAgeLimit;
          if (upper == null) continue;
          expect(
            upper.approximateDays,
            greaterThanOrEqualTo(dose.dueAt.approximateDays),
            reason: '${entry.key}: ${dose.key} expires before it is due',
          );
        }
      }
    });

    test('a first dose never carries a minimum interval', () {
      // There is no previous dose to measure it from, so it could only mislead.
      for (final entry in files.entries) {
        for (final dose in entry.value.doses) {
          if (dose.doseNumber != 1) continue;
          expect(
            dose.minimumInterval,
            isNull,
            reason: '${entry.key}: ${dose.key}',
          );
        }
      }
    });

    test('a schedule claiming to state minimums actually states some', () {
      for (final entry in files.entries) {
        final schedule = entry.value;
        if (schedule.statesMinimumIntervals) {
          expect(
            schedule.doses.any((d) => d.minimumInterval != null),
            isTrue,
            reason: '${entry.key} claims to state intervals but states none',
          );
        }
        if (schedule.statesMinimumAges) {
          expect(
            schedule.doses.any((d) => d.minimumAge != null),
            isTrue,
            reason: '${entry.key} claims to state minimum ages but states none',
          );
        }
      }
    });

    test('the three expected schedules are present and named honestly', () {
      final byId = <String, ImmunizationSchedule>{
        for (final schedule in files.values) schedule.id: schedule,
      };
      expect(byId.keys.toSet(), <String>{'in-uip', 'in-iap', 'ph-nip'});

      // The Philippine file is not a DOH document and must not imply it is.
      final ph = byId['ph-nip']!;
      expect(ph.sourcePublisher, contains('NOT the Department of Health'));
      expect(
        ph.sourceNotes.any((n) => n.contains('NOT A DOH-PUBLISHED DOCUMENT')),
        isTrue,
      );

      // The UIP file is transcribed from a 2017 document and must say so.
      expect(
        byId['in-uip']!.sourceNotes.any((n) => n.contains('2017')),
        isTrue,
      );
      // The IAP file is the 2023 timetable and must say it is a
      // recommendation, not the government schedule.
      expect(
        byId['in-iap']!.sourceNotes.any(
          (n) => n.contains('2023') && n.contains('not law'),
        ),
        isTrue,
      );
    });
  });

  group('ScheduleLibrary', () {
    const a = ImmunizationSchedule(
      id: 'a',
      name: 'A',
      programme: 'A',
      country: 'A',
      sourceTitle: 'A',
      sourcePublisher: 'A',
      sourceUrl: '',
      version: '1',
      transcribedOn: '2026-01-01',
      doses: <ScheduleDose>[],
    );
    const b = ImmunizationSchedule(
      id: 'b',
      name: 'B',
      programme: 'B',
      country: 'B',
      sourceTitle: 'B',
      sourcePublisher: 'B',
      sourceUrl: '',
      version: '1',
      transcribedOn: '2026-01-01',
      doses: <ScheduleDose>[],
    );

    test('finds by id and falls back to the first', () {
      const library = ScheduleLibrary(<ImmunizationSchedule>[
        a,
        b,
      ], <ScheduleLoadFailure>[]);
      expect(library.byId('b'), b);
      expect(library.byId('zz'), isNull);
      expect(library.resolve('b'), b);
      expect(library.resolve('zz'), a);
      expect(library.isEmpty, isFalse);
    });

    test('an empty library resolves to nothing instead of throwing', () {
      expect(ScheduleLibrary.empty.resolve('a'), isNull);
      expect(ScheduleLibrary.empty.isEmpty, isTrue);
    });
  });
}
