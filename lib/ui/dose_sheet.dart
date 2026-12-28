import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/engine.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// Opens the detail sheet for one dose: its window, where its dates come from,
/// and the buttons to record or correct it.
Future<void> showDoseSheet(
  BuildContext context, {
  required ImmunizationPlan plan,
  required DosePlan dose,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (sheetContext, controller) =>
          _DoseSheet(plan: plan, dose: dose, controller: controller),
    ),
  );
}

class _DoseSheet extends StatelessWidget {
  const _DoseSheet({
    required this.plan,
    required this.dose,
    required this.controller,
  });

  final ImmunizationPlan plan;
  final DosePlan dose;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = RegisterScope.of(context);
    final given = dose.given;
    final chain = given == null
        ? const <RegisterEntry>[]
        : store.register.amendmentChain(_rootOf(store.register, given));

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                '${dose.dose.vaccine} · ${dose.dose.doseLabel}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            StatusChip(state: dose.state),
          ],
        ),
        const SizedBox(height: 14),
        if (dose.warning.isNotEmpty) ...<Widget>[
          NoteBox(
            text: dose.warning,
            severe:
                dose.state == DoseState.givenTooEarly ||
                dose.state == DoseState.overdue,
            icon: Icons.warning_amber,
          ),
          const SizedBox(height: 14),
        ],
        Section(
          title: 'The window',
          children: <Widget>[
            _Row(
              label: 'Earliest this child may have it',
              value:
                  dose.minimumAgeOn == null && dose.earliestByInterval == null
                  ? 'This schedule states no minimum. Planned from '
                        '${dose.giveableFrom.readable}.'
                  : dose.giveableFrom.readable,
            ),
            _Row(
              label: 'Due (schedule: ${dose.dose.scheduleAgeLabel})',
              value: dose.dueOn.readable,
            ),
            if (dose.latestOn != null)
              _Row(
                label:
                    'Latest in the published range '
                    '(${dose.dose.dueAtLatest!.label})',
                value: dose.latestOn!.readable,
              ),
            _Row(
              label: 'Counts as overdue from',
              value: dose.overdueFrom.readable,
            ),
            if (dose.minimumAgeOn != null)
              _Row(
                label: 'Minimum age stated (${dose.dose.minimumAge!.label})',
                value: dose.minimumAgeOn!.readable,
              ),
            if (dose.dose.minimumInterval != null)
              _Row(
                label: 'Minimum interval stated',
                value: dose.earliestByInterval == null
                    ? '${dose.dose.minimumInterval!.label} after the previous '
                          'dose (not yet recorded)'
                    : '${dose.dose.minimumInterval!.label} after the previous '
                          'dose: ${dose.earliestByInterval!.readable}',
              ),
            if (dose.dose.upperAgeLimit != null)
              _Row(
                label: 'Upper age limit stated',
                value: dose.dose.upperAgeLimit!.label,
              ),
            if (dose.dose.afterPrevious != null)
              _Row(
                label: 'Scheduled after the previous dose',
                value: dose.dose.afterPrevious!.label,
              ),
            if (dose.dose.endsBefore != null)
              _Row(
                label: 'Given only before the age of',
                value: dose.dose.endsBefore!.label,
              ),
            if (dose.dose.forSex.isNotEmpty)
              _Row(
                label: 'Offered to',
                value: dose.dose.forSex == 'female'
                    ? 'Girls only'
                    : 'Boys only',
              ),
            if (dose.dose.offeredFrom != null)
              _Row(
                label: 'Programme offers it from',
                value: dose.dose.offeredFrom!.readable,
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (dose.dose.note.isNotEmpty) ...<Widget>[
          NoteBox(text: dose.dose.note),
          const SizedBox(height: 12),
        ],
        Text(
          'Source: ${dose.dose.sourceNote}',
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        if (given == null)
          FilledButton.icon(
            onPressed: () => _record(context),
            icon: const Icon(Icons.add),
            label: const Text('Record this dose'),
          )
        else ...<Widget>[
          Section(
            title: 'Recorded',
            children: <Widget>[
              _Row(label: 'Given on', value: given.givenOn.readable),
              if (given.batch.isNotEmpty)
                _Row(label: 'Batch', value: given.batch),
              if (given.givenBy.isNotEmpty)
                _Row(label: 'Given by', value: given.givenBy),
              if (given.facility.isNotEmpty)
                _Row(label: 'Facility', value: given.facility),
              if (given.note.isNotEmpty) _Row(label: 'Note', value: given.note),
              _Row(
                label: 'Written into the register',
                value:
                    '${CalendarDate.fromLocal(given.recordedAt).readable} '
                    '(set by this device, not typed)',
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => _amend(context, given),
            icon: const Icon(Icons.edit_note),
            label: const Text('Correct this entry'),
          ),
          const SizedBox(height: 10),
          const NoteBox(
            text:
                'An immunization entry is never edited or deleted. A '
                'correction is appended as a new entry that references this '
                'one, and both stay in the history below.',
          ),
          if (chain.length > 1) ...<Widget>[
            const SizedBox(height: 18),
            Section(
              title: 'History (${chain.length} entries)',
              children: <Widget>[
                for (final entry in chain) _HistoryLine(entry: entry),
              ],
            ),
          ],
        ],
      ],
    );
  }

  /// Walks back to the first entry of the chain so the whole history shows,
  /// not just the part after the latest correction.
  String _rootOf(Register register, RegisterEntry entry) {
    var current = entry;
    final seen = <String>{};
    while (current.amends != null && seen.add(current.id)) {
      final parent = register.entries
          .where((e) => e.id == current.amends)
          .firstOrNull;
      if (parent == null) break;
      current = parent;
    }
    return current.id;
  }

  Future<void> _record(BuildContext context) async {
    final result = await showModalBottomSheet<AppendResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordForm(plan: plan, dose: dose),
    );
    if (!context.mounted || result == null) return;
    Navigator.of(context).pop();
    if (!result.isAccepted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.detail)));
    }
  }

  Future<void> _amend(BuildContext context, RegisterEntry original) async {
    final result = await showModalBottomSheet<AppendResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordForm(plan: plan, dose: dose, amending: original),
    );
    if (!context.mounted || result == null) return;
    Navigator.of(context).pop();
    if (!result.isAccepted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.detail)));
    }
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 1),
          Text(value, style: const TextStyle(fontSize: 14.5, height: 1.3)),
        ],
      ),
    );
  }
}

