import 'package:shared_preferences/shared_preferences.dart';

/// Réglages de Bruine : volume global, voix TTS (pitch, vitesse, voix).
/// Logique pure et bornée ici, persistance via [SettingsStore].
class AppSettings {
  const AppSettings({
    this.globalVolume = defaultGlobalVolume,
    this.pitch = defaultPitch,
    this.speechRate = defaultSpeechRate,
    this.voiceName,
    this.voiceLocale,
    this.downloadedVoiceId,
  });

  static const defaultGlobalVolume = 1.0;
  static const defaultPitch = 1.0;

  /// Valeur flutter_tts Android : 0.5 = vitesse normale.
  static const defaultSpeechRate = 0.5;

  static const minGlobalVolume = 0.0;
  static const maxGlobalVolume = 1.0;
  static const minPitch = 0.5;
  static const maxPitch = 2.0;
  static const minSpeechRate = 0.1;
  static const maxSpeechRate = 1.0;

  /// Volume global 0..1, appliqué à la voix et aux ambiances.
  final double globalVolume;

  /// Hauteur de la voix, 1.0 = normale.
  final double pitch;

  /// Vitesse de lecture flutter_tts, 0.5 = normale sur Android.
  final double speechRate;

  /// Voix système choisie (null = voix par défaut du moteur).
  final String? voiceName;
  final String? voiceLocale;

  /// Voix téléchargée du catalogue sélectionnée (id du catalogue).
  /// Null = voix système. Si le modèle a été supprimé, repli système.
  final String? downloadedVoiceId;

  /// Vitesse pour le moteur sherpa-onnx : 1.0 = normale, dérivée du
  /// réglage flutter_tts (0.5 = normale sur Android).
  double get sherpaSpeed => (speechRate / defaultSpeechRate).clamp(0.5, 2.0);

  AppSettings copyWith({
    double? globalVolume,
    double? pitch,
    double? speechRate,
    String? voiceName,
    String? voiceLocale,
    String? downloadedVoiceId,
    bool clearVoice = false,
    bool clearDownloadedVoice = false,
  }) {
    return AppSettings(
      globalVolume: (globalVolume ?? this.globalVolume).clamp(
        minGlobalVolume,
        maxGlobalVolume,
      ),
      pitch: (pitch ?? this.pitch).clamp(minPitch, maxPitch),
      speechRate: (speechRate ?? this.speechRate).clamp(
        minSpeechRate,
        maxSpeechRate,
      ),
      voiceName: clearVoice ? null : (voiceName ?? this.voiceName),
      voiceLocale: clearVoice ? null : (voiceLocale ?? this.voiceLocale),
      downloadedVoiceId: clearDownloadedVoice
          ? null
          : (downloadedVoiceId ?? this.downloadedVoiceId),
    );
  }

  Map<String, Object?> toMap() => {
    'globalVolume': globalVolume,
    'pitch': pitch,
    'speechRate': speechRate,
    'voiceName': voiceName,
    'voiceLocale': voiceLocale,
    'downloadedVoiceId': downloadedVoiceId,
  };

