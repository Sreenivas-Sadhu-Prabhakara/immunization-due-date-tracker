/// An immunization schedule, and where it came from.
///
/// A schedule is **data, not code**. It is read from a JSON file in
/// `assets/schedules/`, and every schedule carries its own provenance — the
/// document it was transcribed from, that document's publisher, its version or
/// year, and the date it was transcribed. [ImmunizationSchedule.fromJson]
/// *refuses* a file that does not state all of those, so a schedule can never
/// reach the engine without being attributable to something a clinic can check.
///
/// A schedule with no rows is legal and is handled everywhere: an empty
/// schedule the clinic has to fill in is much safer than a plausible-looking
/// one somebody wrote from memory.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'calendar_date.dart';

/// One row of a published schedule: one dose of one vaccine at one age.
final class ScheduleDose {
  const ScheduleDose({
    required this.vaccine,
    required this.doseLabel,
    required this.doseNumber,
    required this.dueAt,
    this.dueAtLatest,
    this.minimumAge,
    this.minimumInterval,
    this.upperAgeLimit,
    this.endsBefore,
    this.afterPrevious,
    this.otherScheduleFrom,
    this.forSex = '',
    this.offeredFrom,
    this.note = '',
    this.sourceNote = '',
  });

  /// The antigen as the source names it, e.g. `Pentavalent (DPT-HepB-Hib)`.
  final String vaccine;

  /// How the source labels this dose, e.g. `1`, `Birth dose`, `Booster 1`.
  final String doseLabel;

  /// Position in this vaccine's series, 1-based. Doses of the same vaccine are
  /// ordered by this, and the minimum interval is measured from dose
  /// `doseNumber - 1`.
  final int doseNumber;

  /// The age at which the source says the dose is due.
  final AgeOffset dueAt;

  /// The upper end when the source gives a range, e.g. `16-24 months`.
  /// `null` when the source gives a single age.
  final AgeOffset? dueAtLatest;

  /// The youngest age at which the source says this dose may be given.
  ///
  /// `null` means **the source does not state one**, not "there isn't one".
  /// The engine treats the difference as significant and says so on screen.
  final AgeOffset? minimumAge;

  /// The minimum gap from the previous dose of the same vaccine, where the
  /// source states one. `null` means the source does not state one.
  ///
  /// Held as an [AgeOffset] rather than a day count because the published
  /// schedules state these in the unit they mean: the UIP's general rule is
  /// 4 **weeks**, but 2 **months** for PCV and 3 **months** for JE. Months are
  /// calendar months, so flattening them to days would move the date.
  final AgeOffset? minimumInterval;

  /// The oldest age at which the programme still gives this dose, where the
  /// source states one — the UIP, for instance, states BCG up to 1 year. Past
  /// it the dose is still missed, but the programme may no longer give it.
  final AgeOffset? upperAgeLimit;

  /// The age from which the programme no longer gives this dose: it is given
  /// only *before* it. "Girls aged 14" is due at 14 years and ends before 15.
  /// Unlike [upperAgeLimit], the day itself is already outside the window.
  final AgeOffset? endsBefore;

  /// The scheduled gap after the previous dose of the same vaccine, where the
  /// source times this dose from that one ("2 doses, 6 months apart"). It
  /// moves the due date, and is **not** a minimum interval: a dose given
  /// sooner is flagged for checking, not called invalid.
  final AgeOffset? afterPrevious;

  /// The age from which the source gives this vaccine on a different
  /// schedule that this file does not generate (named in [note]): IAP's
  /// 3-dose HPV schedule from 15 years. A series begun at or after it is
  /// flagged on every dose, so it never reads as complete.
  final AgeOffset? otherScheduleFrom;

  /// `female` or `male` when the source offers the dose to one sex only;
  /// empty for everyone.
  final String forSex;

  /// The day the programme began offering this dose. A child whose window
  /// closed before it never had the dose in this schedule; one whose window
  /// is open on it may receive it from that day.
  final CalendarDate? offeredFrom;

  /// Any condition the source attaches, e.g. "in endemic districts only".
  final String note;

  /// Where in the source document this row was read, so a clinic can find it.
  final String sourceNote;

  /// Identifies this dose inside a register.
  String get key => '$vaccine#$doseLabel';

  /// The scheduled age as the plan states it: the gap after the previous
  /// dose where this dose is timed from that one, never its placeholder age.
  String get scheduleAgeLabel => afterPrevious != null
      ? '${afterPrevious!.label} after the previous dose'
      : dueAt.label;

  /// `6 weeks` or `16-24 months`.
  String get dueLabel => dueAtLatest != null
      ? '${dueAt.amount}-${dueAtLatest!.label}'
      : endsBefore != null
      ? '${dueAt.label}, before ${endsBefore!.label}'
      : dueAt.label;

