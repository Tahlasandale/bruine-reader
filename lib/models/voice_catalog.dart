/// Catalogue statique versionné des voix téléchargeables de Bruine.
///
/// URLs et tailles vérifiées par requête HTTP le 28 décembre 2026
/// (releases sherpa-onnx `tts-models`, samples Piper officiels).
/// `vits-piper-fr_FR-mls-medium` répond 404 dans les releases
/// sherpa-onnx : il est donc absent du catalogue.
library;

enum VoiceTier { light, quality }

enum VoiceEngine { piper, kokoro }

extension VoiceTierLabel on VoiceTier {
  String get label => switch (this) {
    VoiceTier.light => 'Léger',
    VoiceTier.quality => 'Qualité',
  };
}

class CatalogVoice {
  const CatalogVoice({
    required this.id,
    required this.label,
    required this.description,
    required this.tier,
    required this.engine,
    required this.bundleName,
    required this.downloadBytes,
    required this.modelFile,
    required this.license,
    this.previewUrl,
    this.speakerId = 0,
  });

  /// Identifiant stable persisté dans les réglages.
  final String id;
  final String label;
  final String description;
  final VoiceTier tier;
  final VoiceEngine engine;

  /// Nom de l'archive `<bundleName>.tar.bz2` dans les releases
  /// sherpa-onnx, et du dossier extrait.
  final String bundleName;

  /// Taille de l'archive à télécharger, en octets (vérifiée).
  final int downloadBytes;

  /// Fichier modèle principal dans le bundle extrait.
  final String modelFile;

  final String license;

  /// Échantillon audio écoutable en streaming avant téléchargement,
  /// null quand aucun sample officiel n'a été vérifié.
  final String? previewUrl;

  /// Locuteur dans le modèle (Kokoro ff_siwis = 30).
  final int speakerId;

  String get downloadUrl =>
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/'
      'tts-models/$bundleName.tar.bz2';

  String get sizeLabel {
    final mb = downloadBytes / (1024 * 1024);
    return '${mb.round()} Mo';
  }
}

const _piperSamples =
    'https://rhasspy.github.io/piper-samples/samples/fr/fr_FR';

/// Version du catalogue embarqué ; à incrémenter si les bundles changent.
const voiceCatalogVersion = 1;

const voiceCatalog = <CatalogVoice>[
  CatalogVoice(
    id: 'piper-siwis-medium',
    label: 'Siwis (Piper)',
    description: 'Voix de femme, référence française Piper, 22 kHz.',
    tier: VoiceTier.light,
    engine: VoiceEngine.piper,
    bundleName: 'vits-piper-fr_FR-siwis-medium',
    downloadBytes: 67207459,
    modelFile: 'fr_FR-siwis-medium.onnx',
    license: 'CC BY 4.0 (base SIWIS)',
    previewUrl: '$_piperSamples/siwis/medium/speaker_0.mp3',
  ),
  CatalogVoice(
    id: 'piper-upmc-medium',
    label: 'UPMC (Piper)',
    description: 'Voix de femme, corpus UPMC, 22 kHz.',
    tier: VoiceTier.light,
    engine: VoiceEngine.piper,
    bundleName: 'vits-piper-fr_FR-upmc-medium',
    downloadBytes: 80422639,
    modelFile: 'fr_FR-upmc-medium.onnx',
    license: 'Voir MODEL_CARD du bundle',
    previewUrl: '$_piperSamples/upmc/medium/speaker_0.mp3',
  ),
  CatalogVoice(
    id: 'piper-tom-medium',
    label: 'Tom (Piper)',
    description: 'Voix d\'homme, 44 kHz.',
    tier: VoiceTier.light,
    engine: VoiceEngine.piper,
    bundleName: 'vits-piper-fr_FR-tom-medium',
    downloadBytes: 67202955,
    modelFile: 'fr_FR-tom-medium.onnx',
    license: 'AGPLv3 (voir MODEL_CARD du bundle)',
    previewUrl: '$_piperSamples/tom/medium/speaker_0.mp3',
  ),
  CatalogVoice(
    id: 'piper-gilles-low',
    label: 'Gilles (Piper)',
    description:
        'Voix d\'homme, qualité basse 16 kHz, la plus légère '
        'à faire tourner. Aucun échantillon officiel vérifié.',
    tier: VoiceTier.light,
    engine: VoiceEngine.piper,
    bundleName: 'vits-piper-fr_FR-gilles-low',
    downloadBytes: 67094350,
    modelFile: 'fr_FR-gilles-low.onnx',
    license: 'Voir MODEL_CARD du bundle',
  ),
  CatalogVoice(
    id: 'kokoro-ff-siwis-int8',
    label: 'Siwis (Kokoro-82M int8)',
    description:
        'La plus naturelle, une seule voix française dans le '
        'modèle multilingue quantifié int8. Téléchargement plus lourd, '
        'synthèse plus lente : à réserver aux téléphones rapides.',
    tier: VoiceTier.quality,
    engine: VoiceEngine.kokoro,
    bundleName: 'kokoro-int8-multi-lang-v1_0',
    downloadBytes: 132371493,
    modelFile: 'model.int8.onnx',
    license: 'Apache-2.0 (Kokoro-82M)',
    speakerId: 30,
  ),
];

CatalogVoice? catalogVoiceById(String? id) {
  for (final voice in voiceCatalog) {
    if (voice.id == id) return voice;
  }
  return null;
}

/// Facteur temps réel : temps de synthèse / durée audio produite.
/// En dessous de 1, la synthèse avance plus vite que la lecture.
double realTimeFactor({
  required Duration synthesisTime,
  required Duration audioDuration,
}) {
  if (audioDuration <= Duration.zero) return double.infinity;
  return synthesisTime.inMicroseconds / audioDuration.inMicroseconds;
}

/// Au-delà, pré-générer la phrase suivante pendant la lecture devient
/// risqué : l'app avertit dans le catalogue.
const rtfWarningThreshold = 0.8;

bool rtfTooSlow(double rtf) => rtf >= rtfWarningThreshold;

String rtfLabel(double rtf) {
  if (!rtf.isFinite) return 'mesure impossible';
  final verdict = rtfTooSlow(rtf)
      ? 'trop lent pour pré-générer confortablement'
      : 'assez rapide pour pré-générer la phrase suivante';
  return 'RTF ${rtf.toStringAsFixed(2)} sur ce téléphone : $verdict';
}

/// État d'une voix du catalogue vis-à-vis du stockage local.
enum VoiceDownloadState { absent, downloading, downloaded }

/// Un fichier du bundle doit-il être extrait ? On saute
/// `espeak-ng-data/` : le package piper_phonemize embarque ses
/// propres données, inutile de dupliquer ~15 Mo par voix.
bool shouldExtractBundleFile(String path) {
  if (path.contains('espeak-ng-data/')) return false;
  if (path.endsWith('/')) return false;
  return true;
}
