import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:bruine/models/voice_catalog.dart';
import 'package:bruine/services/voice_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Régression du bug du 28 décembre 2026 : deux téléchargements
/// concurrents de la même voix se supprimaient mutuellement le
/// dossier temporaire `.part`, d'où un PathNotFoundException sur
/// bundle.tar.bz2. Le second appel doit rejoindre le premier.
void main() {
  const voice = CatalogVoice(
    id: 'test-voice',
    label: 'Test',
    description: 'Voix de test',
    tier: VoiceTier.light,
    engine: VoiceEngine.piper,
    bundleName: 'test-bundle',
    // Archive de test très compressible : taille annoncée petite
    // pour passer le contrôle « archive trop petite ».
    downloadBytes: 100,
    modelFile: 'model.onnx',
    license: 'test',
  );

  List<int> bundleBytes() {
    final archive = Archive()
      // isDownloaded exige un modèle de plus d'1 Mo.
      ..addFile(
        ArchiveFile.string('test-bundle/model.onnx', 'x' * 1000001),
      )
      ..addFile(ArchiveFile.string('test-bundle/tokens.txt', 'tokens'));
    return BZip2Encoder().encode(TarEncoder().encode(archive));
  }

  test('deux téléchargements concurrents = une seule requête', () async {
    final tmp = await Directory.systemTemp.createTemp('bruine_dl_');
    addTearDown(() => tmp.delete(recursive: true));
    final bytes = bundleBytes();
    var requests = 0;
    final models = VoiceModels(
      directoryProvider: () async => tmp,
      clientFactory: () => MockClient.streaming((request, body) async {
        requests++;
        // Flux lent en deux morceaux : laisse le temps au second
        // appel d'arriver pendant le premier téléchargement.
        final controller = StreamController<List<int>>();
        unawaited(() async {
          final half = bytes.length ~/ 2;
          controller.add(bytes.sublist(0, half));
          await Future<void>.delayed(const Duration(milliseconds: 50));
          controller.add(bytes.sublist(half));
          await controller.close();
        }());
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: bytes.length,
        );
      }),
    );

    final first = models.download(voice);
    final second = models.download(voice);
    await Future.wait([first, second]);

    expect(requests, 1);
    expect(await models.isDownloaded(voice), isTrue);
    final voicesDir = Directory('${tmp.path}/voices');
    final leftovers = await voicesDir
        .list()
        .where((e) => e.path.contains('.part'))
        .toList();
    expect(leftovers, isEmpty);
  });

  test('erreur HTTP propagée, dossier temporaire nettoyé', () async {
    final tmp = await Directory.systemTemp.createTemp('bruine_dl_');
    addTearDown(() => tmp.delete(recursive: true));
    final models = VoiceModels(
      directoryProvider: () async => tmp,
      clientFactory: () => MockClient((request) async {
        return http.Response('introuvable', 404);
      }),
    );

    await expectLater(models.download(voice), throwsA(isA<HttpException>()));
    expect(await models.isDownloaded(voice), isFalse);
    final voicesDir = Directory('${tmp.path}/voices');
    if (await voicesDir.exists()) {
      final leftovers = await voicesDir
          .list()
          .where((e) => e.path.contains('.part'))
          .toList();
      expect(leftovers, isEmpty);
    }
  });
}
