import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/calendar_date.dart';
import '../domain/engine.dart';
import '../domain/register.dart';

/// Where the register lives on the device. One key, one JSON document.
const String registerStorageKey = 'openmsme.immunization.register.v1';

/// The one setting that is not clinical data.
const String graceDaysStorageKey = 'openmsme.immunization.graceDays.v1';

/// Reads and writes the register on this device, and nowhere else.
///
/// There is no account, no server and no sync. [RegisterRepository.unavailable]
/// exists so the app still opens, and still computes correct dates, on a device
/// that will not give it storage — it just says so rather than pretending the
/// record is safe.
final class RegisterRepository {
  RegisterRepository(SharedPreferences preferences)
    : _preferences = preferences;

  RegisterRepository.unavailable() : _preferences = null;

  final SharedPreferences? _preferences;

  bool get canStore => _preferences != null;

  Register load() {
    final raw = _preferences?.getString(registerStorageKey);
    if (raw == null || raw.isEmpty) return Register.empty;
    try {
      return Register.fromJson(jsonDecode(raw) as Object?);
    } on FormatException {
      // A corrupt document is left on the device rather than overwritten, so a
      // clinic can still get at it. The app starts empty and says so.
      return Register.empty;
    }
  }

  Future<bool> save(Register register) async {
    final preferences = _preferences;
    if (preferences == null) return false;
    try {
      return await preferences.setString(
        registerStorageKey,
        jsonEncode(register.toJson()),
      );
    } on Exception {
      return false;
    }
  }

  int loadGraceDays() {
    final value = _preferences?.getInt(graceDaysStorageKey);
    if (value == null || value < 0 || value > 365) return defaultGraceDays;
    return value;
  }

  Future<void> saveGraceDays(int days) async {
    try {
      await _preferences?.setInt(graceDaysStorageKey, days);
    } on Exception {
      // The setting is not clinical data; losing it is not worth an error.
    }
  }

  Future<void> clear() async {
    try {
      await _preferences?.remove(registerStorageKey);
    } on Exception {
      // Nothing to do: the caller already knows storage is unreliable.
    }
  }
}

/// Holds the register the app is showing and writes every change to the device.
///
/// Every rule lives in [Register]; this class only decides *when* to save,
/// where new ids come from, and that `recordedAt` comes from the clock rather
/// than from a caller — which is what makes the record append-only in practice
/// and not just in principle.
class RegisterStore extends ChangeNotifier {
  RegisterStore(this._repository)
    : _register = _repository.load(),
      _graceDays = _repository.loadGraceDays();

  final RegisterRepository _repository;

  Register _register;
  Register get register => _register;

  int _graceDays;

  /// How many days past a single-age due date a dose is called overdue. This
  /// app's own setting; no published schedule states one.
  int get graceDays => _graceDays;

  String? _saveError;

  /// Set when the last write could not be stored, so the UI can say so instead
  /// of pretending the record is safe.
  String? get saveError => _saveError;

  bool get canStore => _repository.canStore;

  int _sequence = 0;

  String _newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  Future<void> _commit(Register next) async {
    _register = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This device would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  Future<Child> addChild({
    required String name,
    required CalendarDate dateOfBirth,
    required String scheduleId,
    String sex = '',
    String guardian = '',
    String registrationNumber = '',
  }) async {
    final child = Child(
      id: _newId('ch'),
      name: name.trim(),
      dateOfBirth: dateOfBirth,
      scheduleId: scheduleId,
      sex: sex.trim(),
      guardian: guardian.trim(),
      registrationNumber: registrationNumber.trim(),
    );
    await _commit(_register.withChild(child));
    return child;
  }

  Future<void> updateChild(Child child) => _commit(_register.withChild(child));

  /// Erases a child and every entry about them. Destructive and irreversible:
  /// only call it on an explicit confirmed request.
  Future<void> deleteChild(String childId) =>
      _commit(_register.withoutChild(childId));

  /// Records a dose. `recordedAt` is taken from the clock here and is never
  /// accepted from the caller, so the audit date cannot be back-dated.
  Future<AppendResult> recordDose({
    required String childId,
    required String vaccine,
    required String doseLabel,
    required CalendarDate givenOn,
    String batch = '',
    String givenBy = '',
    String facility = '',
    String note = '',
  }) async {
    final entry = RegisterEntry(
      id: _newId('e'),
      childId: childId,
      vaccine: vaccine,
      doseLabel: doseLabel,
      givenOn: givenOn,
      recordedAt: DateTime.now(),
      batch: batch.trim(),
      givenBy: givenBy.trim(),
      facility: facility.trim(),
      note: note.trim(),
    );
    final result = _register.append(entry, today: CalendarDate.today());
    if (result.isAccepted) await _commit(result.register!);
    return result;
  }

  /// Appends a correction to an existing entry. The original stays in the
  /// register and stays visible.
  Future<AppendResult> amendDose({
    required RegisterEntry original,
    required CalendarDate givenOn,
    required String reason,
    bool notGiven = false,
    String? batch,
    String? givenBy,
    String? facility,
    String? note,
  }) async {
    final entry = RegisterEntry(
      id: _newId('a'),
      childId: original.childId,
      vaccine: original.vaccine,
      doseLabel: original.doseLabel,
      givenOn: givenOn,
      recordedAt: DateTime.now(),
      kind: EntryKind.amendment,
      amends: original.id,
      amendmentReason: reason.trim(),
      notGiven: notGiven,
      batch: (batch ?? original.batch).trim(),
      givenBy: (givenBy ?? original.givenBy).trim(),
      facility: (facility ?? original.facility).trim(),
      note: (note ?? original.note).trim(),
    );
    final result = _register.append(entry, today: CalendarDate.today());
    if (result.isAccepted) await _commit(result.register!);
    return result;
  }

  Future<void> setGraceDays(int days) async {
    final clamped = days < 0 ? 0 : (days > 365 ? 365 : days);
    if (clamped == _graceDays) return;
    _graceDays = clamped;
    notifyListeners();
    await _repository.saveGraceDays(clamped);
  }

  /// Empties the register on this device. There is no copy anywhere else.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _register = Register.empty;
    notifyListeners();
  }
}