class _HistoryLine extends StatelessWidget {
  const _HistoryLine({required this.entry});

  final RegisterEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final amendment = entry.kind == EntryKind.amendment;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            amendment
                ? (entry.notGiven
                      ? 'Correction: recorded as NOT given'
                      : 'Correction: given ${entry.givenOn.readable}')
                : 'Recorded as given ${entry.givenOn.readable}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          Text(
            'Written ${CalendarDate.fromLocal(entry.recordedAt).readable}'
            '${entry.amendmentReason.isEmpty ? '' : ' · ${entry.amendmentReason}'}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// The form for recording a dose, or for appending a correction to one.
class _RecordForm extends StatefulWidget {
  const _RecordForm({required this.plan, required this.dose, this.amending});

  final ImmunizationPlan plan;
  final DosePlan dose;
  final RegisterEntry? amending;

  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  late final TextEditingController _date = TextEditingController(
    text: (widget.amending?.givenOn ?? CalendarDate.today()).toString(),
  );
  late final TextEditingController _batch = TextEditingController(
    text: widget.amending?.batch ?? '',
  );
  late final TextEditingController _by = TextEditingController(
    text: widget.amending?.givenBy ?? '',
  );
  late final TextEditingController _facility = TextEditingController(
    text: widget.amending?.facility ?? '',
  );
  final TextEditingController _reason = TextEditingController();
  bool _notGiven = false;
  String? _dateError;
  String? _reasonError;
  bool _busy = false;

