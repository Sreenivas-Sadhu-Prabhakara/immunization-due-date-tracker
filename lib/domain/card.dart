/// The digital immunization card: the text that goes on the card and into the
/// QR code.
///
/// **The QR code is not proof of anything.** It carries a copy of what this
/// device has recorded, so a parent can show it and another clinic can read it
/// off the screen without typing. It is **not signed**, so it says nothing
/// about who issued it: anyone can generate a QR code containing any text at
/// all, including this exact format with different dates. This app therefore
/// never calls the QR code a verification, and the payload itself begins with
/// the word `UNSIGNED` so that whatever scans it sees that first.
///
/// (A signature would need a key the receiving clinic already trusts, which
/// means a key-distribution scheme this offline, account-free tool does not
/// have. An unsigned card honestly labelled is safer than a signed one that
/// looks authoritative while the reader has no way to check the key.)
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'calendar_date.dart';
import 'engine.dart';
import 'register.dart';
import 'schedule.dart';

/// The format marker, version, and the word a scanner must not miss.
const String cardFormatMarker = 'OPENMSME-IMM-CARD/1 UNSIGNED';

/// The sentence printed on the card and carried in the payload.
const String cardAuthenticityNotice =
    'This card is an unsigned copy of a local record. It carries the doses this '
    'device holds, for convenience only. It is not signed and proves nothing '
    'about who issued it or whether the doses were given.';

/// Builds the card payload: the text the QR code carries, and the text the
/// card shows.
///
/// Only doses that are actually recorded go in. Nothing that is merely due is
/// ever written to a card, because a card is a record of what happened.
String buildCardPayload({
  required Child child,
  required ImmunizationSchedule schedule,
  required Register register,
  required CalendarDate issuedOn,
}) {
  final effective = register.effectiveDosesFor(child.id);
  // In the order the schedule lists them, so two cards for the same child read
  // the same way; anything recorded against a row this schedule does not have
  // goes last rather than being dropped.
  final ordered = <RegisterEntry>[];
  for (final dose in schedule.doses) {
    final entry = effective[dose.key];
    if (entry != null) ordered.add(entry);
  }
  for (final entry in effective.values) {
    if (!ordered.contains(entry)) ordered.add(entry);
  }

  final lines = <String>[
    cardFormatMarker,
    'child: ${_escape(child.name)}',
    'dob: ${child.dateOfBirth}',
    if (child.sex.isNotEmpty) 'sex: ${_escape(child.sex)}',
    if (child.guardian.isNotEmpty) 'guardian: ${_escape(child.guardian)}',
    if (child.registrationNumber.isNotEmpty)
      'clinic-no: ${_escape(child.registrationNumber)}',
    'schedule: ${_escape(schedule.id)} | ${_escape(schedule.name)} | '
        '${_escape(schedule.version)}',
    'issued: $issuedOn',
    'doses: ${ordered.length}',
    for (final entry in ordered)
      '- ${_escape(entry.vaccine)} | ${_escape(entry.doseLabel)} | '
          '${entry.givenOn}'
          '${entry.batch.isEmpty ? '' : ' | batch ${_escape(entry.batch)}'}'
          '${entry.facility.isEmpty ? '' : ' | ${_escape(entry.facility)}'}',
    'notice: $cardAuthenticityNotice',
  ];
  return lines.join('\n');
}

/// The card as a plain-text block for the clipboard: the payload plus the
/// schedule's own provenance, which a receiving clinic needs in order to judge
/// the dates.
String buildCardText({
  required Child child,
  required ImmunizationSchedule schedule,
  required Register register,
  required ImmunizationPlan plan,
  required CalendarDate issuedOn,
}) {
  final buffer = StringBuffer()
    ..writeln(
      buildCardPayload(
        child: child,
        schedule: schedule,
        register: register,
        issuedOn: issuedOn,
      ),
    )
    ..writeln(
      'schedule-source: ${_escape(schedule.sourceTitle)} '
      '(${_escape(schedule.sourcePublisher)}, ${_escape(schedule.version)})',
    );
  if (schedule.sourceUrl.isNotEmpty) {
    buffer.writeln('schedule-url: ${schedule.sourceUrl}');
  }
  if (schedule.transcribedOn.isNotEmpty) {
    buffer.writeln('schedule-transcribed: ${schedule.transcribedOn}');
  }
  final outstanding = <DosePlan>[...plan.overdue, ...plan.dueNow];
  if (outstanding.isNotEmpty) {
    buffer.writeln('outstanding: ${outstanding.length}');
    for (final dose in outstanding) {
      buffer.writeln(
        '- ${_escape(dose.dose.vaccine)} | ${_escape(dose.dose.doseLabel)} | '
        'due ${dose.dueOn}'
        '${dose.state == DoseState.overdue ? ' | OVERDUE' : ''}',
      );
    }
  }
  buffer.writeln('verify: ${schedule.verifyNotice}');
  return buffer.toString();
}

/// Keeps a typed value from breaking the line-and-pipe format. Newlines and
/// pipes in a name would otherwise read back as extra fields.
String _escape(String value) => value
    .replaceAll('\\', r'\\')
    .replaceAll('|', r'\|')
    .replaceAll('\r\n', ' ')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\n')
    .trim();
