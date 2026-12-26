import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/sleep_timer.dart';

/// Feuille de choix du minuteur de sommeil, partagée lecture / mixeur.
Future<void> showSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (context) {
      return SafeArea(
        child: StreamBuilder<Duration?>(
          stream: audioHandler.sleepTimerStream,
          initialData: audioHandler.sleepTimerRemaining,
          builder: (context, snapshot) {
            final remaining = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.bedtime),
                  title: const Text('Minuteur de sommeil'),
                  subtitle: Text(
                    remaining == null
                        ? 'Désactivé'
                        : 'Arrêt dans ${formatRemaining(remaining)}',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final minutes in sleepTimerChoicesMinutes)
                      ChoiceChip(
                        label: Text('$minutes min'),
                        selected: false,
                        onSelected: (_) {
                          audioHandler.setSleepTimer(
                            Duration(minutes: minutes),
                          );
                          Navigator.pop(context);
                        },
                      ),
                  ],
                ),
                if (remaining != null)
                  ListTile(
                    leading: const Icon(Icons.timer_off),
                    title: const Text('Désactiver'),
                    onTap: () {
                      audioHandler.setSleepTimer(null);
                      Navigator.pop(context);
                    },
                  ),
                const SizedBox(height: 12),
              ],
            );
          },
        ),
      );
    },
  );
}

/// Bouton minuteur avec temps restant, pour la barre de contrôles.
class SleepTimerButton extends StatelessWidget {
  const SleepTimerButton({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration?>(
      stream: audioHandler.sleepTimerStream,
      initialData: audioHandler.sleepTimerRemaining,
      builder: (context, snapshot) {
        final remaining = snapshot.data;
        return TextButton.icon(
          icon: Icon(
            remaining == null ? Icons.bedtime_outlined : Icons.bedtime,
          ),
          label: Text(
            remaining == null ? 'Sommeil' : formatRemaining(remaining),
          ),
          onPressed: () => showSleepTimerSheet(context),
        );
      },
    );
  }
}
