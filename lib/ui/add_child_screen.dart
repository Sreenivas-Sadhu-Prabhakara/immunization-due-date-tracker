import 'package:flutter/material.dart';

import '../domain/calendar_date.dart';
import '../domain/schedule.dart';
import 'app_scope.dart';
import 'child_screen.dart';
import 'widgets.dart';

/// Adds a child: a name, a date of birth, and which schedule to follow.
///
/// The date of birth is the single most consequential field in the app —
/// every due date is measured from it — so it is typed as `YYYY-MM-DD` and
/// checked, and a date that is not on the calendar or is in the future is
/// refused rather than nudged into shape.
class AddChildScreen extends StatefulWidget {
  const AddChildScreen({super.key});

  @override
  State<AddChildScreen> createState() => _AddChildScreenState();
}

class _AddChildScreenState extends State<AddChildScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _dob = TextEditingController();
  final TextEditingController _guardian = TextEditingController();
  final TextEditingController _sex = TextEditingController();
  final TextEditingController _number = TextEditingController();
  String? _scheduleId;
  String? _dobError;

  @override
  void dispose() {
    _name.dispose();
    _dob.dispose();
    _guardian.dispose();
    _sex.dispose();
    _number.dispose();
    super.dispose();
  }

  CalendarDate? _validatedDob() {
    final text = _dob.text.trim();
    if (text.isEmpty) {
      setState(
        () => _dobError =
            'A date of birth is required: every due date '
            'is measured from it.',
      );
      return null;
    }
    final date = CalendarDate.tryParse(text);
    if (date == null) {
      setState(
        () => _dobError =
            'Write the date as YYYY-MM-DD, for example '
            '2026-03-14. A day that is not on the calendar is refused.',
      );
      return null;
    }
    if (date.isAfter(CalendarDate.today())) {
      setState(() => _dobError = 'That date is in the future.');
      return null;
    }
    setState(() => _dobError = null);
    return date;
  }

  Future<void> _save() async {
    final dob = _validatedDob();
    if (dob == null) return;
    final scheduleId = _scheduleId;
    if (scheduleId == null) return;
    final store = RegisterScope.of(context);
    final navigator = Navigator.of(context);
    final child = await store.addChild(
      name: _name.text,
      dateOfBirth: dob,
      scheduleId: scheduleId,
      sex: _sex.text,
      guardian: _guardian.text,
      registrationNumber: _number.text,
    );
    if (!mounted) return;
    navigator.pushReplacement(
      MaterialPageRoute<void>(builder: (_) => ChildScreen(childId: child.id)),
    );
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 20),
      lastDate: today,
      helpText: 'Date of birth',
    );
    if (picked == null) return;
    setState(() {
      _dob.text = CalendarDate.fromLocal(picked).toString();
      _dobError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = ScheduleScope.of(context);
    final schedules = library.schedules;
    _scheduleId ??= schedules.isEmpty ? null : schedules.first.id;
    final selected = _scheduleId == null ? null : library.byId(_scheduleId!);

    return Scaffold(
      appBar: AppBar(title: const Text('Add a child')),
      // The one action on this screen stays reachable without scrolling past
      // the schedule notice, which is deliberately long.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: schedules.isEmpty ? null : _save,
            child: const Text('Add child'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Child\'s name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dob,
            keyboardType: TextInputType.datetime,
            onChanged: (_) {
              if (_dobError != null) setState(() => _dobError = null);
            },
            decoration: InputDecoration(
              labelText: 'Date of birth (YYYY-MM-DD)',
              errorText: _dobError,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                tooltip: 'Pick a date',
                icon: const Icon(Icons.calendar_today_outlined),
                onPressed: _pickDate,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (schedules.isNotEmpty) ...<Widget>[
            DropdownButtonFormField<String>(
              initialValue: _scheduleId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Schedule to follow',
              ),
              items: <DropdownMenuItem<String>>[
                for (final schedule in schedules)
                  DropdownMenuItem<String>(
                    value: schedule.id,
                    child: Text(schedule.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _scheduleId = value),
            ),
            const SizedBox(height: 10),
            if (selected != null) ScheduleNotice(schedule: selected),
          ],
          const SizedBox(height: 16),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Other details (optional)'),
            children: <Widget>[
              const SizedBox(height: 8),
              TextField(
                controller: _guardian,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Parent or guardian',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _sex,
                decoration: const InputDecoration(
                  labelText: 'Sex, as the clinic records it',
                  helperText:
                      'Female/F or Male/M is read for doses one sex only '
                      'receives (UIP HPV, girls aged 14). Anything else is '
                      'shown with a warning.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _number,
                decoration: const InputDecoration(
                  labelText: 'Clinic\'s own number for this child',
                  helperText:
                      'This app invents no identifier of its own and '
                      'makes no claim about any national register.',
                  helperMaxLines: 3,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Used by the child screen to show the same schedule picker when a child is
/// moved from one schedule to another.
Future<ImmunizationSchedule?> pickSchedule(
  BuildContext context,
  List<ImmunizationSchedule> schedules,
  String currentId,
) {
  return showModalBottomSheet<ImmunizationSchedule>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: <Widget>[
          Text(
            'Follow a different schedule',
            style: Theme.of(sheetContext).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Doses already recorded are kept. Due dates are recomputed from '
            'the schedule you pick.',
            style: TextStyle(fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 12),
          for (final schedule in schedules)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                schedule.id == currentId
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: Text(schedule.name),
              subtitle: Text(
                '${schedule.version} · ${schedule.doses.length} doses',
              ),
              onTap: () => Navigator.of(sheetContext).pop(schedule),
            ),
        ],
      ),
    ),
  );
}
