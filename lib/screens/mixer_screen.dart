import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/ambient_sound.dart';
import '../services/sleep_timer.dart';
import 'sleep_timer_sheet.dart';

class MixerScreen extends StatefulWidget {
  const MixerScreen({super.key});

  @override
  State<MixerScreen> createState() => _MixerScreenState();
}

class _MixerScreenState extends State<MixerScreen> {
  Future<void> _toggle(AmbientSound sound, bool active) async {
    try {
      await audioHandler.setAmbient(sound, active);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Son « ${sound.label} » introuvable (${sound.assetPath}). '
              'Voir README, section Ajouter les sons.',
            ),
          ),
        );
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ambiance')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Les sons actifs suivent la lecture : pause coupe la voix '
              'et l\'ambiance ensemble.',
            ),
          ),
          StreamBuilder<Duration?>(
            stream: audioHandler.sleepTimerStream,
            initialData: audioHandler.sleepTimerRemaining,
            builder: (context, snapshot) {
              final remaining = snapshot.data;
              return ListTile(
                leading: const Icon(Icons.bedtime),
                title: const Text('Minuteur de sommeil'),
                subtitle: Text(
                  remaining == null
                      ? 'Désactivé'
                      : 'Arrêt dans ${formatRemaining(remaining)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showSleepTimerSheet(context),
              );
            },
          ),
          const Divider(),
          for (final sound in ambientCatalog)
            ListTile(
              title: Text(sound.label),
              subtitle: audioHandler.isAmbientActive(sound.id)
                  ? Slider(
                      value: audioHandler.ambientVolume(sound.id),
                      onChanged: (v) async {
                        await audioHandler.setAmbientVolume(sound.id, v);
                        setState(() {});
                      },
                    )
                  : null,
              trailing: Switch(
                value: audioHandler.isAmbientActive(sound.id),
                onChanged: (v) => _toggle(sound, v),
              ),
            ),
        ],
      ),
    );
  }
}
