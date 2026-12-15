/// The immunization register: children, and what they were given.
///
/// An immunization entry is a medical record, so this register is
/// **append-only**. Nothing is ever edited and nothing is ever deleted. A
/// mistake is corrected by appending a new entry that references the one it
/// corrects, and the original stays visible in the history.
///
/// Two dates are kept for every entry and they are not the same thing:
///
/// * `givenOn` — the day the dose went into the arm. It may be in the past,
///   because transcribing a paper card the parent brings in is the normal case
///   in a clinic. It may never be in the future.
/// * `recordedAt` — when this row was written. Set by the app from the clock,
///   never supplied by the caller, so the audit trail cannot be back-dated
///   even when the clinical date legitimately is historic.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'calendar_date.dart';

/// A child the register holds doses for.
final class Child {
  const Child({
    required this.id,
    required this.name,
    required this.dateOfBirth,
    required this.scheduleId,
    this.sex = '',
    this.guardian = '',
    this.registrationNumber = '',
  });

  final String id;
  final String name;
  final CalendarDate dateOfBirth;

  /// Which schedule this child is being followed on, by [ImmunizationSchedule.id].
  final String scheduleId;

  /// Free text, as written on the clinic's own form. Not an enumeration,
  /// because this app has no business narrowing what a clinic records.
  final String sex;

  /// Parent or guardian name, as the clinic records it.
  final String guardian;

  /// The clinic's own number for this child, if it uses one. This app invents
  /// no identifier beyond its internal [id] and makes no claim about any
  /// national register.
  final String registrationNumber;

  /// Age in whole days on [on].
  int ageInDaysOn(CalendarDate on) => dateOfBirth.daysUntil(on);

  /// `1 year 2 months`, `6 weeks`, `3 days` — the way a clinic says it.
  String ageLabelOn(CalendarDate on) {
    if (on.isBefore(dateOfBirth)) return 'not yet born';
    var months =
        (on.year * 12 + on.month) - (dateOfBirth.year * 12 + dateOfBirth.month);
    if (on.day < dateOfBirth.day) months -= 1;
    if (months < 1) {
      final days = dateOfBirth.daysUntil(on);
      if (days < 14) return days == 1 ? '1 day' : '$days days';
      final weeks = days ~/ 7;
      return weeks == 1 ? '1 week' : '$weeks weeks';
    }
    final years = months ~/ 12;
    final restMonths = months % 12;
    if (years == 0) return restMonths == 1 ? '1 month' : '$restMonths months';
    final yearPart = years == 1 ? '1 year' : '$years years';
    if (restMonths == 0) return yearPart;
    return '$yearPart ${restMonths == 1 ? '1 month' : '$restMonths months'}';
  }

  Child copyWith({
    String? name,
    CalendarDate? dateOfBirth,
    String? scheduleId,
  }) => Child(
    id: id,
    name: name ?? this.name,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
    scheduleId: scheduleId ?? this.scheduleId,
    sex: sex,
    guardian: guardian,
    registrationNumber: registrationNumber,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'dateOfBirth': dateOfBirth.toString(),
    'scheduleId': scheduleId,
    'sex': sex,
    'guardian': guardian,
    'registrationNumber': registrationNumber,
  };

  static Child? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    final dob = raw['dateOfBirth'];
    final scheduleId = raw['scheduleId'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String) return null;
    if (scheduleId is! String) return null;
    final dateOfBirth = dob is String ? CalendarDate.tryParse(dob) : null;
    if (dateOfBirth == null) return null;
    return Child(
      id: id,
      name: name,
      dateOfBirth: dateOfBirth,
      scheduleId: scheduleId,
      sex: raw['sex'] is String ? raw['sex'] as String : '',
      guardian: raw['guardian'] is String ? raw['guardian'] as String : '',
      registrationNumber: raw['registrationNumber'] is String
          ? raw['registrationNumber'] as String
          : '',
    );
  }
}

/// Why an entry was appended.
enum EntryKind {
  /// A dose was given.
  administered,

  /// A correction to an earlier entry. It carries the corrected details and
  /// points at the entry it supersedes; the original is never touched.
  amendment,
}

/// One append-only line in the register.
final class RegisterEntry {
  const RegisterEntry({
    required this.id,
    required this.childId,
    required this.vaccine,
    required this.doseLabel,
    required this.givenOn,
    required this.recordedAt,
    this.kind = EntryKind.administered,
    this.amends,
    this.amendmentReason = '',
    this.notGiven = false,
    this.batch = '',
    this.givenBy = '',
    this.facility = '',
    this.note = '',
  });

  final String id;
  final String childId;

  /// Must match a [ScheduleDose.vaccine] in the child's schedule for the dose
  /// to appear against that row.
  final String vaccine;
  final String doseLabel;

  /// The clinical date the dose was administered.
  final CalendarDate givenOn;

  /// When this row was written. Set from the clock by the store, never by a
  /// caller — this is the append-only audit date.
  final DateTime recordedAt;

  final EntryKind kind;

