import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/calendar_date.dart';
import '../domain/card.dart';
import '../domain/engine.dart';
import 'app_scope.dart';
import 'qr_view.dart';
import 'theme.dart';
import 'widgets.dart';

/// The digital immunization card: the doses this device has recorded, and a QR
/// code carrying the same text.
///
/// The card says in two places, in plain words, that the QR code is not signed
/// and proves nothing. That is not boilerplate — a card that *looks* like a
/// verification is worse than no card, because a clinic may act on it.
class CardScreen extends StatelessWidget {
  const CardScreen({required this.childId, super.key});

  final String childId;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final library = ScheduleScope.of(context);
    final child = store.register.childById(childId);
    final schedule = child == null ? null : library.resolve(child.scheduleId);
    if (child == null || schedule == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Immunization card')),
        body: const Center(
          child: Text('This child is no longer in the register.'),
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
    final payload = buildCardPayload(
      child: child,
      schedule: schedule,
      register: store.register,
      issuedOn: today,
    );
    final text = buildCardText(
      child: child,
      schedule: schedule,
      register: store.register,
      plan: plan,
      issuedOn: today,
    );
    final recorded = plan.recorded;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Immunization card')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          Text(
            child.name.isEmpty ? 'Unnamed child' : child.name,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 3),
          Text(
            'Born ${child.dateOfBirth.readable} · ${child.ageLabelOn(today)} old',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const NoteBox(
            text: cardAuthenticityNotice,
            severe: true,
            icon: Icons.gpp_maybe_outlined,
          ),
          const SizedBox(height: 16),
          Center(child: QrView(data: payload)),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Unsigned · a copy of the record, not proof of it',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkFor(DoseState.overdue, scheme),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Section(
            title: 'Doses recorded (${recorded.length})',
            children: <Widget>[
              if (recorded.isEmpty)
                Text(
                  'None recorded on this device yet. A card only ever shows '
                  'what has been given, never what is due.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              for (final dose in recorded)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${dose.dose.vaccine} · ${dose.dose.doseLabel}',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              dose.given!.givenOn.readable +
                                  (dose.given!.batch.isEmpty
                                      ? ''
                                      : ' · batch ${dose.given!.batch}'),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(state: dose.state),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          ScheduleNotice(schedule: schedule),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: text));
              messenger.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Card text copied. Once it is on the clipboard this app no '
                    'longer controls where it goes.',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.copy_all_outlined),
            label: const Text('Copy card text'),
          ),
          const SizedBox(height: 14),
          Text(
            'The QR code holds exactly the text above. It is generated on this '
            'device and nothing is sent anywhere. Anyone can make a QR code '
            'containing any text, including this format with different dates, '
            'so scanning it tells you what this device recorded and nothing '
            'more. The paper card and the clinic register remain the record.',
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
}
