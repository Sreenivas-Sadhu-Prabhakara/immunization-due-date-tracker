/// The scheduling engine: date of birth plus a schedule plus what has already
/// been given, turned into one row per dose with a window and a status.
///
/// This is the whole point of the tool, and it is pure date arithmetic on
/// [CalendarDate] — no clock, no time zone, no device. `today` is always
/// passed in, so every rule below is exhaustively testable and the tests are
/// the real check on this file.
///
/// Three things are kept apart on purpose, because conflating them is how a
/// child gets injected at the wrong interval:
///
/// 1. **What the schedule says.** [DosePlan.dueOn] and [DosePlan.latestOn] come
///    from the date of birth and the published row, and never move.
/// 2. **When this child may actually receive it.** [DosePlan.giveableFrom] also
///    takes in the minimum age the schedule states and the minimum interval
///    from the dose actually given before it. For a child starting late this is
///    later than the published age — that is catch-up, and it falls out of the
///    same arithmetic rather than being a separate mode.
/// 3. **Whether it is late.** [DosePlan.overdueFrom] closes the window.
///
/// Where the published schedule does **not** state a minimum age or a minimum
/// interval, this engine says so rather than inventing one. An early dose is
/// then flagged for the clinic to check, never silently accepted.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'calendar_date.dart';
import 'register.dart';
import 'schedule.dart';

/// Where one dose stands today.
enum DoseState {
  /// Recorded, and consistent with every rule the schedule states.
  given,

  /// Recorded earlier than the published due age, where the schedule states no
  /// minimum age and no minimum interval for this dose. The engine cannot call
  /// it valid or invalid, so it is flagged for the clinic to check against the
  /// published schedule.
  givenEarlyUnverifiable,

  /// Recorded earlier than a minimum the schedule *does* state — before the
  /// minimum age, or less than the minimum interval after the previous dose.
  /// Invalid: a dose given too early may not count.
  givenTooEarly,

  /// Cannot be given yet: [DosePlan.giveableFrom] is in the future.
  notYetDue,

  /// Due now and still inside its window.
  due,

  /// Past its window and not recorded.
  overdue,
}

extension DoseStateFacts on DoseState {
  bool get isRecorded =>
      this == DoseState.given ||
      this == DoseState.givenEarlyUnverifiable ||
      this == DoseState.givenTooEarly;

  /// Whether this state needs someone to look at it.
  bool get needsAttention =>
      this == DoseState.overdue ||
      this == DoseState.due ||
      this == DoseState.givenTooEarly ||
      this == DoseState.givenEarlyUnverifiable;
}

/// One schedule row, dated for one child.
final class DosePlan {
  const DosePlan({
    required this.dose,
    required this.dueOn,
    required this.giveableFrom,
    required this.overdueFrom,
    required this.state,
    this.latestOn,
    this.minimumAgeOn,
    this.earliestByInterval,
    this.given,
    this.warning = '',
    this.blockedByPreviousDose = false,
    this.daysEarly = 0,
  });

  /// The published row this plan is for.
  final ScheduleDose dose;

  /// Date of birth plus the published due age. What the schedule says, always.
  final CalendarDate dueOn;

  /// The upper end of the published range, where the row gives one.
  final CalendarDate? latestOn;

  /// Date of birth plus the minimum age the schedule states, where it states
  /// one. `null` means the schedule does not state a minimum age.
  final CalendarDate? minimumAgeOn;

  /// The previous dose's date plus the minimum interval, where both are known.
  /// `null` when the schedule states no interval or the previous dose is not
  /// recorded.
  final CalendarDate? earliestByInterval;

  /// The earliest date this child may receive this dose: the latest of birth,
  /// [minimumAgeOn] and [earliestByInterval]. For a child who started late
  /// this is the catch-up date.
  final CalendarDate giveableFrom;

  /// The day the dose counts as late.
  final CalendarDate overdueFrom;

  final DoseState state;

  /// The entry currently in force for this dose, if it has been recorded.
  final RegisterEntry? given;

  /// Plain words for whatever the clinic has to look at.
  final String warning;

  /// The previous dose of this vaccine is not recorded, so this one cannot be
  /// given yet whatever the dates say.
  final bool blockedByPreviousDose;

  /// How many days before [giveableFrom] or [dueOn] the dose was recorded.
  final int daysEarly;

  bool get isGiven => state.isRecorded;

  /// Days from [on] to [giveableFrom]; negative once it can be given.
  int daysUntilGiveable(CalendarDate on) => on.daysUntil(giveableFrom);

  /// Days late on [on]; 0 when not overdue.
  int daysOverdueOn(CalendarDate on) {
    if (state != DoseState.overdue) return 0;
    final late = overdueFrom.daysUntil(on);
    return late < 0 ? 0 : late + 1;
  }
}

