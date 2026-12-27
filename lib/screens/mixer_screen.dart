import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/ambient_sound.dart';
import '../services/sleep_timer.dart';
import 'sleep_timer_sheet.dart';

const _soundIcons = <String, IconData>{
  'rain': Icons.water_drop_outlined,
  'waves': Icons.waves,
  'forest': Icons.forest_outlined,
  'fire': Icons.local_fire_department_outlined,
  'wind': Icons.air,
  'cafe': Icons.coffee_outlined,
  'night': Icons.nightlight_outlined,
  'train': Icons.train_outlined,
};

/// Mixeur d'ambiance : cartes épurées icône + nom + volume,
/// direction visuelle inspirée de Moodist (voir README, crédits).
class MixerScreen extends StatefulWidget {
  const MixerScreen({super.key});

  @override
  State<MixerScreen> createState() => _MixerScreenState();
}

class _MixerScreenState extends State<MixerScreen> {
  int? _cachedCount;
  bool _downloading = false;
  String _downloadLabel = '';

  @override
  void initState() {
    super.initState();
    _refreshCached();
  }

  Future<void> _refreshCached() async {
    final count = await audioHandler.moodist.cachedCount();
    if (mounted) setState(() => _cachedCount = count);
  }

  Future<void> _downloadMoodist() async {
    setState(() {
      _downloading = true;
      _downloadLabel = 'Téléchargement…';
    });
    final result = await audioHandler.downloadMoodist(
      onProgress: (done, total, label) {
        if (mounted && label.isNotEmpty) {
          setState(() => _downloadLabel = '$label (${done + 1}/$total)…');
        }
      },
    );
    if (!mounted) return;
    setState(() => _downloading = false);
    await _refreshCached();
    if (!mounted) return;
    final message = result.complete
        ? 'Boucles Moodist prêtes, utilisables hors ligne.'
        : 'Échec pour : ${result.failed.join(', ')}. '
              'Les sons générés restent utilisés en repli.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggle(AmbientSound sound, bool active) async {
    try {
      await audioHandler.setAmbient(sound, active);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Son « ${sound.label} » introuvable.')),
        );
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final total = ambientCatalog.length;
    final cached = _cachedCount;
    return Scaffold(
      appBar: AppBar(title: const Text('Ambiance')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Les sons actifs suivent la lecture : pause coupe la voix '
              'et l\'ambiance ensemble.',
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Boucles Moodist',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    cached == null
                        ? 'Vérification des sons téléchargés…'
                        : cached == total
                        ? 'Les $total boucles sont téléchargées, '
                              'utilisables hors ligne.'
                        : '$cached/$total boucles téléchargées. '
                              'Les autres utilisent les sons générés '
                              'embarqués, en attendant le téléchargement.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _downloading ? null : _downloadMoodist,
                    icon: const Icon(Icons.download_outlined),
                    label: Text(
                      _downloading
                          ? _downloadLabel
                          : 'Télécharger les boucles Moodist',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: StreamBuilder<Duration?>(
              stream: audioHandler.sleepTimerStream,
              initialData: audioHandler.sleepTimerRemaining,
              builder: (context, snapshot) {
                final remaining = snapshot.data;
                return ListTile(
                  leading: const Icon(Icons.bedtime_outlined),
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
          ),
          const SizedBox(height: 8),
          for (final sound in ambientCatalog)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          _soundIcons[sound.id] ?? Icons.graphic_eq,
                          color: audioHandler.isAmbientActive(sound.id)
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            sound.label,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Switch(
                          value: audioHandler.isAmbientActive(sound.id),
                          onChanged: (v) => _toggle(sound, v),
                        ),
                      ],
                    ),
                    if (audioHandler.isAmbientActive(sound.id))
                      Slider(
                        value: audioHandler.ambientVolume(sound.id),
                        onChanged: (v) async {
                          await audioHandler.setAmbientVolume(sound.id, v);
                          setState(() {});
                        },
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
