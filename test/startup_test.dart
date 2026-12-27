import 'package:bruine/main.dart';
import 'package:bruine/services/app_settings.dart';
import 'package:bruine/services/audio_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-régression écran noir du 27 décembre 2026 : _applyVoice
/// s'appelait elle-même, init() ne rendait jamais la main et
/// runApp n'était jamais atteint.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Canal flutter_tts mocké : tout réussit immédiatement.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          return 1;
        });
  });

  test('applySettings termine (pas de récursion _applyVoice)', () async {
    SharedPreferences.setMockInitialValues({});
    final handler = BruineAudioHandler();
    await handler
        .applySettings(const AppSettings())
        .timeout(const Duration(seconds: 5));
    await handler
        .applySettings(
          const AppSettings().copyWith(
            voiceName: 'fr-fr-x-fra-local',
            voiceLocale: 'fr-FR',
          ),
        )
        .timeout(const Duration(seconds: 5));
  });

  test('init termine avec des réglages corrompus', () async {
    SharedPreferences.setMockInitialValues({
      'bruine.settings.globalVolume': 'fort',
      'bruine.settings.pitch': true,
      'bruine.ambient.volumes': '{pas du json',
      'bruine.ambient.active': 'pluie',
    });
    final handler = BruineAudioHandler();
    await handler.init().timeout(const Duration(seconds: 10));
  });

  testWidgets('l\'app démarre sur l\'accueil, stores vides', (tester) async {
    SharedPreferences.setMockInitialValues({});
    audioHandler = BruineAudioHandler();
    await tester.pumpWidget(const BruineApp());
    // Laisse le chargement bibliothèque aboutir (ou son timeout de 5 s).
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Bruine'), findsOneWidget);
    expect(find.textContaining('Importez un EPUB'), findsOneWidget);
  });
}
