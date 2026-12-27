import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../models/document.dart';
import 'epub_import.dart';

/// Une entrée de la bibliothèque persistée : le livre lui-même (EPUB copié
/// dans le dossier documents de l'app, ou texte collé) et la position de
/// lecture, pour survivre aux fermetures et aux mises à jour de l'app.
class LibraryEntry {
  const LibraryEntry({
    required this.id,
    required this.title,
    this.author,
    required this.kind,
    this.fileName,
    this.text,
    required this.chapterCount,
    required this.sentenceCount,
    this.chapterSentenceCounts = const [],
    this.position = const ReadingPosition(0, 0),
    required this.addedAtMillis,
  });

  /// Identifiant stable : empreinte du contenu, donc réimporter le même
  /// EPUB retrouve la même entrée (et sa position) au lieu d'un doublon.
  final String id;
  final String title;
  final String? author;

  /// 'epub' ou 'text'.
  final String kind;

  /// Nom du fichier copié dans le dossier bibliothèque (kind == 'epub').
  final String? fileName;

  /// Texte collé (kind == 'text').
  final String? text;

  final int chapterCount;
  final int sentenceCount;

  /// Phrases par chapitre, pour afficher la progression exacte sur
  /// l'écran d'accueil sans rouvrir le livre.
  final List<int> chapterSentenceCounts;
  final ReadingPosition position;
  final int addedAtMillis;

  bool get hasStarted =>
      position.chapterIndex > 0 || position.sentenceIndex > 0;

  /// Progression 0..1 à la position sauvegardée. Exacte si les comptes
  /// par chapitre sont connus, sinon estimation par chapitre.
  double get progress {
    if (sentenceCount <= 0) return 0;
    if (chapterSentenceCounts.isNotEmpty) {
      var done = position.sentenceIndex;
      for (
        var i = 0;
        i < position.chapterIndex && i < chapterSentenceCounts.length;
        i++
      ) {
        done += chapterSentenceCounts[i];
      }
      return (done / sentenceCount).clamp(0.0, 1.0);
    }
    if (chapterCount <= 0) return 0;
    return (position.chapterIndex / chapterCount).clamp(0.0, 1.0);
  }

  LibraryEntry copyWith({ReadingPosition? position}) => LibraryEntry(
    id: id,
    title: title,
    author: author,
    kind: kind,
    fileName: fileName,
    text: text,
    chapterCount: chapterCount,
    sentenceCount: sentenceCount,
    chapterSentenceCounts: chapterSentenceCounts,
    position: position ?? this.position,
    addedAtMillis: addedAtMillis,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'kind': kind,
    'fileName': fileName,
    'text': text,
    'chapterCount': chapterCount,
    'sentenceCount': sentenceCount,
    'chapterSentenceCounts': chapterSentenceCounts,
    'chapterIndex': position.chapterIndex,
    'sentenceIndex': position.sentenceIndex,
    'addedAtMillis': addedAtMillis,
  };

  /// Parse tolérant : toute entrée incomplète ou d'un schéma inconnu est
  /// ignorée plutôt que de faire planter le chargement de la bibliothèque.
  static LibraryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    final kind = raw['kind'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.isEmpty) return null;
    if (kind != 'epub' && kind != 'text') return null;
    int asInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
    return LibraryEntry(
      id: id,
      title: title,
      author: raw['author'] is String ? raw['author'] as String : null,
      kind: kind as String,
      fileName: raw['fileName'] is String ? raw['fileName'] as String : null,
      text: raw['text'] is String ? raw['text'] as String : null,
      chapterCount: asInt(raw['chapterCount']),
      sentenceCount: asInt(raw['sentenceCount']),
      chapterSentenceCounts: raw['chapterSentenceCounts'] is List
          ? [
              for (final v in raw['chapterSentenceCounts'] as List)
                v is num ? v.toInt() : 0,
            ]
          : const [],
      position: ReadingPosition(
        asInt(raw['chapterIndex']).clamp(0, 1 << 30),
        asInt(raw['sentenceIndex']).clamp(0, 1 << 30),
      ),
      addedAtMillis: asInt(raw['addedAtMillis']),
    );
  }
}

/// Empreinte de contenu simple et stable (FNV-1a 64 bits), suffisante
/// pour dédupliquer les imports. Pas un usage cryptographique.
String contentFingerprint(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final b in bytes) {
    hash ^= b;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  return '${bytes.length}-${hash.toRadixString(16)}';
}

/// Persistance de la bibliothèque dans le dossier documents de l'app :
/// `bruine_library/library.json` (métadonnées versionnées) + un fichier
/// par EPUB importé. Les mises à jour de l'APK (même signature) conservent
/// ce dossier ; seule une désinstallation l'efface.
class LibraryStore {
  LibraryStore({Directory? root}) : _rootOverride = root;