  @override
  void dispose() {
    _date.dispose();
    _batch.dispose();
    _by.dispose();
    _facility.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amending = widget.amending;
    final date = CalendarDate.tryParse(_date.text.trim());
    setState(() {
      _dateError = date == null ? 'Write the date as YYYY-MM-DD.' : null;
      _reasonError = amending != null && _reason.text.trim().isEmpty
          ? 'A correction to a medical record must say why.'
          : null;
    });
    if (date == null || _reasonError != null) return;

    setState(() => _busy = true);
    final store = RegisterScope.of(context);
    final navigator = Navigator.of(context);
    final result = amending == null
        ? await store.recordDose(
            childId: widget.plan.child.id,
            vaccine: widget.dose.dose.vaccine,
            doseLabel: widget.dose.dose.doseLabel,
            givenOn: date,
            batch: _batch.text,
            givenBy: _by.text,
            facility: _facility.text,
          )
        : await store.amendDose(
            original: amending,
            givenOn: date,
            reason: _reason.text,
            notGiven: _notGiven,
            batch: _batch.text,
            givenBy: _by.text,
            facility: _facility.text,
          );
    if (!mounted) return;
    navigator.pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final amending = widget.amending;
    final typed = CalendarDate.tryParse(_date.text.trim());
    final preview = typed == null ? null : _previewFor(typed);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              amending == null
                  ? 'Record ${widget.dose.dose.vaccine} ${widget.dose.dose.doseLabel}'
                  : 'Correct ${widget.dose.dose.vaccine} ${widget.dose.dose.doseLabel}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _date,
              keyboardType: TextInputType.datetime,
              onChanged: (_) => setState(() => _dateError = null),
              decoration: InputDecoration(
                labelText: 'Date given (YYYY-MM-DD)',
                errorText: _dateError,
                helperText:
                    'A past date is fine — a card brought in is '
                    'transcribed as it stands. A future date is refused.',
                helperMaxLines: 3,
              ),
            ),
            if (preview != null) ...<Widget>[
              const SizedBox(height: 10),
              NoteBox(
                text: preview.$1,
                severe: preview.$2,
                icon: preview.$2
                    ? Icons.warning_amber
                    : Icons.check_circle_outline,
              ),
            ],
            const SizedBox(height: 12),
            if (amending != null) ...<Widget>[
              TextField(
                controller: _reason,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _reasonError = null),
                decoration: InputDecoration(
                  labelText: 'Why this correction is being made',
                  errorText: _reasonError,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                value: _notGiven,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('This dose was not in fact given'),
                subtitle: const Text(
                  'Takes the dose back out of the record. The original entry '
                  'stays in the history.',
                  style: TextStyle(fontSize: 12.5),
                ),
                onChanged: (value) =>
                    setState(() => _notGiven = value ?? false),
              ),
              const SizedBox(height: 6),
            ],
            TextField(
              controller: _batch,
              decoration: const InputDecoration(
                labelText: 'Batch / lot number',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _by,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Given by'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _facility,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Facility'),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                amending == null ? 'Record dose' : 'Append correction',
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What the engine would say about a dose given on [date]. Shown *before*
  /// the entry is appended, because once it is appended it cannot be edited.
  (String, bool) _previewFor(CalendarDate date) {
    final dose = widget.dose;
    final child = widget.plan.child;
    if (date.isAfter(CalendarDate.today())) {
      return (
        'That date is in the future. A dose cannot be recorded before '
            'it is given.',
        true,
      );
    }
    if (date.isBefore(child.dateOfBirth)) {
      return (
        'That date is before this child was born on '
            '${child.dateOfBirth.readable}.',
        true,
      );
    }
    final minimumAgeOn = dose.minimumAgeOn;
    if (minimumAgeOn != null && date.isBefore(minimumAgeOn)) {
      final early = date.daysUntil(minimumAgeOn);
      return (
        '$early ${early == 1 ? 'day' : 'days'} before the minimum age '
            'this schedule states (${minimumAgeOn.readable}). The dose will be '
            'recorded and flagged as invalid.',
        true,
      );
    }
    final earliestByInterval = dose.earliestByInterval;
    if (earliestByInterval != null && date.isBefore(earliestByInterval)) {
      final early = date.daysUntil(earliestByInterval);
      return (
        '$early ${early == 1 ? 'day' : 'days'} sooner than the minimum '
            'interval this schedule states (earliest '
            '${earliestByInterval.readable}). The dose will be recorded and '
            'flagged as invalid.',
        true,
      );
    }
    if (date.isBefore(dose.dueOn)) {
      if (minimumAgeOn == null && earliestByInterval == null) {
        return (
          'Before the scheduled ${dose.dose.scheduleAgeLabel}, '
              '${dose.dueOn.readable}. This schedule states no minimum, so the '
              'dose will be flagged for you to check.',
          true,
        );
      }
      return (
        'Earlier than the scheduled age but inside every minimum this '
            'schedule states.',
        false,
      );
    }
    return (
      'On or after the scheduled ${dose.dose.scheduleAgeLabel}, '
          '${dose.dueOn.readable}.',
      false,
    );
  }
}