  /// For an amendment, the [id] of the entry it corrects.
  final String? amends;

  /// Why the amendment was made. Required for an amendment.
  final String amendmentReason;

  /// An amendment may state that the dose was not in fact given at all, which
  /// takes the dose back out of the record without deleting anything.
  final bool notGiven;

  final String batch;
  final String givenBy;
  final String facility;
  final String note;

  /// Identifies which schedule row this entry is about.
  String get doseKey => '$vaccine#$doseLabel';

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'childId': childId,
    'vaccine': vaccine,
    'doseLabel': doseLabel,
    'givenOn': givenOn.toString(),
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'kind': kind.name,
    if (amends != null) 'amends': amends,
    'amendmentReason': amendmentReason,
    'notGiven': notGiven,
    'batch': batch,
    'givenBy': givenBy,
    'facility': facility,
    'note': note,
  };

  static RegisterEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final childId = raw['childId'];
    final vaccine = raw['vaccine'];
    final doseLabel = raw['doseLabel'];
    final givenOn = raw['givenOn'] is String
        ? CalendarDate.tryParse(raw['givenOn'] as String)
        : null;
    final recordedAt = raw['recordedAt'] is String
        ? DateTime.tryParse(raw['recordedAt'] as String)
        : null;
    if (id is! String || id.isEmpty) return null;
    if (childId is! String || vaccine is! String || doseLabel is! String) {
      return null;
    }
    if (givenOn == null || recordedAt == null) return null;
    return RegisterEntry(
      id: id,
      childId: childId,
      vaccine: vaccine,
      doseLabel: doseLabel,
      givenOn: givenOn,
      recordedAt: recordedAt,
      kind: raw['kind'] == EntryKind.amendment.name
          ? EntryKind.amendment
          : EntryKind.administered,
      amends: raw['amends'] is String ? raw['amends'] as String : null,
      amendmentReason: raw['amendmentReason'] is String
          ? raw['amendmentReason'] as String
          : '',
      notGiven: raw['notGiven'] == true,
      batch: raw['batch'] is String ? raw['batch'] as String : '',
      givenBy: raw['givenBy'] is String ? raw['givenBy'] as String : '',
      facility: raw['facility'] is String ? raw['facility'] as String : '',
      note: raw['note'] is String ? raw['note'] as String : '',
    );
  }
}

/// Why an append was refused.
enum AppendRefusal {
  /// `givenOn` is after today. A dose cannot be recorded before it is given.
  givenInTheFuture,

  /// `givenOn` is before the child's date of birth.
  givenBeforeBirth,

  /// The child is not in this register.
  unknownChild,

  /// An amendment referenced an entry that is not here.
  unknownOriginal,

  /// An amendment referenced an entry that a later amendment has already
  /// superseded. Amend the current version, so the chain stays single-file and
  /// readable.
  originalAlreadyAmended,

  /// An amendment with no reason. A correction to a medical record has to say
  /// why.
  amendmentWithoutReason,

  /// An amendment that moved the dose to a different vaccine or dose number.
  /// That is a different dose, so it is a new entry plus a "not given"
  /// amendment, not one correction.
  amendmentChangesDose,

  /// An entry about a dose that is already recorded and not withdrawn. Giving
  /// the same dose twice is a clinical event the clinic must describe in its
  /// own words, not something this app records silently.
  doseAlreadyRecorded,
}

/// The result of trying to append: either the new register, or why not.
final class AppendResult {
  const AppendResult.accepted(this.register) : refusal = null, detail = '';
  const AppendResult.refused(this.refusal, this.detail) : register = null;

  final Register? register;
  final AppendRefusal? refusal;
  final String detail;

  bool get isAccepted => register != null;
}

/// Every child and every dose entry, append-only.
final class Register {
  const Register({
    this.children = const <Child>[],
    this.entries = const <RegisterEntry>[],
  });

  static const Register empty = Register();

  final List<Child> children;

  /// Every entry ever appended, in the order they were appended. Nothing is
  /// ever removed from this list.
  final List<RegisterEntry> entries;

  Child? childById(String id) {
    for (final child in children) {
      if (child.id == id) return child;
    }
    return null;
  }

  Register withChild(Child child) {
    final next = <Child>[
      for (final existing in children)
        if (existing.id == child.id) child else existing,
    ];
    if (!next.any((c) => c.id == child.id)) next.add(child);
    return Register(children: next, entries: entries);
  }

  /// Removes a child **and every entry about them**. This is the only
  /// destructive operation in the app and exists so a parent can have the
  /// record erased; see the README on who can read the store. Call it only on
  /// an explicit confirmed request.
  Register withoutChild(String childId) => Register(
    children: children.where((c) => c.id != childId).toList(),
    entries: entries.where((e) => e.childId != childId).toList(),
  );

  List<RegisterEntry> entriesFor(String childId) =>
      entries.where((e) => e.childId == childId).toList();

  /// Whether a later amendment supersedes [entryId].
  bool isSuperseded(String entryId) =>
      entries.any((e) => e.kind == EntryKind.amendment && e.amends == entryId);

