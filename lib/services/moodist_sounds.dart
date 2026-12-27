import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/ambient_sound.dart';

/// Téléchargement des vraies boucles d'ambiance depuis le dépôt public
/// Moodist (https://github.com/remvze/moodist, code MIT ; sons sous
/// licence Pixabay ou CC0 selon le fichier, voir README).
///
/// Les MP3 sont stockés dans le dossier documents de l'app
/// (`moodist/<id>.mp3`) et utilisés ensuite hors ligne. Sans réseau ou
/// en cas d'échec, le handler retombe sur les boucles générées embarquées.
class MoodistSounds {
  MoodistSounds({
    Future<List<int>> Function(Uri url)? fetcher,
    Future<Directory> Function()? directoryProvider,
  }) : _fetcher = fetcher ?? _defaultFetcher,
       _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory;

  static const _baseUrl =
      'https://raw.githubusercontent.com/remvze/moodist/main/public/sounds/';

  final Future<List<int>> Function(Uri url) _fetcher;
  final Future<Directory> Function() _directoryProvider;

  static Future<List<int>> _defaultFetcher(Uri url) async {
    final response = await http.get(url).timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    return response.bodyBytes;
  }

  /// URL raw du fichier Moodist correspondant à un son du catalogue.
  static Uri urlFor(AmbientSound sound) =>
      Uri.parse('$_baseUrl${sound.moodistPath}');

  Future<Directory> _cacheDir() async {
    final base = await _directoryProvider();
    final dir = Directory('${base.path}/moodist');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _fileFor(AmbientSound sound) async =>
      File('${(await _cacheDir()).path}/${sound.id}.mp3');

  /// Fichier local si la boucle est déjà téléchargée (taille plausible),
  /// sinon null : le handler utilisera la boucle générée embarquée.
  Future<File?> cachedFile(AmbientSound sound) async {
    final file = await _fileFor(sound);
    if (await file.exists() && await file.length() > 10000) return file;
    return null;
  }

  Future<int> cachedCount() async {
    var count = 0;
    for (final sound in ambientCatalog) {
      if (await cachedFile(sound) != null) count++;
    }
    return count;
  }

  /// Télécharge les boucles manquantes. [onProgress] reçoit
  /// (faits, total, libellé en cours). N'écrase pas un cache valide.
  Future<MoodistDownloadResult> downloadAll({
    void Function(int done, int total, String label)? onProgress,
  }) async {
    var downloaded = 0;
    var skipped = 0;
    final failed = <String>[];
    final total = ambientCatalog.length;
    for (var i = 0; i < total; i++) {
      final sound = ambientCatalog[i];
      onProgress?.call(i, total, sound.label);
      if (await cachedFile(sound) != null) {
        skipped++;
        continue;
      }
      try {
        final bytes = await _fetcher(urlFor(sound));
        if (bytes.length <= 10000) {
          throw const FormatException(
            'Fichier trop petit, téléchargement douteux',
          );
        }
        final file = await _fileFor(sound);
        final tmp = File('${file.path}.part');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(file.path);
        downloaded++;
      } catch (_) {
        failed.add(sound.label);
      }
    }
    onProgress?.call(total, total, '');
    return MoodistDownloadResult(
      downloaded: downloaded,
      skipped: skipped,
      failed: failed,
    );
  }
}

class MoodistDownloadResult {
  const MoodistDownloadResult({
    required this.downloaded,
    required this.skipped,
    required this.failed,
  });

  final int downloaded;
  final int skipped;
  final List<String> failed;

  bool get complete => failed.isEmpty;
}
