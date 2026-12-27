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

  AppSettings copyWith({
    double? globalVolume,
    double? pitch,
    double? speechRate,
    String? voiceName,
    String? voiceLocale,
    bool clearVoice = false,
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
    );
  }

  Map<String, Object?> toMap() => {
    'globalVolume': globalVolume,
    'pitch': pitch,
    'speechRate': speechRate,
    'voiceName': voiceName,
    'voiceLocale': voiceLocale,
  };

  factory AppSettings.fromMap(Map<String, Object?> map) {
    double readDouble(String key, double fallback) {
      final v = map[key];
      return v is num ? v.toDouble() : fallback;
    }

    return const AppSettings().copyWith(
      globalVolume: readDouble('globalVolume', defaultGlobalVolume),
      pitch: readDouble('pitch', defaultPitch),
      speechRate: readDouble('speechRate', defaultSpeechRate),
      voiceName: map['voiceName'] as String?,
      voiceLocale: map['voiceLocale'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.globalVolume == globalVolume &&
      other.pitch == pitch &&
      other.speechRate == speechRate &&
      other.voiceName == voiceName &&
      other.voiceLocale == voiceLocale;

  @override
  int get hashCode =>
      Object.hash(globalVolume, pitch, speechRate, voiceName, voiceLocale);
}

/// Une voix système proposée par le moteur TTS.
class VoiceOption {
  const VoiceOption({required this.name, required this.locale});

  final String name;
  final String locale;

  bool get isFrench => locale.toLowerCase().startsWith('fr');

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
class SettingsStore {
  static const _prefix = 'bruine.settings.';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings.fromMap({
      'globalVolume': prefs.getDouble('${_prefix}globalVolume'),
      'pitch': prefs.getDouble('${_prefix}pitch'),
      'speechRate': prefs.getDouble('${_prefix}speechRate'),
      'voiceName': prefs.getString('${_prefix}voiceName'),
      'voiceLocale': prefs.getString('${_prefix}voiceLocale'),
    });
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}globalVolume', settings.globalVolume);
    await prefs.setDouble('${_prefix}pitch', settings.pitch);
    await prefs.setDouble('${_prefix}speechRate', settings.speechRate);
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
