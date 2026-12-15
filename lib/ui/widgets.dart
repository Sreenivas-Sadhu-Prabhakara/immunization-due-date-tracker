import 'package:flutter/material.dart';

import '../domain/engine.dart';
import '../domain/schedule.dart';
import 'theme.dart';

/// The banner that names the loaded schedule, its version, and whose job it is
/// to check it.
///
/// It is shown on every screen that shows a date derived from the schedule.
/// That is deliberate and it is not dismissible: the clinic must never be in
/// doubt about which schedule produced a due date.
class ScheduleNotice extends StatelessWidget {
  const ScheduleNotice({required this.schedule, this.onTap, super.key});

  final ImmunizationSchedule schedule;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = schedule.isEmpty;
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: empty ? scheme.errorContainer : scheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                empty ? Icons.error_outline : Icons.verified_outlined,
                size: 18,
                color: empty
                    ? scheme.onErrorContainer
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  empty
                      ? '${schedule.name}: no doses loaded'
                      : '${schedule.name} · ${schedule.version}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: empty ? scheme.onErrorContainer : scheme.onSurface,
                  ),
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            empty
                ? 'This schedule file has no doses in it, so no due dates can be '
                      'produced. Fill it in from the current published schedule '
                      'before using this tool for that programme.'
                : schedule.verifyNotice,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: empty ? scheme.onErrorContainer : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      child: body,
    );
  }
}

/// The one-word status of a dose, in its colour.
class StatusChip extends StatelessWidget {
  const StatusChip({required this.state, super.key});

  final DoseState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = AppTheme.inkFor(state, scheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Text(
        AppTheme.labelFor(state),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink),
      ),
    );
  }
}

/// A short paragraph in a tinted box, for a warning the clinic must read.
class NoteBox extends StatelessWidget {
  const NoteBox({
    required this.text,
    this.severe = false,
    this.icon,
    super.key,
  });

  final String text;
  final bool severe;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = severe
        ? AppTheme.inkFor(DoseState.overdue, scheme)
        : scheme.onSurfaceVariant;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon ?? Icons.info_outline, size: 16, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, height: 1.35, color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled block of a screen.
class Section extends StatelessWidget {
  const Section({
    required this.title,
    required this.children,
    this.trailing,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }
}
