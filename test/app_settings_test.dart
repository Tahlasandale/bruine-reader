import 'package:bruine/services/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('filtre de langue des voix', () {
    const voices = [
      VoiceOption(name: 'fr-a', locale: 'fr-FR'),
      VoiceOption(name: 'fr-b', locale: 'fr_CA'),
      VoiceOption(name: 'en-a', locale: 'en-US'),
      VoiceOption(name: 'de-a', locale: 'de-DE'),
    ];

    test('langue extraite de la locale', () {
      expect(voices[0].language, 'fr');
      expect(voices[1].language, 'fr');
      expect(voices[1].isFrench, isTrue);
    });

    test('langues présentes, français d\'abord', () {
      expect(VoiceOption.languagesOf(voices), ['fr', 'de', 'en']);
    });

    test('filtre français / toutes', () {
      expect(VoiceOption.filterByLanguage(voices, 'fr').map((v) => v.name), [
        'fr-a',
        'fr-b',
      ]);
      expect(VoiceOption.filterByLanguage(voices, null).length, 4);
      expect(VoiceOption.filterByLanguage(voices, 'es'), isEmpty);
    });

    test('défaut : français si disponible, sinon toutes', () {
      expect(VoiceOption.defaultLanguageFilter(voices), 'fr');
      expect(
        VoiceOption.defaultLanguageFilter(const [
          VoiceOption(name: 'en-a', locale: 'en-US'),
        ]),
        isNull,
      );
      expect(VoiceOption.defaultLanguageFilter(const []), isNull);
    });

    test('échantillon dans la langue de la voix', () {
      expect(voices[0].sampleText, contains('Bonjour'));
      expect(voices[2].sampleText, contains('Hello'));
      expect(voices[3].sampleText, contains('Hallo'));
    });
  });

  group('SettingsStore migration', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('ancien schéma sans version : valeurs relues', () async {
      SharedPreferences.setMockInitialValues({
        'bruine.settings.globalVolume': 0.6,
        'bruine.settings.pitch': 1.3,
        'bruine.settings.voiceName': 'fr-a',
        'bruine.settings.voiceLocale': 'fr-FR',
      });
      final s = await SettingsStore().load();
      expect(s.globalVolume, 0.6);
      expect(s.pitch, 1.3);
      expect(s.voiceName, 'fr-a');
      expect(s.speechRate, AppSettings.defaultSpeechRate);
    });

    test('types corrompus : défauts, pas de crash', () async {
      SharedPreferences.setMockInitialValues({
        'bruine.settings.globalVolume': 'fort',
        'bruine.settings.voiceName': 42,
        'bruine.settings.schemaVersion': 99,
      });
      final s = await SettingsStore().load();
      expect(s, const AppSettings());
    });

    test('save écrit la version du schéma et relit à l\'identique', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore();
      final saved = const AppSettings().copyWith(globalVolume: 0.4, pitch: 0.9);
      await store.save(saved);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt('bruine.settings.schemaVersion'),
        SettingsStore.schemaVersion,
      );
      expect(await store.load(), saved);
    });
  });
}
