import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bruine/models/voice_catalog.dart';
import 'package:bruine/services/app_settings.dart';
import 'package:bruine/services/sherpa_voice.dart';
import 'package:bruine/services/voice_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('catalogue', () {
    test('voix françaises Piper léger + Kokoro qualité', () {
      expect(voiceCatalog.length, 5);
      final piper = voiceCatalog.where((v) => v.engine == VoiceEngine.piper);
      expect(piper.length, 4);
      expect(piper.every((v) => v.tier == VoiceTier.light), isTrue);
      final kokoro = voiceCatalog.singleWhere(
        (v) => v.engine == VoiceEngine.kokoro,
      );
      expect(kokoro.tier, VoiceTier.quality);
      expect(kokoro.speakerId, 30); // ff_siwis
      expect(kokoro.bundleName, contains('int8'));
    });

    test('URLs de téléchargement sherpa-onnx et tailles plausibles', () {
      for (final voice in voiceCatalog) {
        expect(
          voice.downloadUrl,
          'https://github.com/k2-fsa/sherpa-onnx/releases/download/'
          'tts-models/${voice.bundleName}.tar.bz2',
        );
        expect(voice.downloadBytes, greaterThan(50 * 1024 * 1024));
        expect(voice.sizeLabel, endsWith('Mo'));
      }
      // mls-medium répond 404 dans les releases : absent du catalogue.
      expect(voiceCatalog.any((v) => v.bundleName.contains('mls')), isFalse);
    });

    test('aperçus Piper vérifiés, gilles et Kokoro sans aperçu', () {
      for (final id in [
        'piper-siwis-medium',
        'piper-upmc-medium',
        'piper-tom-medium',
      ]) {
        expect(catalogVoiceById(id)!.previewUrl, contains('piper-samples'));
      }
      expect(catalogVoiceById('piper-gilles-low')!.previewUrl, isNull);
      expect(catalogVoiceById('kokoro-ff-siwis-int8')!.previewUrl, isNull);
      expect(catalogVoiceById('inconnue'), isNull);
      expect(catalogVoiceById(null), isNull);
    });
  });

  group('RTF', () {
    test('calcul et seuil d\'avertissement', () {
      final rtf = realTimeFactor(
        synthesisTime: const Duration(seconds: 2),
        audioDuration: const Duration(seconds: 10),
      );
      expect(rtf, closeTo(0.2, 0.001));
      expect(rtfTooSlow(rtf), isFalse);
      expect(rtfTooSlow(0.8), isTrue);
      expect(rtfTooSlow(0.79), isFalse);
      expect(
        realTimeFactor(
          synthesisTime: const Duration(seconds: 1),
          audioDuration: Duration.zero,
        ),
        double.infinity,
      );
      expect(rtfLabel(0.2), contains('RTF 0.20'));
      expect(rtfLabel(1.5), contains('trop lent'));
    });
  });

  group('extraction bundle', () {
    test('saute espeak-ng-data et les dossiers', () {
      expect(shouldExtractBundleFile('bundle/model.onnx'), isTrue);
      expect(shouldExtractBundleFile('bundle/tokens.txt'), isTrue);
      expect(shouldExtractBundleFile('bundle/espeak-ng-data/fr_dict'), isFalse);
      expect(shouldExtractBundleFile('bundle/'), isFalse);
    });

    test('extractBundle écrit les fichiers utiles seulement', () async {
      final tmp = await Directory.systemTemp.createTemp('bruine_voice_');
      addTearDown(() => tmp.delete(recursive: true));
      final archive = Archive()
        ..addFile(ArchiveFile.string('bundle/model.onnx', 'modele'))
        ..addFile(ArchiveFile.string('bundle/tokens.txt', 'tokens'))
        ..addFile(ArchiveFile.string('bundle/espeak-ng-data/fr_dict', 'dict'))
        ..addFile(ArchiveFile.string('../evil.txt', 'evil'));
      final tar = TarEncoder().encode(archive);
      final bz2 = BZip2Encoder().encode(tar);
      final archiveFile = File('${tmp.path}/bundle.tar.bz2');
      await archiveFile.writeAsBytes(bz2);
      final out = Directory('${tmp.path}/out');
      await out.create();
      extractBundle(archiveFile.path, out.path);
      expect(await File('${out.path}/bundle/model.onnx').exists(), isTrue);
      expect(await File('${out.path}/bundle/tokens.txt').exists(), isTrue);
      expect(
        await File('${out.path}/bundle/espeak-ng-data/fr_dict').exists(),
        isFalse,
      );
      expect(await File('${tmp.path}/evil.txt').exists(), isFalse);
    });
  });

  group('réglages voix téléchargée', () {
    test('persistance aller-retour et vitesse sherpa', () {
      const settings = AppSettings(downloadedVoiceId: 'piper-siwis-medium');
      final restored = AppSettings.fromMap(settings.toMap());
      expect(restored.downloadedVoiceId, 'piper-siwis-medium');
      expect(const AppSettings().sherpaSpeed, 1.0);
      expect(const AppSettings(speechRate: 1.0).sherpaSpeed, 2.0);
      expect(const AppSettings(speechRate: 0.1).sherpaSpeed, 0.5);
      final cleared = settings.copyWith(clearDownloadedVoice: true);
      expect(cleared.downloadedVoiceId, isNull);
    });
  });

  group('audio synthétisé', () {
    test('WAV PCM16 et durée/RTF', () {
      final audio = SynthesizedAudio(
        samples: Float32List.fromList([0, 0.5, -0.5, 1]),
        sampleRate: 4,
        synthesisTime: const Duration(milliseconds: 500),
      );
      expect(audio.duration, const Duration(seconds: 1));
      expect(audio.rtf, closeTo(0.5, 0.001));
      final wav = audio.toWavBytes();
      expect(wav.length, 44 + 8);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    });
  });
}
