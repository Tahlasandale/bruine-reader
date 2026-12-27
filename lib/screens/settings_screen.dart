import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/app_settings.dart';

/// Paramètres : volume global, pitch, vitesse, voix système.
/// Chaque changement s'applique et se persiste immédiatement.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings _settings = audioHandler.settings;
  late final Future<List<VoiceOption>> _voices = audioHandler.availableVoices();
  bool _previewing = false;

  Future<void> _update(AppSettings settings) async {
    setState(() => _settings = settings);
    await audioHandler.applySettings(settings);
  }

  Future<void> _preview() async {
    setState(() => _previewing = true);
    try {
      await audioHandler.speakSample();
    } finally {
      if (mounted) setState(() => _previewing = false);
    }
  }

  Widget _slider({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
  }) {
    return ListTile(
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text(valueLabel)],
      ),
      subtitle: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ratePercent =
        (_settings.speechRate / AppSettings.defaultSpeechRate * 100).round();
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        children: [
          _slider(
            label: 'Volume global',
            valueLabel: '${(_settings.globalVolume * 100).round()} %',
            value: _settings.globalVolume,
            min: AppSettings.minGlobalVolume,
            max: AppSettings.maxGlobalVolume,
            onChanged: (v) => _update(_settings.copyWith(globalVolume: v)),
          ),
          _slider(
            label: 'Vitesse de lecture',
            valueLabel: '$ratePercent %',
            value: _settings.speechRate,
            min: AppSettings.minSpeechRate,
            max: AppSettings.maxSpeechRate,
            onChanged: (v) => _update(_settings.copyWith(speechRate: v)),
          ),
          _slider(
            label: 'Hauteur de la voix (pitch)',
            valueLabel: _settings.pitch.toStringAsFixed(2),
            value: _settings.pitch,
            min: AppSettings.minPitch,
            max: AppSettings.maxPitch,
            onChanged: (v) => _update(_settings.copyWith(pitch: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: FilledButton.icon(
              onPressed: _previewing ? null : _preview,
              icon: const Icon(Icons.play_arrow),
              label: Text(_previewing ? 'Lecture…' : 'Écouter un échantillon'),
            ),
          ),
          const Divider(),
          const ListTile(
            title: Text('Voix système'),
            subtitle: Text('Voix françaises d\'abord.'),
          ),
          RadioGroup<String?>(
            groupValue: _settings.voiceName,
            onChanged: (_) => _update(_settings.copyWith(clearVoice: true)),
            child: const RadioListTile<String?>(
              title: Text('Voix par défaut du moteur'),
              value: null,
            ),
          ),
          FutureBuilder<List<VoiceOption>>(
            future: _voices,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final voices = snapshot.data ?? const <VoiceOption>[];
              if (voices.isEmpty) {
                return const ListTile(
                  title: Text('Aucune voix listée par le moteur TTS.'),
                );
              }
              return RadioGroup<String?>(
                groupValue: _settings.voiceName,
                onChanged: (name) {
                  final voice = voices.firstWhere((v) => v.name == name);
                  _update(
                    _settings.copyWith(
                      voiceName: voice.name,
                      voiceLocale: voice.locale,
                    ),
                  );
                },
                child: Column(
                  children: [
                    for (final voice in voices)
                      RadioListTile<String?>(
                        title: Text(voice.name),
                        subtitle: Text(voice.locale),
                        value: voice.name,
                      ),
                  ],
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Réinitialiser les réglages'),
            onTap: () => _update(const AppSettings()),
          ),
        ],
      ),
    );
  }
}
