import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/voice_catalog.dart';

/// Téléchargement et stockage des voix du catalogue, même pattern que
/// les boucles Moodist : dossier documents (`voices/<bundle>/`),
/// progression, usage hors ligne ensuite, suppression possible.
///
/// L'archive `.tar.bz2` des releases sherpa-onnx est décompressée
/// dans un isolate (plusieurs dizaines de Mo), en sautant
/// `espeak-ng-data/` (voir [shouldExtractBundleFile]).
class VoiceModels {
  VoiceModels({
    Future<Directory> Function()? directoryProvider,
    http.Client Function()? clientFactory,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _clientFactory = clientFactory ?? http.Client.new;

  final Future<Directory> Function() _directoryProvider;
  final http.Client Function() _clientFactory;

  /// Téléchargements en cours, par identifiant de voix. Statique :
  /// la garde vaut même entre deux instances de [VoiceModels].
  /// Un second appel pour la même voix rejoint le téléchargement
  /// en cours au lieu d'en lancer un concurrent qui supprimerait
  /// le dossier temporaire du premier (bug du 28 décembre 2026 :
  /// PathNotFoundException sur bundle.tar.bz2).
  static final Map<String, Future<void>> _inFlight = {};

  static int _attemptCounter = 0;

  Future<Directory> voiceDir(CatalogVoice voice) async {
    final base = await _directoryProvider();
    return Directory('${base.path}/voices/${voice.bundleName}');
  }

  /// La voix est-elle utilisable hors ligne ? Modèle + tokens présents
  /// avec une taille plausible.
  Future<bool> isDownloaded(CatalogVoice voice) async {
    final dir = await voiceDir(voice);
    final model = File('${dir.path}/${voice.modelFile}');
    final tokens = File('${dir.path}/tokens.txt');
    return await model.exists() &&
        await model.length() > 1000000 &&
        await tokens.exists();
  }

  Future<Set<String>> downloadedIds() async {
    final ids = <String>{};
    for (final voice in voiceCatalog) {
      if (await isDownloaded(voice)) ids.add(voice.id);
    }
    return ids;
  }

  /// Télécharge et extrait une voix. [onProgress] reçoit une fraction
  /// 0..1 du téléchargement, puis 1.0 pendant l'extraction.
  /// Écrit dans un dossier temporaire puis renomme : un échec ne
  /// laisse jamais une voix à moitié installée.
  ///
  /// Un seul téléchargement à la fois par voix : un appel pendant
  /// qu'un téléchargement de la même voix est en cours le rejoint
  /// (même résultat, même erreur éventuelle ; son [onProgress]
  /// n'est pas appelé).
  Future<void> download(
    CatalogVoice voice, {
    void Function(double fraction, String phase)? onProgress,
  }) {
    final running = _inFlight[voice.id];
    if (running != null) return running;
    final future = _downloadOnce(voice, onProgress: onProgress);
    _inFlight[voice.id] = future;
    // Libère la garde à la fin, sans avaler l'erreur pour l'appelant.
    future.then(
      (_) {
        _inFlight.remove(voice.id);
      },
      onError: (_) {
        _inFlight.remove(voice.id);
      },
    );
    return future;
  }

  Future<void> _downloadOnce(
    CatalogVoice voice, {
    void Function(double fraction, String phase)? onProgress,
  }) async {
    final dir = await voiceDir(voice);
    // Dossier temporaire unique par tentative : aucun nettoyage ne
    // peut toucher le dossier d'une autre tentative.
    final attempt = ++_attemptCounter;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final tmpDir = Directory('${dir.path}.part-$pid-$attempt-$stamp');
    await tmpDir.create(recursive: true);
    final archiveFile = File('${tmpDir.path}/bundle.tar.bz2');
    await archiveFile.create(recursive: true);
    final client = _clientFactory();
    try {
      final request = http.Request('GET', Uri.parse(voice.downloadUrl));
      final response = await client
          .send(request)
          .timeout(const Duration(minutes: 2));
      if (response.statusCode != 200) {
        throw HttpException(
          'HTTP ${response.statusCode}',
          uri: Uri.parse(voice.downloadUrl),
        );
      }
      final total = response.contentLength ?? voice.downloadBytes;
      var received = 0;
      final sink = archiveFile.openWrite();
      Object? writeError;
      StackTrace? writeTrace;
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call(received / total, 'Téléchargement');
          }
        }
        await sink.flush();
      } catch (e, st) {
        writeError = e;
        writeTrace = st;
      }
      // Ferme le sink et propage son erreur si l'écriture n'en a
      // pas déjà produit une (openWrite est paresseux : l'échec
      // d'ouverture ne remonte que via done).
      try {
        await sink.close();
        await sink.done;
      } catch (e, st) {
        writeError ??= e;
        writeTrace ??= st;
      }
      if (writeError != null) {
        Error.throwWithStackTrace(writeError, writeTrace!);
      }
      if (received < voice.downloadBytes ~/ 2) {
        throw const FormatException('Archive trop petite, douteuse');
      }
      onProgress?.call(1.0, 'Extraction');
      final extractDir = Directory('${tmpDir.path}/extracted');
      await extractDir.create(recursive: true);
      await Isolate.run(() => extractBundle(archiveFile.path, extractDir.path));
      // Le bundle contient un dossier racine du même nom.
      final root = Directory('${extractDir.path}/${voice.bundleName}');
      final source = await root.exists() ? root : extractDir;
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.parent.create(recursive: true);
      await source.rename(dir.path);
    } finally {
      client.close();
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    }
    if (!await isDownloaded(voice)) {
      throw const FormatException('Bundle extrait incomplet');
    }
  }

  Future<void> delete(CatalogVoice voice) async {
    if (_inFlight.containsKey(voice.id)) {
      throw StateError('Téléchargement en cours pour ${voice.label}');
    }
    final dir = await voiceDir(voice);
    if (await dir.exists()) await dir.delete(recursive: true);
    await clearMeasuredRtf(voice);
  }

  // --- RTF mesuré sur l'appareil, persisté par voix ---

  static String _rtfKey(CatalogVoice voice) => 'bruine.voice.rtf.${voice.id}';

  Future<double?> measuredRtf(CatalogVoice voice) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_rtfKey(voice));
    return value is num ? value.toDouble() : null;
  }

  Future<void> saveMeasuredRtf(CatalogVoice voice, double rtf) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_rtfKey(voice), rtf);
  }

  Future<void> clearMeasuredRtf(CatalogVoice voice) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_rtfKey(voice));
  }
}

/// Extraction tar.bz2, exécutée dans un isolate. Fonction top-level
/// pour être passable à [Isolate.run] et testable.
void extractBundle(String archivePath, String outputDir) {
  final bytes = File(archivePath).readAsBytesSync();
  final tarBytes = BZip2Decoder().decodeBytes(bytes);
  final archive = TarDecoder().decodeBytes(tarBytes);
  for (final entry in archive) {
    if (!entry.isFile || !shouldExtractBundleFile(entry.name)) continue;
    // Garde anti path-traversal : rien hors du dossier de sortie.
    final normalized = entry.name.replaceAll('\\', '/');
    if (normalized.contains('../') || normalized.startsWith('/')) continue;
    final file = File('$outputDir/$normalized');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(entry.content as List<int>);
  }
}
