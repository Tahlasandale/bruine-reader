import 'dart:io';

import 'package:bruine/models/ambient_sound.dart';
import 'package:bruine/services/moodist_sounds.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MoodistSounds', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('bruine_moodist_test');
    });

    tearDown(() async {
      await tmp.delete(recursive: true);
    });

    test('URLs raw du dépôt Moodist', () {
      final rain = ambientCatalog.firstWhere((s) => s.id == 'rain');
      expect(
        MoodistSounds.urlFor(rain).toString(),
        'https://raw.githubusercontent.com/remvze/moodist/main/'
        'public/sounds/rain/light-rain.mp3',
      );
      for (final sound in ambientCatalog) {
        expect(sound.moodistPath, endsWith('.mp3'));
      }
    });

    test(
      'télécharge, met en cache, puis saute les fichiers présents',
      () async {
        var calls = 0;
        final moodist = MoodistSounds(
          fetcher: (url) async {
            calls++;
            return List<int>.filled(20000, 7);
          },
          directoryProvider: () async => tmp,
        );

        final first = await moodist.downloadAll();
        expect(first.downloaded, ambientCatalog.length);
        expect(first.failed, isEmpty);
        expect(await moodist.cachedCount(), ambientCatalog.length);
        expect(await moodist.cachedFile(ambientCatalog.first), isNotNull);

        final second = await moodist.downloadAll();
        expect(second.downloaded, 0);
        expect(second.skipped, ambientCatalog.length);
        expect(calls, ambientCatalog.length);
      },
    );

    test('échec réseau : rapporté, aucun cache, repli possible', () async {
      final moodist = MoodistSounds(
        fetcher: (url) async => throw const SocketException('offline'),
        directoryProvider: () async => tmp,
      );
      final result = await moodist.downloadAll();
      expect(result.downloaded, 0);
      expect(result.failed.length, ambientCatalog.length);
      expect(result.complete, isFalse);
      expect(await moodist.cachedCount(), 0);
    });

    test('fichier trop petit rejeté', () async {
      final moodist = MoodistSounds(
        fetcher: (url) async => [1, 2, 3],
        directoryProvider: () async => tmp,
      );
      final result = await moodist.downloadAll();
      expect(result.downloaded, 0);
      expect(result.failed.length, ambientCatalog.length);
    });
  });
}
