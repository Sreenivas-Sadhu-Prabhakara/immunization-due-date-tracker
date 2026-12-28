import 'package:flutter/material.dart';

import '../domain/schedule.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// Every schedule the app loaded, where it came from, and every row in it.
///
/// This screen exists so a clinic can check the tool's dates against the
/// published document without reading the source code.
class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final library = ScheduleScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Schedules')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          const NoteBox(
            text:
                'These schedules are data files shipped with the app, not '
                'rules written into it. Every row says where it was read. '
                'Schedules change: verify them against the current published '
                'document before giving a dose.',
          ),
          const SizedBox(height: 14),
          for (final failure in library.failures) ...<Widget>[
            NoteBox(
              text: 'Could not read ${failure.path}: ${failure.reason}',
              severe: true,
              icon: Icons.error_outline,
            ),
            const SizedBox(height: 10),
          ],
          for (final schedule in library.schedules) ...<Widget>[
            _ScheduleCard(schedule: schedule),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.schedule});

  final ImmunizationSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Text(
            schedule.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '${schedule.doses.length} doses · ${schedule.version}',
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Programme: ${schedule.programme}\n'
                'Country: ${schedule.country}\n'
                'Source: ${schedule.sourceTitle}\n'
                'Published by: ${schedule.sourcePublisher}\n'
                'Version: ${schedule.version}\n'
                '${schedule.sourceUrl.isEmpty ? '' : 'Document: ${schedule.sourceUrl}\n'}'
                '${schedule.transcribedOn.isEmpty ? '' : 'Transcribed: ${schedule.transcribedOn}\n'}'
                'States minimum ages: ${schedule.statesMinimumAges ? 'yes' : 'no'}\n'
                'States minimum intervals: ${schedule.statesMinimumIntervals ? 'yes' : 'no'}',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final note in schedule.sourceNotes) ...<Widget>[
              NoteBox(
                text: note,
                severe: note.startsWith(RegExp('[A-Z ]{8,}')),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            for (final dose in schedule.doses)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${dose.vaccine} · ${dose.doseLabel}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Due ${dose.dueAt.label}'
                      '${dose.dueAtLatest == null ? '' : ' to ${dose.dueAtLatest!.label}'}'
                      '${dose.minimumAge == null ? '' : ' · minimum age ${dose.minimumAge!.label}'}'
                      '${dose.minimumInterval == null ? '' : ' · minimum interval ${dose.minimumInterval!.label}'}'
                      '${dose.upperAgeLimit == null ? '' : ' · up to ${dose.upperAgeLimit!.label}'}'
                      '${dose.afterPrevious == null ? '' : ' · ${dose.afterPrevious!.label} after the previous dose'}'
                      '${dose.endsBefore == null ? '' : ' · only before ${dose.endsBefore!.label}'}'
                      '${dose.forSex.isEmpty ? '' : ' · ${dose.forSex == 'female' ? 'girls' : 'boys'} only'}'
                      '${dose.offeredFrom == null ? '' : ' · offered from ${dose.offeredFrom!.readable}'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (dose.note.isNotEmpty)
                      Text(
                        dose.note,
                        style: const TextStyle(fontSize: 12.5, height: 1.35),
                      ),
                    Text(
                      'Read from: ${dose.sourceNote}',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        fontStyle: FontStyle.italic,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
