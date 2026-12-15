import 'package:flutter/material.dart';

import '../domain/engine.dart';

/// The look of the app, built for one situation: a clinic nurse with a queue,
/// a parent holding a baby, and a card to fill in.
///
/// No font is loaded from anywhere. The app uses the platform's own typeface,
/// so it starts instantly, works offline, and fetches nothing.
class AppTheme {
  AppTheme._();

  /// The one brand colour.
  static const Color accent = Color(0xFF1D4ED8);

  /// Late, and the first thing to look at.
  static const Color overdueInk = Color(0xFFB42318);

  /// Due today.
  static const Color dueInk = Color(0xFFB54708);

  /// Recorded and consistent with the schedule.
  static const Color givenInk = Color(0xFF15803D);

  /// Nothing smaller than this is ever tapped.
  static const double tapTarget = 52;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: base.textTheme.copyWith(
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      dividerTheme: const DividerThemeData(space: 1, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// The colour a dose status is shown in.
  static Color inkFor(DoseState state, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    switch (state) {
      case DoseState.overdue:
      case DoseState.givenTooEarly:
        return dark ? const Color(0xFFFF8A80) : overdueInk;
      case DoseState.due:
      case DoseState.givenEarlyUnverifiable:
        return dark ? const Color(0xFFFFC46B) : dueInk;
      case DoseState.given:
        return dark ? const Color(0xFF7BDCA0) : givenInk;
      case DoseState.notYetDue:
        return scheme.onSurfaceVariant;
    }
  }

  /// The one word that goes on a status chip.
  static String labelFor(DoseState state) {
    switch (state) {
      case DoseState.overdue:
        return 'Overdue';
      case DoseState.due:
        return 'Due';
      case DoseState.notYetDue:
        return 'Upcoming';
      case DoseState.given:
        return 'Given';
      case DoseState.givenEarlyUnverifiable:
        return 'Given early — check';
      case DoseState.givenTooEarly:
        return 'Given too early — invalid';
    }
  }
}
