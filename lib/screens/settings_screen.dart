import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/app_settings.dart';
import 'voices_screen.dart';

/// Paramètres : volume global, pitch, vitesse, voix système.
/// Chaque changement s'applique et se persiste immédiatement.
/// Les voix se filtrent par langue et s'écoutent ligne par ligne,
/// sans avoir à les sélectionner d'abord.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings _settings = audioHandler.settings;
  late final Future<List<VoiceOption>> _voices = audioHandler.availableVoices();

  /// Filtre de langue ; initialisé au premier chargement des voix
  /// (français si disponible, sinon toutes).
  String? _languageFilter;
  bool _filterInitialized = false;

  /// Nom de la voix en cours d'écoute ('' = voix par défaut), null sinon.
  String? _previewingVoice;

  Future<void> _update(AppSettings settings) async {
    setState(() => _settings = settings);
    await audioHandler.applySettings(settings);
  }

  Future<void> _preview(VoiceOption? voice) async {
    setState(() => _previewingVoice = voice?.name ?? '');
    try {
      await audioHandler.speakSample(voice: voice);
    } finally {
      if (mounted && _previewingVoice == (voice?.name ?? '')) {
        setState(() => _previewingVoice = null);
      }
    }
  }

  Widget _previewButton(VoiceOption? voice) {
    final previewing = _previewingVoice == (voice?.name ?? '');
    return IconButton(
      icon: Icon(previewing ? Icons.volume_up : Icons.play_circle_outline),
      tooltip: 'Écouter cette voix',
      onPressed: () => _preview(voice),
    );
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

  Widget _voiceSection(List<VoiceOption> voices) {
    if (!_filterInitialized) {
      _filterInitialized = true;
      _languageFilter = VoiceOption.defaultLanguageFilter(voices);
    }
    final languages = VoiceOption.languagesOf(voices);
    final visible = VoiceOption.filterByLanguage(voices, _languageFilter);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('Toutes (${voices.length})'),
                selected: _languageFilter == null,
                onSelected: (_) => setState(() => _languageFilter = null),
              ),
              for (final language in languages) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    '${VoiceOption.languageLabel(language)} '
                    '(${voices.where((v) => v.language == language).length})',
                  ),
                  selected: _languageFilter == language,
                  onSelected: (_) => setState(() => _languageFilter = language),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        RadioGroup<String?>(
          groupValue: _settings.voiceName,
          onChanged: (name) {
            if (name == null) {
              _update(_settings.copyWith(clearVoice: true));
            } else {
              final voice = voices.firstWhere((v) => v.name == name);
              _update(
                _settings.copyWith(
                  voiceName: voice.name,
                  voiceLocale: voice.locale,
                ),
              );
            }
          },
          child: Column(
            children: [
              RadioListTile<String?>(
                title: const Text('Voix par défaut du moteur'),
                value: null,
                secondary: _previewButton(null),
              ),
              for (final voice in visible)
                RadioListTile<String?>(
                  title: Text(voice.name),
                  subtitle: Text(voice.locale),
                  value: voice.name,
                  secondary: _previewButton(voice),
                ),
              if (visible.isEmpty)
                const ListTile(title: Text('Aucune voix pour cette langue.')),
            ],
          ),
        ),
      ],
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
            label: 'Hauteur de la voix (pitch, voix système seulement)',
            valueLabel: _settings.pitch.toStringAsFixed(2),
            value: _settings.pitch,
            min: AppSettings.minPitch,
            max: AppSettings.maxPitch,
            onChanged: (v) => _update(_settings.copyWith(pitch: v)),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.record_voice_over),
            title: const Text('Voix téléchargeables'),
            subtitle: const Text(
              'Modèles Piper et Kokoro hors ligne, aperçu avant '
              'téléchargement, paliers selon le téléphone.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const VoicesScreen())),
          ),
          const Divider(),
          const ListTile(
            title: Text('Voix système'),
            subtitle: Text(
              'Filtrez par langue, écoutez chaque voix avec le bouton '
              'lecture, puis sélectionnez-la.',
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
              return _voiceSection(voices);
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
