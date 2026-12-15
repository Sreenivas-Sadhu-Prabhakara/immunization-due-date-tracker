import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/engine.dart';
import '../domain/register.dart';
import '../domain/schedule.dart';
import 'add_child_screen.dart';
import 'app_scope.dart';
import 'child_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The children this device holds, with what each one is waiting for.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final library = ScheduleScope.of(context);
    final today = CalendarDate.today();
    final children = <Child>[...store.register.children]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Immunization due dates'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Schedules',
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ScheduleScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: library.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AddChildScreen()),
              ),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Add child'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: <Widget>[
          if (store.saveError != null) ...<Widget>[
            NoteBox(
              text: store.saveError!,
              severe: true,
              icon: Icons.warning_amber,
            ),
            const SizedBox(height: 12),
          ],
          if (library.failures.isNotEmpty) ...<Widget>[
            NoteBox(
              text:
                  'Could not read ${library.failures.length} schedule file(s): '
                  '${library.failures.map((f) => f.path).join(', ')}. '
                  'The schedules screen says why.',
              severe: true,
              icon: Icons.warning_amber,
            ),
            const SizedBox(height: 12),
          ],
          if (library.isEmpty)
            const NoteBox(
              text:
                  'No immunization schedule could be loaded, so this app cannot '
                  'produce any due date. Check the schedule files in '
                  'assets/schedules/ and restart.',
              severe: true,
              icon: Icons.error_outline,
            )
          else ...<Widget>[
            _Summary(today: today),
            const SizedBox(height: 16),
            if (children.isEmpty)
              const _Empty()
            else
              for (final child in children) ...<Widget>[
                _ChildTile(child: child, today: today),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.child_care_outlined,
            size: 44,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No children yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Add a child with their date of birth and the schedule they are '
            'followed on. Everything stays on this device.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// How many children are overdue or due across the whole register.
class _Summary extends StatelessWidget {
  const _Summary({required this.today});

  final CalendarDate today;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final library = ScheduleScope.of(context);
    var overdue = 0;
    var due = 0;
    var flagged = 0;
    for (final child in store.register.children) {
      final schedule = library.resolve(child.scheduleId);
      if (schedule == null) continue;
      final plan = buildPlan(
        child: child,
        schedule: schedule,
        register: store.register,
        today: today,
        graceDays: store.graceDays,
      );
      if (plan.overdue.isNotEmpty) overdue++;
      if (plan.dueNow.isNotEmpty) due++;
      if (plan.flagged.isNotEmpty) flagged++;
    }
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        _Count(
          value: overdue,
          label: 'children overdue',
          ink: AppTheme.inkFor(DoseState.overdue, scheme),
        ),
        const SizedBox(width: 10),
        _Count(
          value: due,
          label: 'due now',
          ink: AppTheme.inkFor(DoseState.due, scheme),
        ),
        const SizedBox(width: 10),
        _Count(value: flagged, label: 'to check', ink: scheme.onSurfaceVariant),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.ink});

  final int value;
  final String label;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.12),
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        child: Column(
          children: <Widget>[
            Text(
              '$value',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: ink),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChildTile extends StatelessWidget {
  const _ChildTile({required this.child, required this.today});

  final Child child;
  final CalendarDate today;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final schedule = ScheduleScope.of(context).resolve(child.scheduleId);
    final scheme = Theme.of(context).colorScheme;

    if (schedule == null) {
      return Card(
        child: ListTile(
          title: Text(child.name.isEmpty ? 'Unnamed child' : child.name),
          subtitle: const Text('No schedule loaded for this child.'),
        ),
      );
    }

    final plan = buildPlan(
      child: child,
      schedule: schedule,
      register: store.register,
      today: today,
      graceDays: store.graceDays,
    );
    final next = plan.nextVisit;
    final String status;
    final DoseState statusState;
    if (plan.overdue.isNotEmpty) {
      status = '${plan.overdue.length} overdue';
      statusState = DoseState.overdue;
    } else if (plan.dueNow.isNotEmpty) {
      status = '${plan.dueNow.length} due now';
      statusState = DoseState.due;
    } else if (next != null) {
      status = 'Next ${next.readable}';
      statusState = DoseState.notYetDue;
    } else {
      status = 'Nothing outstanding';
      statusState = DoseState.given;
    }

    return Card(
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChildScreen(childId: child.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      child.name.isEmpty ? 'Unnamed child' : child.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${child.ageLabelOn(today)} · born ${child.dateOfBirth.readable}',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: <Widget>[
                        StatusChip(state: statusState),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            status,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.inkFor(statusState, scheme),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (plan.flagged.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        '${plan.flagged.length} recorded dose(s) to check',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared between the home screen and the child screen so both name a
/// schedule the same way.
String describeSchedule(ImmunizationSchedule schedule) =>
    '${schedule.name} · ${schedule.version}';