  /// The entry currently in force for [entryId]: follow the amendment chain to
  /// its end.
  RegisterEntry? currentVersionOf(String entryId) {
    var current = entries.where((e) => e.id == entryId).firstOrNull;
    if (current == null) return null;
    final seen = <String>{entryId};
    while (true) {
      final next = entries
          .where(
            (e) => e.kind == EntryKind.amendment && e.amends == current!.id,
          )
          .firstOrNull;
      if (next == null || !seen.add(next.id)) return current;
      current = next;
    }
  }

  /// Every version of the dose [entryId] describes, oldest first, so the
  /// history can be shown exactly as it happened.
  List<RegisterEntry> amendmentChain(String entryId) {
    final chain = <RegisterEntry>[];
    var current = entries.where((e) => e.id == entryId).firstOrNull;
    final seen = <String>{};
    while (current != null && seen.add(current.id)) {
      chain.add(current);
      current = entries
          .where(
            (e) => e.kind == EntryKind.amendment && e.amends == current!.id,
          )
          .firstOrNull;
    }
    return chain;
  }

  /// The dose currently recorded against each schedule row for [childId], by
  /// [RegisterEntry.doseKey].
  ///
  /// Built by walking the amendment chains: an entry that an amendment has
  /// superseded does not appear, and neither does one an amendment withdrew.
  Map<String, RegisterEntry> effectiveDosesFor(String childId) {
    final result = <String, RegisterEntry>{};
    for (final entry in entries) {
      if (entry.childId != childId) continue;
      if (entry.kind != EntryKind.administered) continue;
      final current = currentVersionOf(entry.id);
      if (current == null || current.notGiven) continue;
      result[current.doseKey] = current;
    }
    return result;
  }

  /// Appends [entry], or refuses it with a reason.
  ///
  /// [today] is passed in rather than read from the clock so that the rule is
  /// testable; the store always passes the real today.
  AppendResult append(RegisterEntry entry, {required CalendarDate today}) {
    final child = childById(entry.childId);
    if (child == null) {
      return AppendResult.refused(
        AppendRefusal.unknownChild,
        'No child with id "${entry.childId}" in this register.',
      );
    }
    if (entry.givenOn.isAfter(today)) {
      return AppendResult.refused(
        AppendRefusal.givenInTheFuture,
        'A dose cannot be recorded for ${entry.givenOn.readable}, which is in '
        'the future.',
      );
    }
    if (entry.givenOn.isBefore(child.dateOfBirth)) {
      return AppendResult.refused(
        AppendRefusal.givenBeforeBirth,
        'A dose cannot be recorded for ${entry.givenOn.readable}, before '
        '${child.name.isEmpty ? 'the child' : child.name} was born on '
        '${child.dateOfBirth.readable}.',
      );
    }

    if (entry.kind == EntryKind.amendment) {
      final original = entries.where((e) => e.id == entry.amends).firstOrNull;
      if (entry.amends == null || original == null) {
        return AppendResult.refused(
          AppendRefusal.unknownOriginal,
          'The entry this correction refers to is not in the register.',
        );
      }
      if (isSuperseded(original.id)) {
        return AppendResult.refused(
          AppendRefusal.originalAlreadyAmended,
          'That entry has already been corrected. Correct the current version '
          'instead, so the history stays in one line.',
        );
      }
      if (entry.amendmentReason.trim().isEmpty) {
        return AppendResult.refused(
          AppendRefusal.amendmentWithoutReason,
          'A correction to an immunization record must say why it was made.',
        );
      }
      if (original.doseKey != entry.doseKey) {
        return AppendResult.refused(
          AppendRefusal.amendmentChangesDose,
          'A correction cannot move the record to a different dose. Withdraw '
          '"${original.doseKey}" and record "${entry.doseKey}" separately.',
        );
      }
    } else {
      final existing = effectiveDosesFor(entry.childId)[entry.doseKey];
      if (existing != null) {
        return AppendResult.refused(
          AppendRefusal.doseAlreadyRecorded,
          '${entry.doseKey} is already recorded as given on '
          '${existing.givenOn.readable}. Correct that entry instead.',
        );
      }
    }

    return AppendResult.accepted(
      Register(children: children, entries: <RegisterEntry>[...entries, entry]),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'children': <Object?>[for (final child in children) child.toJson()],
    'entries': <Object?>[for (final entry in entries) entry.toJson()],
  };

  /// Reads a stored register, skipping any row it cannot parse rather than
  /// losing the whole book to one bad line.
  static Register fromJson(Object? raw) {
    if (raw is! Map) return Register.empty;
    return Register(
      children: <Child>[
        if (raw['children'] is List)
          for (final item in raw['children'] as List)
            if (Child.fromJson(item) case final Child child) child,
      ],
      entries: <RegisterEntry>[
        if (raw['entries'] is List)
          for (final item in raw['entries'] as List)
            if (RegisterEntry.fromJson(item) case final RegisterEntry entry)
              entry,
      ],
    );
  }
}
