import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../data/schedule_library.dart';

/// Makes the one [RegisterStore] reachable from any screen without a
/// state-management package: an [InheritedNotifier] is exactly this, and it is
/// already in the SDK.
class RegisterScope extends InheritedNotifier<RegisterStore> {
  const RegisterScope({
    required RegisterStore super.notifier,
    required super.child,
    super.key,
  });

  static RegisterStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RegisterScope>();
    assert(scope?.notifier != null, 'No RegisterScope above this widget');
    return scope!.notifier!;
  }
}

/// The schedules, loaded once at start-up. They never change while the app
/// runs, so this is a plain [InheritedWidget].
class ScheduleScope extends InheritedWidget {
  const ScheduleScope({required this.library, required super.child, super.key});

  final ScheduleLibrary library;

  static ScheduleLibrary of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ScheduleScope>();
    assert(scope != null, 'No ScheduleScope above this widget');
    return scope!.library;
  }

  @override
  bool updateShouldNotify(ScheduleScope oldWidget) =>
      oldWidget.library != library;
}