/// Every dose for one child, dated and sorted.
final class ImmunizationPlan {
  const ImmunizationPlan({
    required this.child,
    required this.schedule,
    required this.today,
    required this.doses,
  });

  final Child child;
  final ImmunizationSchedule schedule;
  final CalendarDate today;

  /// One row per published dose, ordered by the date the child may receive it,
  /// then by the published age, then by vaccine and dose number — so the thing
  /// to do next is at the top.
  final List<DosePlan> doses;

  List<DosePlan> get overdue =>
      doses.where((d) => d.state == DoseState.overdue).toList();
  List<DosePlan> get dueNow =>
      doses.where((d) => d.state == DoseState.due).toList();
  List<DosePlan> get upcoming =>
      doses.where((d) => d.state == DoseState.notYetDue).toList();
  List<DosePlan> get recorded => doses.where((d) => d.isGiven).toList();

  /// Doses recorded with a problem the clinic has to look at.
  List<DosePlan> get flagged => doses
      .where(
        (d) =>
            d.state == DoseState.givenTooEarly ||
            d.state == DoseState.givenEarlyUnverifiable,
      )
      .toList();

  /// Everything that can be given today — overdue and due together, in the
  /// order to give them.
  List<DosePlan> get giveableToday => doses
      .where(
        (d) =>
            (d.state == DoseState.due || d.state == DoseState.overdue) &&
            !d.blockedByPreviousDose,
      )
      .toList();

  /// The next date on which anything becomes giveable, or `null` when
  /// everything outstanding can already be given or the schedule is finished.
  CalendarDate? get nextVisit {
    CalendarDate? soonest;
    for (final plan in doses) {
      if (plan.isGiven) continue;
      if (plan.giveableFrom.isOnOrBefore(today)) continue;
      if (soonest == null || plan.giveableFrom.isBefore(soonest)) {
        soonest = plan.giveableFrom;
      }
    }
    return soonest;
  }
}

/// How long after the due date a dose is called overdue, where the published
/// schedule gives a single age rather than a range.
///
/// **This is this app's own setting, not part of any published schedule.** The
/// schedules name an age, not a grace period, so the number has to come from
/// somewhere and it comes from here, where it is visible and editable rather
/// than buried in the arithmetic.
const int defaultGraceDays = 14;

