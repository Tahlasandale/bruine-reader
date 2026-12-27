import 'package:bruine/services/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSettings', () {
    test('valeurs par défaut', () {
      const s = AppSettings();
      expect(s.globalVolume, 1.0);
      expect(s.pitch, 1.0);
      expect(s.speechRate, 0.5);
      expect(s.voiceName, isNull);
      expect(s.voiceLocale, isNull);
    });

    test('copyWith borne les valeurs', () {
      final s = const AppSettings().copyWith(
        globalVolume: 3.0,
        pitch: 0.1,
        speechRate: 9.0,
      );
      expect(s.globalVolume, AppSettings.maxGlobalVolume);
      expect(s.pitch, AppSettings.minPitch);
      expect(s.speechRate, AppSettings.maxSpeechRate);

      final s2 = const AppSettings().copyWith(
        globalVolume: -1.0,
        pitch: 99.0,
        speechRate: 0.0,
      );
      expect(s2.globalVolume, AppSettings.minGlobalVolume);
      expect(s2.pitch, AppSettings.maxPitch);
      expect(s2.speechRate, AppSettings.minSpeechRate);
    });

    test('sérialisation aller-retour', () {
      final s = const AppSettings().copyWith(
        globalVolume: 0.7,
        pitch: 1.2,
        speechRate: 0.65,
        voiceName: 'fr-fr-x-fra-local',
        voiceLocale: 'fr-FR',
      );
      expect(AppSettings.fromMap(s.toMap()), s);
    });

    test('fromMap tolère les valeurs absentes ou invalides', () {
      expect(AppSettings.fromMap(const {}), const AppSettings());
      final s = AppSettings.fromMap(const {'globalVolume': 'fort', 'pitch': 2});
      expect(s.globalVolume, AppSettings.defaultGlobalVolume);
      expect(s.pitch, AppSettings.maxPitch);
    });

    test('clearVoice retire la voix choisie', () {
      final s = const AppSettings()
          .copyWith(voiceName: 'v', voiceLocale: 'fr-FR')
          .copyWith(clearVoice: true);
      expect(s.voiceName, isNull);
      expect(s.voiceLocale, isNull);
    });
  });

  group('VoiceOption.parseList', () {
    test('français d\'abord, trié, dédupliqué, entrées invalides ignorées', () {
      final voices = VoiceOption.parseList([
        {'name': 'en-us-x', 'locale': 'en-US'},
        {'name': 'fr-b', 'locale': 'fr-FR'},
        {'name': 'fr-a', 'locale': 'fr-CA'},
        {'name': 'fr-b', 'locale': 'fr-FR'},
        {'name': '', 'locale': 'fr-FR'},
        {'locale': 'de-DE'},
        'pas une map',
        {'name': 'de-x', 'locale': 'de-DE'},
      ]);
      expect(voices.map((v) => v.name), ['fr-a', 'fr-b', 'de-x', 'en-us-x']);
      expect(voices.first.isFrench, isTrue);
      expect(voices.last.isFrench, isFalse);
    });

    test('entrée non-liste = liste vide', () {
      expect(VoiceOption.parseList(null), isEmpty);
      expect(VoiceOption.parseList('x'), isEmpty);
    });
  });
}
