import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/register_store.dart';
import 'data/schedule_library.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app storage, the app still opens and still
  // computes correct dates — it just says it cannot keep what you record,
  // rather than refusing to start.
  RegisterRepository repository;
  try {
    repository = RegisterRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = RegisterRepository.unavailable();
  }

  runApp(
    ImmunizationApp(
      store: RegisterStore(repository),
      library: await loadBundledSchedules(),
    ),
  );
}

/// The store and the schedules are created in [main] and live as long as the
/// process, so this widget does not own them and does not dispose them.
class ImmunizationApp extends StatelessWidget {
  const ImmunizationApp({
    required this.store,
    required this.library,
    super.key,
  });

  final RegisterStore store;
  final ScheduleLibrary library;

  @override
  Widget build(BuildContext context) {
    return ScheduleScope(
      library: library,
      child: RegisterScope(
        notifier: store,
        child: MaterialApp(
          title: 'Immunization due dates',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const HomeScreen(),
        ),
      ),
    );
  }
}