  static ScheduleDose? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final vaccine = raw['vaccine'];
    final doseLabel = raw['doseLabel'];
    final doseNumber = raw['doseNumber'];
    final dueAt = AgeOffset.fromJson(raw['dueAt']);
    if (vaccine is! String || vaccine.trim().isEmpty) return null;
    if (doseLabel is! String || doseLabel.trim().isEmpty) return null;
    if (doseNumber is! int || doseNumber < 1) return null;
    if (dueAt == null) return null;
    // A stated interval that will not parse is a corrupt schedule row, not a
    // row without an interval: refuse it rather than quietly dropping the rule.
    if (raw['minimumInterval'] != null &&
        AgeOffset.fromJson(raw['minimumInterval']) == null) {
      return null;
    }
    if (raw['upperAgeLimit'] != null &&
        AgeOffset.fromJson(raw['upperAgeLimit']) == null) {
      return null;
    }
    if (raw['minimumAge'] != null &&
        AgeOffset.fromJson(raw['minimumAge']) == null) {
      return null;
    }
    if (raw['dueAtLatest'] != null &&
        AgeOffset.fromJson(raw['dueAtLatest']) == null) {
      return null;
    }
    for (final field in const <String>[
      'endsBefore',
      'afterPrevious',
      'otherScheduleFrom',
    ]) {
      if (raw[field] != null && AgeOffset.fromJson(raw[field]) == null) {
        return null;
      }
    }
    final forSex = raw['forSex'] ?? '';
    if (forSex is! String ||
        !const <String>['', 'female', 'male'].contains(forSex)) {
      return null;
    }
    final offeredFrom = raw['offeredFrom'];
    if (offeredFrom != null &&
        (offeredFrom is! String ||
            CalendarDate.tryParse(offeredFrom) == null)) {
      return null;
    }
    return ScheduleDose(
      vaccine: vaccine.trim(),
      doseLabel: doseLabel.trim(),
      doseNumber: doseNumber,
      dueAt: dueAt,
      dueAtLatest: AgeOffset.fromJson(raw['dueAtLatest']),
      minimumAge: AgeOffset.fromJson(raw['minimumAge']),
      minimumInterval: AgeOffset.fromJson(raw['minimumInterval']),
      upperAgeLimit: AgeOffset.fromJson(raw['upperAgeLimit']),
      endsBefore: AgeOffset.fromJson(raw['endsBefore']),
      afterPrevious: AgeOffset.fromJson(raw['afterPrevious']),
      otherScheduleFrom: AgeOffset.fromJson(raw['otherScheduleFrom']),
      forSex: forSex,
      offeredFrom: offeredFrom is String
          ? CalendarDate.tryParse(offeredFrom)
          : null,
      note: raw['note'] is String ? (raw['note'] as String).trim() : '',
      sourceNote: raw['sourceNote'] is String
          ? (raw['sourceNote'] as String).trim()
          : '',
    );
  }
}

/// A published schedule, its rows, and the document they came from.
final class ImmunizationSchedule {
  const ImmunizationSchedule({
    required this.id,
    required this.name,
    required this.programme,
    required this.country,
    required this.sourceTitle,
    required this.sourcePublisher,
    required this.sourceUrl,
    required this.version,
    required this.transcribedOn,
    required this.doses,
    this.statesMinimumIntervals = false,
    this.statesMinimumAges = false,
    this.sourceNotes = const <String>[],
  });

  /// An empty schedule under a name, for the case where no attributable
  /// source could be transcribed. Nothing downstream treats this as an error —
  /// it is a schedule the clinic has to populate.
  factory ImmunizationSchedule.empty({
    required String id,
    required String name,
    required String programme,
    required String country,
    String reason = '',
  }) => ImmunizationSchedule(
    id: id,
    name: name,
    programme: programme,
    country: country,
    sourceTitle: 'not transcribed',
    sourcePublisher: 'not transcribed',
    sourceUrl: '',
    version: 'none',
    transcribedOn: '',
    doses: const <ScheduleDose>[],
    sourceNotes: <String>[if (reason.isNotEmpty) reason],
  );

  /// Stable id, e.g. `in-uip`. Stored with each child.
  final String id;

  /// Full display name of the schedule.
  final String name;

  /// The programme the schedule belongs to, by its real name, e.g.
  /// `Universal Immunization Programme (UIP)`.
  final String programme;

  /// `India` or `Philippines`.
  final String country;

  /// The document this was transcribed from, by its printed title.
  final String sourceTitle;

  /// Who published that document.
  final String sourcePublisher;

