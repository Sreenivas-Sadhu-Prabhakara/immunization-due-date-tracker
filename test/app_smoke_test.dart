import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immunization_tracker/data/register_store.dart';
import 'package:immunization_tracker/data/schedule_library.dart';
import 'package:immunization_tracker/domain/calendar_date.dart';
import 'package:immunization_tracker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Drives the app end to end once: add a child, see the plan, record a dose,
/// and open the card. The point is that the pieces are wired together and that
/// the two things the UI must never stop saying — which schedule is loaded,
/// and that the QR proves nothing — are on screen.
void main() {
  late RegisterStore store;
  late ScheduleLibrary library;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = RegisterStore(
      RegisterRepository(await SharedPreferences.getInstance()),
    );
    library = await loadBundledSchedules();
  });

  tearDown(() => store.dispose());

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(ImmunizationApp(store: store, library: library));
    await tester.pumpAndSettle();
  }

  /// The sheets are long scrolling lists, so a button near the bottom is only
  /// built once it is scrolled towards.
  Future<void> tapAfterScrolling(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the bundled schedules load into the running app', (
    tester,
  ) async {
    await start(tester);
    expect(library.failures, isEmpty);
    expect(library.schedules, hasLength(3));
    expect(find.text('Immunization due dates'), findsOneWidget);
    expect(find.text('No children yet'), findsOneWidget);
  });

  testWidgets('a child can be added and gets a dated plan', (tester) async {
    await start(tester);

    await tester.tap(find.text('Add child'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, "Child's name"),
      'Asha',
    );
    // Six weeks old today, so the 6-week doses are due and the birth doses are
    // overdue.
    final dob = CalendarDate.today().addWeeks(-6);
    await tester.enterText(
      find.widgetWithText(TextField, 'Date of birth (YYYY-MM-DD)'),
      dob.toString(),
    );
    await tester.pumpAndSettle();

    // The schedule and its verification notice are on the form itself.
    expect(find.textContaining('clinic is responsible'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'Add child'));
    await tester.pumpAndSettle();

    expect(store.register.children, hasLength(1));
    expect(store.register.children.single.dateOfBirth, dob);
    expect(find.textContaining('Born ${dob.readable}'), findsOneWidget);
    // Which schedule produced these dates is never off the screen.
    expect(find.textContaining('clinic is responsible'), findsOneWidget);
    // Six weeks old: the birth doses are late and the 6-week doses are due.
    expect(find.textContaining('Overdue ('), findsOneWidget);
    expect(find.textContaining('BCG · Single'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Due now ('),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('Due now ('), findsOneWidget);
    expect(find.textContaining('Pentavalent'), findsWidgets);
  });

  testWidgets('a dose can be recorded and lands on the card', (tester) async {
    await start(tester);
    final child = await store.addChild(
      name: 'Asha',
      dateOfBirth: CalendarDate.today().addWeeks(-6),
      scheduleId: 'in-uip',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Asha'));
    await tester.pumpAndSettle();

    // Open the first overdue dose and record it.
    await tester.tap(find.textContaining('BCG · Single').first);
    await tester.pumpAndSettle();
    expect(find.text('The window'), findsOneWidget);

    await tapAfterScrolling(
      tester,
      find.widgetWithText(FilledButton, 'Record this dose'),
    );
    await tapAfterScrolling(
      tester,
      find.widgetWithText(FilledButton, 'Record dose'),
    );

    final recorded = store.register.effectiveDosesFor(child.id);
    expect(recorded.keys, contains('BCG#Single'));
    expect(recorded['BCG#Single']!.givenOn, CalendarDate.today());
    // recordedAt is set by the store from the clock, never typed.
    expect(
      CalendarDate.fromLocal(recorded['BCG#Single']!.recordedAt),
      CalendarDate.today(),
    );

    // The card shows it, and says what the QR is not.
    await tester.tap(find.byTooltip('Immunization card'));
    await tester.pumpAndSettle();
    expect(find.text('Doses recorded (1)'), findsOneWidget);
    expect(find.textContaining('proves nothing'), findsWidgets);
    expect(find.textContaining('not proof of it'), findsOneWidget);
  });

  testWidgets('a date of birth that is not on the calendar is refused', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.text('Add child'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Date of birth (YYYY-MM-DD)'),
      '2026-02-30',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add child'));
    await tester.pumpAndSettle();

    expect(store.register.children, isEmpty);
    expect(
      find.textContaining('not on the calendar is refused'),
      findsOneWidget,
    );
  });

  testWidgets('a date of birth in the future is refused', (tester) async {
    await start(tester);
    await tester.tap(find.text('Add child'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Date of birth (YYYY-MM-DD)'),
      CalendarDate.today().addDays(1).toString(),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add child'));
    await tester.pumpAndSettle();

    expect(store.register.children, isEmpty);
    expect(find.text('That date is in the future.'), findsOneWidget);
  });

  testWidgets('the schedules screen shows every source', (tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('Schedules'));
    await tester.pumpAndSettle();

    for (final schedule in library.schedules) {
      expect(find.text(schedule.name), findsOneWidget);
    }
    expect(
      find.textContaining('verify them against the current published'),
      findsOneWidget,
    );
  });

  testWidgets('settings says who can read the store', (tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Where this data lives'), findsOneWidget);
    expect(find.textContaining('Who can read it'), findsOneWidget);
    expect(
      find.textContaining('makes no network calls at all'),
      findsOneWidget,
    );
  });
}
