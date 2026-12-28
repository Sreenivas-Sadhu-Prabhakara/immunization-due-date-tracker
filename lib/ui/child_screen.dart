import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/engine.dart';
import '../domain/register.dart';
import 'add_child_screen.dart';
import 'app_scope.dart';
import 'card_screen.dart';
import 'dose_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

/// One child's whole schedule: what is late, what is due, what is coming, and
/// what has been given.
class ChildScreen extends StatelessWidget {
  const ChildScreen({required this.childId, super.key});

  final String childId;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final library = ScheduleScope.of(context);
    final child = store.register.childById(childId);
    if (child == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This child is no longer in the register.'),
        ),
      );
    }
    final schedule = library.resolve(child.scheduleId);
    if (schedule == null) {
      return Scaffold(
        appBar: AppBar(title: Text(child.name)),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: NoteBox(
            text:
                'No schedule is loaded, so no due date can be produced for '
                'this child.',
            severe: true,
            icon: Icons.error_outline,
          ),
        ),
      );
    }

    final today = CalendarDate.today();
    final plan = buildPlan(
      child: child,
      schedule: schedule,
      register: store.register,
      today: today,
      graceDays: store.graceDays,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(child.name.isEmpty ? 'Unnamed child' : child.name),
        actions: <Widget>[
          IconButton(
            tooltip: 'Immunization card',
            icon: const Icon(Icons.badge_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CardScreen(childId: childId),
              ),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'schedule':
                  final picked = await pickSchedule(
                    context,
                    library.schedules,
                    child.scheduleId,
                  );
                  if (picked != null) {
                    await store.updateChild(
                      child.copyWith(scheduleId: picked.id),
                    );
                  }
                case 'delete':
                  await _confirmDelete(context, child);
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'schedule',
                child: Text('Follow a different schedule'),
              ),
              PopupMenuItem<String>(
                value: 'delete',
                child: Text('Erase this child\'s record'),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          _Header(child: child, today: today),
          const SizedBox(height: 12),
          ScheduleNotice(schedule: schedule),
          const SizedBox(height: 16),
          if (plan.doses.isEmpty)
            const NoteBox(
              text:
                  'This schedule has no doses in it, so there is nothing to '
                  'show. Fill the schedule file in from the current published '
                  'schedule.',
              severe: true,
              icon: Icons.error_outline,
            ),
          _Group(
            title: 'Overdue',
            doses: plan.overdue,
            plan: plan,
            emptyWhenNone: true,
          ),
          _Group(
            title: 'Due now',
            doses: plan.dueNow,
            plan: plan,
            emptyWhenNone: true,
          ),
          _Group(
            title: 'Recorded doses to check',
            doses: plan.flagged,
            plan: plan,
            emptyWhenNone: true,
          ),
          _Group(
            title: 'Coming up',
            doses: plan.upcoming,
            plan: plan,
            emptyWhenNone: true,
          ),
          _Group(
            title: 'Given',
            doses: plan.recorded
                .where((d) => d.state == DoseState.given)
                .toList(),
            plan: plan,
            emptyWhenNone: true,
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Child child) async {
    final store = RegisterScope.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Erase this record?'),
        content: Text(
          'Every dose recorded for ${child.name.isEmpty ? 'this child' : child.name} '
          'will be removed from this device. There is no copy anywhere else and '
          'this cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await store.deleteChild(child.id);
    navigator.pop();
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.child, required this.today});

  final Child child;
  final CalendarDate today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${child.ageLabelOn(today)} old',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 3),
        Text(
          'Born ${child.dateOfBirth.readable}'
          '${child.guardian.isEmpty ? '' : ' · ${child.guardian}'}'
          '${child.registrationNumber.isEmpty ? '' : ' · ${child.registrationNumber}'}',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.doses,
    required this.plan,
    this.emptyWhenNone = false,
  });

  final String title;
  final List<DosePlan> doses;
  final ImmunizationPlan plan;
  final bool emptyWhenNone;

  @override
  Widget build(BuildContext context) {
    if (doses.isEmpty && emptyWhenNone) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Section(
        title: '$title (${doses.length})',
        children: <Widget>[
          for (final dose in doses) ...<Widget>[
            _DoseTile(dose: dose, plan: plan),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile({required this.dose, required this.plan});

  final DosePlan dose;
  final ImmunizationPlan plan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = AppTheme.inkFor(dose.state, scheme);

    return Card(
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        onTap: () => showDoseSheet(context, plan: plan, dose: dose),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${dose.dose.vaccine} · ${dose.dose.doseLabel}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusChip(state: dose.state),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                _line(dose),
                style: TextStyle(
                  fontSize: 13.5,
                  color: ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Schedule: ${dose.dose.scheduleAgeLabel}'
                '${dose.dose.dueAtLatest == null ? '' : ' to ${dose.dose.dueAtLatest!.label}'}'
                ' · due ${dose.dueOn.readable}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (dose.warning.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                NoteBox(
                  text: dose.warning,
                  severe:
                      dose.state == DoseState.givenTooEarly ||
                      dose.state == DoseState.overdue,
                  icon: Icons.warning_amber,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _line(DosePlan dose) {
    final today = plan.today;
    switch (dose.state) {
      case DoseState.overdue:
        final days = dose.daysOverdueOn(today);
        return '$days ${days == 1 ? 'day' : 'days'} overdue';
      case DoseState.due:
        return 'Give now · window closes ${dose.overdueFrom.addDays(-1).readable}';
      case DoseState.notYetDue:
        final days = dose.daysUntilGiveable(today);
        return 'Give from ${dose.giveableFrom.readable} '
            '(in $days ${days == 1 ? 'day' : 'days'})';
      case DoseState.given:
      case DoseState.givenEarlyUnverifiable:
      case DoseState.givenTooEarly:
        return 'Given ${dose.given!.givenOn.readable}';
    }
  }
}