  /// Where the document was read. May be empty for an offline document, but
  /// then [sourceTitle] must identify it.
  final String sourceUrl;

  /// The version or year as the document prints it.
  final String version;

  /// `YYYY-MM-DD`: when the rows in this file were transcribed. A clinic reads
  /// this to judge how stale the file may be.
  final String transcribedOn;

  /// Whether the source document states minimum intervals between doses. When
  /// it does not, the engine cannot call an early dose invalid and says so
  /// instead of guessing.
  final bool statesMinimumIntervals;

  /// Whether the source document states minimum ages.
  final bool statesMinimumAges;

  /// Anything else worth carrying from the document.
  final List<String> sourceNotes;

  /// The rows, in the order the document lists them. May be empty.
  final List<ScheduleDose> doses;

  bool get isEmpty => doses.isEmpty;

  /// The distinct vaccines in this schedule, in first-appearance order.
  List<String> get vaccines {
    final seen = <String>[];
    for (final dose in doses) {
      if (!seen.contains(dose.vaccine)) seen.add(dose.vaccine);
    }
    return seen;
  }

  /// The doses of one vaccine, ordered by dose number.
  List<ScheduleDose> seriesFor(String vaccine) =>
      doses.where((d) => d.vaccine == vaccine).toList()
        ..sort((a, b) => a.doseNumber.compareTo(b.doseNumber));

  /// The row immediately before [dose] in its own series, or `null` for the
  /// first dose.
  ScheduleDose? previousInSeries(ScheduleDose dose) {
    ScheduleDose? best;
    for (final candidate in doses) {
      if (candidate.vaccine != dose.vaccine) continue;
      if (candidate.doseNumber >= dose.doseNumber) continue;
      if (best == null || candidate.doseNumber > best.doseNumber) {
        best = candidate;
      }
    }
    return best;
  }

  /// The sentence shown wherever this schedule's dates are shown. It is not
  /// configurable: the clinic is always the one responsible for checking the
  /// rows against the current published schedule.
  String get verifyNotice =>
      'Loaded from $sourceTitle ($sourcePublisher, $version)'
      '${transcribedOn.isEmpty ? '' : ', transcribed $transcribedOn'}. '
      'Schedules change. The clinic is responsible for verifying every row '
      'against the current published $programme schedule before giving a dose.';

  /// Reads a schedule file.
  ///
  /// Throws [FormatException] when provenance is missing or a row is
  /// malformed. This is the gate that keeps an unattributed schedule out of
  /// the engine, so it is deliberately strict: a schedule with no rows is
  /// allowed, a schedule with no source is not.
  factory ImmunizationSchedule.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('schedule file is not a JSON object');
    }
    String required(String field) {
      final value = raw[field];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('schedule is missing "$field"');
      }
      return value.trim();
    }

    final rows = raw['doses'];
    if (rows is! List) {
      throw const FormatException('schedule is missing a "doses" list');
    }
    final doses = <ScheduleDose>[];
    for (var i = 0; i < rows.length; i++) {
      final dose = ScheduleDose.fromJson(rows[i]);
      if (dose == null) {
        throw FormatException('dose row $i is malformed');
      }
      doses.add(dose);
    }

    final sourceTitle = required('sourceTitle');
    final transcribedOn = raw['transcribedOn'];
    if (doses.isNotEmpty) {
      // Rows without a transcription date cannot be aged by a clinic.
      if (transcribedOn is! String ||
          CalendarDate.tryParse(transcribedOn) == null) {
        throw const FormatException(
          'a schedule with rows must carry "transcribedOn" as YYYY-MM-DD',
        );
      }
      for (final dose in doses) {
        if (dose.sourceNote.isEmpty) {
          throw FormatException(
            'dose "${dose.key}" has no sourceNote saying where in '
            '"$sourceTitle" it was read',
          );
        }
      }
    }

    return ImmunizationSchedule(
      id: required('id'),
      name: required('name'),
      programme: required('programme'),
      country: required('country'),
      sourceTitle: sourceTitle,
      sourcePublisher: required('sourcePublisher'),
      sourceUrl: raw['sourceUrl'] is String
          ? (raw['sourceUrl'] as String).trim()
          : '',
      version: required('version'),
      transcribedOn: transcribedOn is String ? transcribedOn.trim() : '',
      statesMinimumIntervals: raw['statesMinimumIntervals'] == true,
      statesMinimumAges: raw['statesMinimumAges'] == true,
      sourceNotes: <String>[
        if (raw['sourceNotes'] is List)
          for (final note in raw['sourceNotes'] as List)
            if (note is String && note.trim().isNotEmpty) note.trim(),
      ],
      doses: doses,
    );
  }
}