/// Builds the plan for one child.
///
/// [today] is required rather than read from the clock so that every rule is
/// testable and so that the whole engine stays free of time zones.
ImmunizationPlan buildPlan({
  required Child child,
  required ImmunizationSchedule schedule,
  required Register register,
  required CalendarDate today,
  int graceDays = defaultGraceDays,
}) {
  final effective = register.effectiveDosesFor(child.id);
  final dob = child.dateOfBirth;
  final plans = <DosePlan>[];

  final sex = sexOf(child.sex);
  for (final dose in schedule.doses) {
    final previous = schedule.previousInSeries(dose);
    final previousGiven = previous == null ? null : effective[previous.key];
    final given = effective[dose.key];

    final endsOn = dose.endsBefore?.from(dob);
    // A dose already recorded always stays in the plan. One not recorded is
    // left out only when the child plainly cannot have it under this
    // schedule: recorded as the other sex, or its window closed before the
    // programme began offering it.
    if (given == null) {
      if (dose.forSex.isNotEmpty && sex.isNotEmpty && sex != dose.forSex) {
        continue;
      }
      if (endsOn != null &&
          dose.offeredFrom != null &&
          endsOn.isOnOrBefore(dose.offeredFrom!)) {
        continue;
      }
    }

    var dueOn = dose.dueAt.from(dob);
    // A dose timed from the previous one is due that long after the day the
    // previous one was actually given, and never before its published age.
    if (dose.afterPrevious != null && previousGiven != null) {
      dueOn = CalendarDate.max(
        dueOn,
        dose.afterPrevious!.from(previousGiven.givenOn),
      );
    }
    final latestOn = dose.dueAtLatest?.from(dob) ?? endsOn?.addDays(-1);
    final minimumAgeOn = dose.minimumAge?.from(dob);
    final earliestByInterval =
        (previousGiven != null && dose.minimumInterval != null)
        // The interval is measured from the day the previous dose was actually
        // given, not from the day it was due.
        ? dose.minimumInterval!.from(previousGiven.givenOn)
        : null;

    // The earliest date this child may receive this dose. Never before birth,
    // never before a minimum age the schedule states, never sooner than a
    // minimum interval after the dose actually given before it.
    var giveableFrom = dob;
    if (minimumAgeOn != null) {
      giveableFrom = CalendarDate.max(giveableFrom, minimumAgeOn);
    }
    if (earliestByInterval != null) {
      giveableFrom = CalendarDate.max(giveableFrom, earliestByInterval);
    }
    // With nothing else to go on, the published due date is the earliest we
    // would plan for, though it is not a minimum the schedule states.
    if (minimumAgeOn == null && earliestByInterval == null) {
      giveableFrom = CalendarDate.max(giveableFrom, dueOn);
    }
    // Not before the programme offered it at all.
    if (dose.offeredFrom != null) {
      giveableFrom = CalendarDate.max(giveableFrom, dose.offeredFrom!);
    }

    final blocked = previous != null && previousGiven == null && given == null;

    // A series begun at or after [ScheduleDose.otherScheduleFrom], or not yet
    // begun when the child is already that age, is on a schedule this file
    // does not generate.
    final otherFrom = dose.otherScheduleFrom?.from(dob);
    final startedOn = previous == null
        ? given?.givenOn
        : previousGiven?.givenOn;
    final onOtherSchedule =
        otherFrom != null &&
        (startedOn != null
            ? startedOn.isOnOrAfter(otherFrom)
            : previous == null && today.isOnOrAfter(otherFrom));

    final overdueFrom = CalendarDate.max(
      latestOn == null ? dueOn.addDays(graceDays) : latestOn.addDays(1),
      // A dose can never be late before the day it could first be given.
      giveableFrom.addDays(1),
    );

    plans.add(
      _assess(
        dose: dose,
        dueOn: dueOn,
        latestOn: latestOn,
        minimumAgeOn: minimumAgeOn,
        earliestByInterval: earliestByInterval,
        giveableFrom: giveableFrom,
        overdueFrom: overdueFrom,
        given: given,
        previous: previous,
        previousGiven: previousGiven,
        blocked: blocked,
        today: today,
        schedule: schedule,
        pastUpperAgeLimit:
            dose.upperAgeLimit != null &&
            today.isAfter(dose.upperAgeLimit!.from(dob)),
        pastEndsBefore: endsOn != null && today.isOnOrAfter(endsOn),
        sexUnknown: dose.forSex.isNotEmpty && sex.isEmpty,
        onOtherSchedule: onOtherSchedule,
      ),
    );
  }

  plans.sort(_byWhatToDoNext);

  return ImmunizationPlan(
    child: child,
    schedule: schedule,
    today: today,
    doses: plans,
  );
}