  static const schemaVersion = 1;
  static const _dirName = 'bruine_library';
  static const _indexName = 'library.json';

  final Directory? _rootOverride;
  Directory? _rootCache;
  List<LibraryEntry>? _entriesCache;

  Future<Directory> _root() async {
    final cached = _rootCache;
    if (cached != null) return cached;
    final base = _rootOverride ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/$_dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _rootCache = dir;
  }

  Future<File> _indexFile() async =>
      File('${(await _root()).path}/$_indexName');

  /// Charge les entrées. Fichier absent, corrompu ou d'un schéma futur :
  /// on repart de ce qui est lisible, jamais de crash.
  Future<List<LibraryEntry>> load() async {
    final cached = _entriesCache;
    if (cached != null) return cached;
    var entries = <LibraryEntry>[];
    try {
      final file = await _indexFile();
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        final rawList = decoded is Map ? decoded['entries'] : decoded;
        if (rawList is List) {
          entries = [for (final raw in rawList) ?LibraryEntry.fromJson(raw)];
        }
      }
    } catch (_) {
      entries = <LibraryEntry>[];
    }
    entries.sort((a, b) => b.addedAtMillis.compareTo(a.addedAtMillis));
    return _entriesCache = entries;
  }

  Future<void> _persist() async {
    final entries = _entriesCache ?? const <LibraryEntry>[];
    final file = await _indexFile();
    // Écriture atomique : un crash pendant l'écriture ne corrompt pas
    // l'index existant.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'schemaVersion': schemaVersion,
        'entries': [for (final e in entries) e.toJson()],
      }),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  /// Ajoute un EPUB : copie les octets dans le dossier bibliothèque.
  /// Réimport du même fichier = même entrée, position conservée.
  Future<LibraryEntry> addEpub(Uint8List bytes, ReadingDocument doc) async {
    final entries = await load();
    final id = contentFingerprint(bytes);
    for (final e in entries) {
      if (e.id == id) return e;
    }
    final fileName = '$id.epub';
    final file = File('${(await _root()).path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    final entry = LibraryEntry(
      id: id,
      title: doc.title,
      author: doc.author,
      kind: 'epub',
      fileName: fileName,
      chapterCount: doc.chapters.length,
      sentenceCount: doc.sentenceCount,
      chapterSentenceCounts: [for (final c in doc.chapters) c.sentences.length],
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    _entriesCache = [entry, ...entries];
    await _persist();
    return entry;
  }

  Future<LibraryEntry> addText(String title, String text) async {
    final entries = await load();
    final id = contentFingerprint(utf8.encode('$title\n$text'));
    for (final e in entries) {
      if (e.id == id) return e;
    }
    final doc = documentFromText(title, text);
    final entry = LibraryEntry(
      id: id,
      title: title,
      kind: 'text',
      text: text,
      chapterCount: doc.chapters.length,
      sentenceCount: doc.sentenceCount,
      chapterSentenceCounts: [for (final c in doc.chapters) c.sentences.length],
      addedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    _entriesCache = [entry, ...entries];
    await _persist();
    return entry;
  }

  /// Rouvre le document d'une entrée, rattaché à son id de bibliothèque
  /// pour que la position de lecture soit persistée au fil de l'écoute.
  Future<ReadingDocument> open(LibraryEntry entry) async {
    if (entry.kind == 'text') {
      return documentFromText(
        entry.title,
        entry.text ?? '',
      ).withLibraryId(entry.id);
    }
    final file = File('${(await _root()).path}/${entry.fileName}');
    if (!await file.exists()) {
      throw StateError('Fichier du livre introuvable, réimportez-le.');
    }
    final doc = await importEpub(
      await file.readAsBytes(),
      fallbackTitle: entry.title,
    );
    return doc.withLibraryId(entry.id);
  }

  /// Enregistre la position de lecture d'un livre. Appelé à chaque phrase :
  /// l'index est petit, l'écriture atomique protège des interruptions.
  Future<void> savePosition(String id, ReadingPosition position) async {
    final entries = await load();
    var changed = false;
    _entriesCache = [
      for (final e in entries)
        if (e.id == id && e.position != position)
          () {
            changed = true;
            return e.copyWith(position: position);
          }()
        else
          e,
    ];
    if (changed) await _persist();
  }

  Future<void> remove(String id) async {
    final entries = await load();
    for (final e in entries) {
      if (e.id == id && e.fileName != null) {
        final file = File('${(await _root()).path}/${e.fileName}');
        if (await file.exists()) await file.delete();
      }
    }
    _entriesCache = [
      for (final e in entries)
        if (e.id != id) e,
    ];
    await _persist();
  }
}
