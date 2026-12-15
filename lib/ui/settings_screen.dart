import 'package:flutter/material.dart';

import '../domain/engine.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// The one setting, and the plain truth about where the data lives.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          Section(
            title: 'Overdue after',
            children: <Widget>[
              Text(
                'How many days past a due date a dose is called overdue, where '
                'the published schedule gives a single age rather than a range. '
                'No published schedule states a grace period, so this number is '
                'this app\'s, not theirs. Where a schedule does give a range, '
                'the range is used instead and this setting is ignored.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Slider(
                      value: store.graceDays.toDouble(),
                      min: 0,
                      max: 60,
                      divisions: 60,
                      label: '${store.graceDays} days',
                      onChanged: (value) => store.setGraceDays(value.round()),
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    child: Text(
                      '${store.graceDays} d',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              Text(
                'Default: $defaultGraceDays days.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Section(
            title: 'Where this data lives',
            children: <Widget>[
              Text(
                'Everything this app holds — names, dates of birth and doses — '
                'is written to one store on this device and nowhere else. There '
                'is no account, no server, no sync and no analytics, and the app '
                'makes no network calls at all.\n\n'
                'Who can read it: anyone who can unlock this device and open '
                'this app, and on a rooted or jailbroken device, anything with '
                'file access. A device backup copies it wherever that backup '
                'goes. The app adds no password of its own, so the device lock '
                'screen is the only thing protecting it.\n\n'
                'There is no automatic backup. Uninstalling the app deletes the '
                'register.',
                style: const TextStyle(fontSize: 13.5, height: 1.5),
              ),
              const SizedBox(height: 12),
              if (!store.canStore)
                const NoteBox(
                  text:
                      'This device is not giving the app any storage. Dates '
                      'are still computed correctly, but nothing you record will '
                      'survive closing the app.',
                  severe: true,
                  icon: Icons.warning_amber,
                ),
            ],
          ),
          const SizedBox(height: 26),
          Section(
            title: 'Erase everything',
            children: <Widget>[
              Text(
                'Removes every child and every dose from this device. There is '
                'no copy anywhere else.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _confirmWipe(context),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Erase the whole register'),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Text(
            'Part of Open MSME. MIT licensed. This tool is a scheduling aid, '
            'not medical advice, and it does not decide whether a child should '
            'be vaccinated.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmWipe(BuildContext context) async {
    final store = RegisterScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Erase the whole register?'),
        content: const Text(
          'Every child and every dose on this device will be removed. This '
          'cannot be undone.',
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
    await store.deleteEverything();
    messenger.showSnackBar(const SnackBar(content: Text('Register erased.')));
  }
}