/// Decides the state of one dose and the words that go with it.
DosePlan _assess({
  required ScheduleDose dose,
  required CalendarDate dueOn,
  required CalendarDate? latestOn,
  required CalendarDate? minimumAgeOn,
  required CalendarDate? earliestByInterval,
  required CalendarDate giveableFrom,
  required CalendarDate overdueFrom,
  required RegisterEntry? given,
  required ScheduleDose? previous,
  required RegisterEntry? previousGiven,
  required bool blocked,
  required CalendarDate today,
  required ImmunizationSchedule schedule,
  required bool pastUpperAgeLimit,
  bool pastEndsBefore = false,
  bool sexUnknown = false,
  bool onOtherSchedule = false,
}) {
  // Said on every state, given or not: this is about the whole series.
  final otherNote = onOtherSchedule
      ? 'This series began, or is starting, at ${dose.otherScheduleFrom!.label} '
            'of age or older, when ${schedule.programme} gives this vaccine on a '
            'different schedule that this plan does not show: read the note on '
            'this dose, and do not count the series complete from this plan.'
      : '';
  DosePlan make(DoseState state, {String warning = '', int daysEarly = 0}) =>
      DosePlan(
        dose: dose,
        dueOn: dueOn,
        latestOn: latestOn,
        minimumAgeOn: minimumAgeOn,
        earliestByInterval: earliestByInterval,
        giveableFrom: giveableFrom,
        overdueFrom: overdueFrom,
        state: state,
        given: given,
        warning: [warning, otherNote].where((w) => w.isNotEmpty).join(' '),
        blockedByPreviousDose: blocked,
        daysEarly: daysEarly,
      );

  if (given != null) {
    // Invalid before anything else: a minimum the schedule actually states and
    // the dose was given before it.
    if (minimumAgeOn != null && given.givenOn.isBefore(minimumAgeOn)) {
      final early = given.givenOn.daysUntil(minimumAgeOn);
      return make(
        DoseState.givenTooEarly,
        warning:
            'Given $early ${early == 1 ? 'day' : 'days'} before the minimum age '
            'of ${dose.minimumAge!.label} that ${schedule.programme} states for '
            'this dose. A dose given before the minimum age may not count — '
            'check whether it has to be repeated.',
        daysEarly: early,
      );
    }
    if (earliestByInterval != null &&
        given.givenOn.isBefore(earliestByInterval)) {
      final early = given.givenOn.daysUntil(earliestByInterval);
      final gap = previousGiven!.givenOn.daysUntil(given.givenOn);
      return make(
        DoseState.givenTooEarly,
        warning:
            'Given $gap ${gap == 1 ? 'day' : 'days'} after '
            '${previous!.vaccine} ${previous.doseLabel}, but '
            '${schedule.programme} states a minimum interval of '
            '${dose.minimumInterval!.label} — $early '
            '${early == 1 ? 'day' : 'days'} too soon. A dose given too soon '
            'after the previous one may not count.',
        daysEarly: early,
      );
    }
    if (given.givenOn.isBefore(dueOn)) {
      final early = given.givenOn.daysUntil(dueOn);
      if (minimumAgeOn == null && earliestByInterval == null) {
        // Name what it was early against: the gap after the previous dose
        // when that is what set the date, otherwise the published age.
        final byGap =
            dose.afterPrevious != null &&
            previousGiven != null &&
            dueOn == dose.afterPrevious!.from(previousGiven.givenOn);
        final against = byGap
            ? '${dueOn.readable}, ${dose.afterPrevious!.label} after '
                  '${previous!.vaccine} ${previous.doseLabel}, when'
            : 'the age of ${dose.dueAt.label} at which';
        return make(
          DoseState.givenEarlyUnverifiable,
          warning:
              'Given $early ${early == 1 ? 'day' : 'days'} before $against '
              '${schedule.programme} schedules '
              'this dose. This schedule file states no minimum age or minimum '
              'interval for it, so this app cannot say whether the dose counts. '
              'Check the published ${schedule.programme} schedule.',
          daysEarly: early,
        );
      }
      // Early against the planned age but inside every minimum the schedule
      // states, so there is nothing to flag.
      return make(DoseState.given, daysEarly: early);
    }
    return make(DoseState.given);
  }

  final notes = <String>[
    if (blocked) 'Give ${previous!.vaccine} ${previous.doseLabel} first.',
    // Still missed, but the programme may no longer give it — saying "overdue"
    // without this would send a clinic to ask for a dose it cannot get.
    if (pastUpperAgeLimit)
      'Past the upper age limit of ${dose.upperAgeLimit!.label} that '
          '${schedule.programme} states for this vaccine. Check whether it can '
          'still be given.',
    if (pastEndsBefore)
      '${schedule.programme} gives this dose only before '
          '${dose.endsBefore!.label} of age, so it may no longer be offered.',
    // Never left out on a guess: when the record does not say, say so.
    if (sexUnknown)
      '${schedule.programme} offers this dose to ${dose.forSex == 'female' ? 'girls' : 'boys'} '
          'only, and this child\'s sex is not recorded in a way this app can '
          'read. Check before giving.',
  ];
  final warning = notes.join(' ');

  if (today.isBefore(giveableFrom)) {
    return make(DoseState.notYetDue, warning: warning);
  }

  final late = today.isOnOrAfter(overdueFrom);
  return make(late ? DoseState.overdue : DoseState.due, warning: warning);
}

/// Reads the clinic's free-text sex field as `female`, `male`, or empty when
/// it cannot tell. Case, spaces and punctuation are ignored.
String sexOf(String recorded) {
  final word = recorded.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  if (const <String>{'f', 'female', 'girl', 'babae'}.contains(word)) {
    return 'female';
  }
  if (const <String>{'m', 'male', 'boy', 'lalaki'}.contains(word)) {
    return 'male';
  }
  return '';
}

/// Overdue first, then due, then what is coming, then what is recorded; and
/// inside each group by date, then by the published age, vaccine and dose.
int _byWhatToDoNext(DosePlan a, DosePlan b) {
  int rank(DosePlan p) {
    switch (p.state) {
      case DoseState.overdue:
        return 0;
      case DoseState.due:
        return 1;
      case DoseState.notYetDue:
        return 2;
      case DoseState.givenTooEarly:
        return 3;
      case DoseState.givenEarlyUnverifiable:
        return 4;
      case DoseState.given:
        return 5;
    }
  }

  final byRank = rank(a).compareTo(rank(b));
  if (byRank != 0) return byRank;
  final byDate = a.dueOn.compareTo(b.dueOn);
  if (byDate != 0) return byDate;
  final byAge = a.dose.dueAt.compareTo(b.dose.dueAt);
  if (byAge != 0) return byAge;
  final byVaccine = a.dose.vaccine.compareTo(b.dose.vaccine);
  if (byVaccine != 0) return byVaccine;
  return a.dose.doseNumber.compareTo(b.dose.doseNumber);
}
