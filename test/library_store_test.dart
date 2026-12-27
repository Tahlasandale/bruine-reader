import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bruine/models/document.dart';
import 'package:bruine/services/library_store.dart';
import 'package:flutter_test/flutter_test.dart';

ReadingDocument fakeDoc(String title) => ReadingDocument(
  title: title,
  author: 'Auteur',
  chapters: [
    Chapter(title: 'Un', paragraphs: ['Première phrase. Deuxième.'], index: 0),
    Chapter(title: 'Deux', paragraphs: ['Troisième phrase.'], index: 1),
  ],
);

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('bruine-lib'));
  tearDown(() async => tmp.delete(recursive: true));

  test('texte collé : ajout, relecture après redémarrage, position', () async {
    final store = LibraryStore(root: tmp);
    final entry = await store.addText('Note', 'Bonjour le monde. Au revoir.');
    expect(entry.kind, 'text');

    // Nouveau store = relancement de l'app.
    final store2 = LibraryStore(root: tmp);
    final entries = await store2.load();
    expect(entries.length, 1);
    expect(entries.single.title, 'Note');

    await store2.savePosition(entry.id, const ReadingPosition(0, 1));
    final store3 = LibraryStore(root: tmp);
    final reloaded = (await store3.load()).single;
    expect(reloaded.position, const ReadingPosition(0, 1));
    expect(reloaded.hasStarted, isTrue);

    final doc = await store3.open(reloaded);
    expect(doc.libraryId, entry.id);
    expect(doc.sentenceCount, 2);
  });

  test('EPUB : copie du fichier, déduplication par contenu', () async {
    final store = LibraryStore(root: tmp);
    final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
    final e1 = await store.addEpub(bytes, fakeDoc('Livre'));
    await store.savePosition(e1.id, const ReadingPosition(1, 0));

    // Réimport du même fichier : même entrée, position conservée.
    final e2 = await store.addEpub(bytes, fakeDoc('Livre'));
    expect(e2.id, e1.id);
    expect((await store.load()).length, 1);
    expect((await store.load()).single.position, const ReadingPosition(1, 0));

    final copied = File('${tmp.path}/bruine_library/${e1.fileName}');
    expect(await copied.exists(), isTrue);
    expect(await copied.readAsBytes(), bytes);
  });

  test('index corrompu ou schéma inconnu : pas de crash', () async {
    final dir = Directory('${tmp.path}/bruine_library');
    await dir.create(recursive: true);
    await File('${dir.path}/library.json').writeAsString('pas du json {{{');
    expect(await LibraryStore(root: tmp).load(), isEmpty);

    await File('${dir.path}/library.json').writeAsString(
      jsonEncode({
        'schemaVersion': 99,
        'entries': [
          {'id': 'x', 'title': 'Futur', 'kind': 'text', 'text': 'Salut.'},
          {'incomplet': true},
          'pas une map',
        ],
      }),
    );
    final entries = await LibraryStore(root: tmp).load();
    expect(entries.length, 1);
    expect(entries.single.title, 'Futur');
  });

  test('suppression : entrée et fichier retirés', () async {
    final store = LibraryStore(root: tmp);
    final e = await store.addEpub(Uint8List.fromList([9, 9]), fakeDoc('X'));
    await store.remove(e.id);
    expect(await LibraryStore(root: tmp).load(), isEmpty);
    expect(
      await File('${tmp.path}/bruine_library/${e.fileName}').exists(),
      isFalse,
    );
  });

  test('progression affichée sur l\'accueil, exacte par chapitre', () async {
    final store = LibraryStore(root: tmp);
    final e = await store.addEpub(Uint8List.fromList([7]), fakeDoc('Livre'));
    expect(e.chapterSentenceCounts, [2, 1]);
    expect(e.progress, 0);
    await store.savePosition(e.id, const ReadingPosition(1, 0));
    final reloaded = (await LibraryStore(root: tmp).load()).single;
    expect(reloaded.progress, closeTo(2 / 3, 1e-9));
  });

  test('position invalide restaurée : repli propre, pas de crash', () async {
    final dir = Directory('${tmp.path}/bruine_library');
    await dir.create(recursive: true);
    await File('${dir.path}/library.json').writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        'entries': [
          {
            'id': 'abc',
            'title': 'Note',
            'kind': 'text',
            'text': 'Une phrase. Une autre.',
            'chapterCount': 1,
            'sentenceCount': 2,
            'chapterIndex': 42,
            'sentenceIndex': 999,
          },
        ],
      }),
    );
    final store = LibraryStore(root: tmp);
    final entry = (await store.load()).single;
    final doc = await store.open(entry);
    // Le livre a changé / position hors bornes : clampé à la dernière phrase.
    expect(doc.clampPosition(entry.position), const ReadingPosition(0, 1));
  });

  group('ReadingDocument', () {
    test('clampPosition borne une position restaurée', () {
      final doc = fakeDoc('Livre');
      expect(
        doc.clampPosition(const ReadingPosition(9, 9)),
        const ReadingPosition(1, 0),
      );
      expect(
        doc.clampPosition(const ReadingPosition(-1, -2)),
        const ReadingPosition(0, 0),
      );
    });

    test('progressAt', () {
      final doc = fakeDoc('Livre'); // 3 phrases
      expect(doc.progressAt(const ReadingPosition(0, 0)), 0);
      expect(doc.progressAt(const ReadingPosition(1, 0)), closeTo(2 / 3, 1e-9));
    });
  });
}