  factory AppSettings.fromMap(Map<String, Object?> map) {
    double readDouble(String key, double fallback) {
      final v = map[key];
      return v is num ? v.toDouble() : fallback;
    }

    String? readString(String key) {
      final v = map[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    return const AppSettings().copyWith(
      globalVolume: readDouble('globalVolume', defaultGlobalVolume),
      pitch: readDouble('pitch', defaultPitch),
      speechRate: readDouble('speechRate', defaultSpeechRate),
      voiceName: readString('voiceName'),
      voiceLocale: readString('voiceLocale'),
      downloadedVoiceId: readString('downloadedVoiceId'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.globalVolume == globalVolume &&
      other.pitch == pitch &&
      other.speechRate == speechRate &&
      other.voiceName == voiceName &&
      other.voiceLocale == voiceLocale &&
      other.downloadedVoiceId == downloadedVoiceId;

  @override
  int get hashCode => Object.hash(
    globalVolume,
    pitch,
    speechRate,
    voiceName,
    voiceLocale,
    downloadedVoiceId,
  );
}

/// Une voix système proposée par le moteur TTS.
class VoiceOption {
  const VoiceOption({required this.name, required this.locale});

  final String name;
  final String locale;

  bool get isFrench => language == 'fr';

  /// Code langue de la locale : 'fr-FR' et 'fr_FR' donnent 'fr'.
  String get language => locale.toLowerCase().split(RegExp('[-_]')).first;

  /// Langues présentes dans une liste de voix, français d'abord,
  /// puis alphabétique. Pour le filtre de l'écran Paramètres.
  static List<String> languagesOf(List<VoiceOption> voices) {
    final languages = {for (final v in voices) v.language}.toList();
    languages.sort((a, b) {
      if (a == 'fr') return -1;
      if (b == 'fr') return 1;
      return a.compareTo(b);
    });
    return languages;
  }

  /// Filtre par langue ; null = toutes les langues.
  static List<VoiceOption> filterByLanguage(
    List<VoiceOption> voices,
    String? language,
  ) {
    if (language == null) return voices;
    return [
      for (final v in voices)
        if (v.language == language) v,
    ];
  }

  /// Filtre par défaut : français si des voix françaises existent,
  /// sinon toutes les langues.
  static String? defaultLanguageFilter(List<VoiceOption> voices) =>
      voices.any((v) => v.isFrench) ? 'fr' : null;

  /// Phrase d'écoute dans la langue de la voix, pour juger la voix
  /// sans la sélectionner. Repli anglais pour les langues non prévues.
  String get sampleText => switch (language) {
    'fr' =>
      'Bonjour, ceci est un échantillon de la voix de Bruine, '
          'avec la pluie en fond.',
    'de' => 'Hallo, dies ist eine Hörprobe der Stimme von Bruine.',
    'es' => 'Hola, esta es una muestra de la voz de Bruine.',
    'it' => 'Ciao, questo è un campione della voce di Bruine.',
    'pt' => 'Olá, esta é uma amostra da voz de Bruine.',
    'nl' => 'Hallo, dit is een voorbeeld van de stem van Bruine.',
    _ => 'Hello, this is a sample of the Bruine voice, with rain behind it.',
  };

  /// Nom de langue lisible pour les puces du filtre.
  static String languageLabel(String code) => switch (code) {
    'fr' => 'Français',
    'en' => 'English',
    'de' => 'Deutsch',
    'es' => 'Español',
    'it' => 'Italiano',
    'pt' => 'Português',
    'nl' => 'Nederlands',
    _ => code.toUpperCase(),
  };

  /// Parse la réponse brute de flutter_tts getVoices :
  /// liste de maps {name, locale, ...}. Ignore les entrées incomplètes,
  /// déduplique, trie les voix françaises d'abord puis par locale/nom.
  static List<VoiceOption> parseList(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final voices = <VoiceOption>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = entry['name']?.toString().trim() ?? '';
      final locale = entry['locale']?.toString().trim() ?? '';
      if (name.isEmpty || locale.isEmpty) continue;
      if (!seen.add('$name|$locale')) continue;
      voices.add(VoiceOption(name: name, locale: locale));
    }
    voices.sort((a, b) {
      if (a.isFrench != b.isFrench) return a.isFrench ? -1 : 1;
      final byLocale = a.locale.compareTo(b.locale);
      return byLocale != 0 ? byLocale : a.name.compareTo(b.name);
    });
    return voices;
  }

  @override
  bool operator ==(Object other) =>
      other is VoiceOption && other.name == name && other.locale == locale;

  @override
  int get hashCode => Object.hash(name, locale);
}

/// Persistance des réglages entre lancements (shared_preferences).
///
/// Schéma versionné pour les mises à jour de l'app : la v0 (builds
/// d'avant le 27 décembre 2026) n'avait pas de clé de version, mêmes
/// clés de valeurs. Le chargement est tolérant : clé absente, type
/// inattendu ou schéma plus récent que ce build = valeurs par défaut
/// pour ce qui n'est pas lisible, jamais de crash.
class SettingsStore {
  static const _prefix = 'bruine.settings.';
  static const schemaVersion = 1;
  static const _versionKey = '${_prefix}schemaVersion';

  Future<AppSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // prefs.get() plutôt que getDouble()/getString() : ces derniers
      // lèvent si une ancienne version a écrit un autre type.
      return AppSettings.fromMap({
        'globalVolume': prefs.get('${_prefix}globalVolume'),
        'pitch': prefs.get('${_prefix}pitch'),
        'speechRate': prefs.get('${_prefix}speechRate'),
        'voiceName': prefs.get('${_prefix}voiceName'),
        'voiceLocale': prefs.get('${_prefix}voiceLocale'),
        'downloadedVoiceId': prefs.get('${_prefix}downloadedVoiceId'),
      });
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_versionKey, schemaVersion);
    await prefs.setDouble('${_prefix}globalVolume', settings.globalVolume);
    await prefs.setDouble('${_prefix}pitch', settings.pitch);
    await prefs.setDouble('${_prefix}speechRate', settings.speechRate);
    if (settings.downloadedVoiceId == null) {
      await prefs.remove('${_prefix}downloadedVoiceId');
    } else {
      await prefs.setString(
        '${_prefix}downloadedVoiceId',
        settings.downloadedVoiceId!,
      );
    }
    if (settings.voiceName == null) {
      await prefs.remove('${_prefix}voiceName');
      await prefs.remove('${_prefix}voiceLocale');
    } else {
      await prefs.setString('${_prefix}voiceName', settings.voiceName!);
      await prefs.setString(
        '${_prefix}voiceLocale',
        settings.voiceLocale ?? '',
      );
    }
  }
}
