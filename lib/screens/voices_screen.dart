import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models/voice_catalog.dart';

/// Catalogue des voix téléchargeables : aperçu en streaming avant
/// téléchargement, paliers léger/qualité avec taille, téléchargement
/// à la demande avec progression, RTF mesuré sur l'appareil après
/// le premier téléchargement, suppression possible.
class VoicesScreen extends StatefulWidget {
  const VoicesScreen({super.key});

  @override
  State<VoicesScreen> createState() => _VoicesScreenState();
}

class _VoicesScreenState extends State<VoicesScreen> {
  final AudioPlayer _previewPlayer = AudioPlayer();
  Set<String> _downloaded = {};
  final Map<String, double> _rtf = {};
  String? _busyVoiceId;
  double? _progress;
  String _phase = '';
  String? _previewingId;
  String? _error;
  String? _errorDetail;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _previewPlayer.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final downloaded = await audioHandler.voiceModels.downloadedIds();
    final rtf = <String, double>{};
    for (final voice in voiceCatalog) {
      final value = await audioHandler.voiceModels.measuredRtf(voice);
      if (value != null) rtf[voice.id] = value;
    }
    if (!mounted) return;
    setState(() {
      _downloaded = downloaded;
      _rtf
        ..clear()
        ..addAll(rtf);
    });
  }

  Future<void> _preview(CatalogVoice voice) async {
    final url = voice.previewUrl;
    if (url == null) return;
    setState(() {
      _previewingId = voice.id;
      _error = null;
      _errorDetail = null;
    });
    try {
      await _previewPlayer.setUrl(url);
      await _previewPlayer.play();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Aperçu impossible (réseau ?).');
      }
    } finally {
      if (mounted) setState(() => _previewingId = null);
    }
  }

  Future<void> _download(CatalogVoice voice) async {
    // Un seul téléchargement à la fois, toutes voix confondues :
    // sans cette garde, lancer une voix B réactivait le bouton de
    // la voix A en cours (bug du 28 décembre 2026).
    if (_busyVoiceId != null) return;
    setState(() {
      _busyVoiceId = voice.id;
      _progress = 0;
      _phase = 'Téléchargement';
      _error = null;
      _errorDetail = null;
    });
    try {
      await audioHandler.voiceModels.download(
        voice,
        onProgress: (fraction, phase) {
          if (!mounted) return;
          setState(() {
            _progress = fraction;
            _phase = phase;
          });
        },
      );
      await _refresh();
      await _measureRtf(voice);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              'Téléchargement échoué. Vérifiez la connexion, '
              'puis réessayez.';
          _errorDetail = '$e';
        });
      }
    } finally {
      if (mounted && _busyVoiceId == voice.id) {
        setState(() {
          _busyVoiceId = null;
          _progress = null;
        });
      }
    }
  }

  /// Mesure le facteur temps réel sur ce téléphone après le premier
  /// téléchargement, en sélectionnant temporairement la voix.
  Future<void> _measureRtf(CatalogVoice voice) async {
    final previous = audioHandler.settings;
    await audioHandler.applySettings(
      previous.copyWith(downloadedVoiceId: voice.id),
    );
    final audio = await audioHandler.synthesizeDownloaded(
      'Bonjour, ceci est une phrase de test pour mesurer la vitesse '
      'de synthèse de cette voix sur ce téléphone.',
    );
    if (audio != null && audio.duration > Duration.zero) {
      await audioHandler.voiceModels.saveMeasuredRtf(voice, audio.rtf);
      await audioHandler.playSynthesized(audio);
    }
    // Restaure la sélection précédente si ce n'était pas cette voix.
    if (previous.downloadedVoiceId != voice.id) {
      await audioHandler.applySettings(previous);
    }
    await _refresh();
  }

  Future<void> _select(CatalogVoice? voice) async {
    final settings = audioHandler.settings;
    await audioHandler.applySettings(
      voice == null
          ? settings.copyWith(clearDownloadedVoice: true)
          : settings.copyWith(downloadedVoiceId: voice.id),
    );
    if (mounted) setState(() {});
  }

  Future<void> _delete(CatalogVoice voice) async {
    if (audioHandler.settings.downloadedVoiceId == voice.id) {
      await _select(null);
    }
    await audioHandler.voiceModels.delete(voice);
    await _refresh();
  }

  Widget _voiceTile(CatalogVoice voice) {
    final downloaded = _downloaded.contains(voice.id);
    final busy = _busyVoiceId == voice.id;
    final anyBusy = _busyVoiceId != null;
    final selected = audioHandler.settings.downloadedVoiceId == voice.id;
    final rtf = _rtf[voice.id];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    voice.label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Chip(label: Text('${voice.tier.label} · ${voice.sizeLabel}')),
              ],
            ),
            const SizedBox(height: 4),
            Text(voice.description),
            Text(
              'Licence : ${voice.license}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (rtf != null)
              Text(
                rtfLabel(rtf),
                style: TextStyle(
                  color: rtfTooSlow(rtf)
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            if (busy && _progress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _progress),
              Text('$_phase… ${((_progress ?? 0) * 100).round()} %'),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (voice.previewUrl != null)
                  OutlinedButton.icon(
                    icon: Icon(
                      _previewingId == voice.id
                          ? Icons.volume_up
                          : Icons.play_circle_outline,
                    ),
                    label: const Text('Écouter l\'aperçu'),
                    onPressed: anyBusy ? null : () => _preview(voice),
                  ),
                if (!downloaded)
                  FilledButton.icon(
                    icon: const Icon(Icons.download),
                    label: Text('Télécharger (${voice.sizeLabel})'),
                    onPressed: anyBusy ? null : () => _download(voice),
                  ),
                if (downloaded && !selected)
                  FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: const Text('Utiliser cette voix'),
                    onPressed: () => _select(voice),
                  ),
                if (downloaded && selected)
                  const Chip(
                    avatar: Icon(Icons.check, size: 18),
                    label: Text('Voix active'),
                  ),
                if (downloaded)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Supprimer'),
                    onPressed: anyBusy ? null : () => _delete(voice),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usingSystem = audioHandler.settings.downloadedVoiceId == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Voix téléchargeables')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const ListTile(
            title: Text('Modèles vocaux hors ligne'),
            subtitle: Text(
              'Écoutez l\'aperçu avant de télécharger. Palier léger : '
              'Piper, rapide partout. Palier qualité : Kokoro, plus '
              'naturel mais plus lourd. Après le premier '
              'téléchargement, Bruine mesure la vitesse réelle sur '
              'ce téléphone.',
            ),
          ),
          if (_error != null)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(_error!),
              subtitle: _errorDetail == null
                  ? null
                  : Text(
                      _errorDetail!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
            ),
          RadioGroup<bool>(
            groupValue: usingSystem,
            onChanged: (value) {
              if (value == true) _select(null);
            },
            child: const RadioListTile<bool>(
              title: Text('Voix système du téléphone'),
              subtitle: Text('Aucun téléchargement, qualité du moteur.'),
              value: true,
            ),
          ),
          for (final voice in voiceCatalog) _voiceTile(voice),
        ],
      ),
    );
  }
}
