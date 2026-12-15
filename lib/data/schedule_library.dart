import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/schedule.dart';

/// The schedule files shipped with the app, in the order they are offered.
///
/// A clinic that wants a different schedule replaces one of these files, or
/// adds one and lists it here. Each file must carry its own provenance or
/// [ImmunizationSchedule.fromJson] refuses it — see `assets/schedules/`.
const List<String> bundledSchedulePaths = <String>[
  'assets/schedules/in-uip.json',
  'assets/schedules/in-iap.json',
  'assets/schedules/ph-nip.json',
];

/// A schedule file that could not be read, kept so the UI can say which one
/// and why instead of silently offering fewer schedules.
final class ScheduleLoadFailure {
  const ScheduleLoadFailure(this.path, this.reason);

  final String path;
  final String reason;
}

/// Every schedule the app managed to load, plus every one it could not.
final class ScheduleLibrary {
  const ScheduleLibrary(this.schedules, this.failures);

  static const ScheduleLibrary empty = ScheduleLibrary(
    <ImmunizationSchedule>[],
    <ScheduleLoadFailure>[],
  );

  final List<ImmunizationSchedule> schedules;
  final List<ScheduleLoadFailure> failures;

  bool get isEmpty => schedules.isEmpty;

  ImmunizationSchedule? byId(String id) {
    for (final schedule in schedules) {
      if (schedule.id == id) return schedule;
    }
    return null;
  }

  /// The schedule to use for [id], falling back to the first one loaded.
  /// Returns `null` only when nothing loaded at all.
  ImmunizationSchedule? resolve(String id) =>
      byId(id) ?? (schedules.isEmpty ? null : schedules.first);
}

/// Reads the bundled schedule files.
///
/// A file that will not parse is reported rather than thrown: one broken
/// schedule must not stop the clinic using the others, and the UI names the
/// broken one so somebody can fix it.
Future<ScheduleLibrary> loadBundledSchedules({
  List<String> paths = bundledSchedulePaths,
}) async {
  final schedules = <ImmunizationSchedule>[];
  final failures = <ScheduleLoadFailure>[];
  for (final path in paths) {
    try {
      final text = await rootBundle.loadString(path);
      schedules.add(ImmunizationSchedule.fromJson(jsonDecode(text) as Object?));
    } on Exception catch (error) {
      failures.add(ScheduleLoadFailure(path, error.toString()));
    }
  }
  return ScheduleLibrary(schedules, failures);
}
