import '../services/sentence_splitter.dart';

class Sentence {
  final String text;
  final int chapterIndex;
  final int indexInChapter;
  const Sentence({
    required this.text,
    required this.chapterIndex,
    required this.indexInChapter,
  });
}

class Chapter {
  final String title;
  final List<String> paragraphs;
  final List<Sentence> sentences;

  Chapter({required this.title, required this.paragraphs, required int index})
    : sentences = [
        for (final p in paragraphs)
          for (final span in splitSentences(p))
            Sentence(
              text: span.text,
              chapterIndex: index,
              indexInChapter: 0, // renuméroté ci-dessous
            ),
      ] {
    for (var i = 0; i < sentences.length; i++) {
      sentences[i] = Sentence(
        text: sentences[i].text,
        chapterIndex: index,
        indexInChapter: i,
      );
    }
  }
}

class ReadingDocument {
  final String title;
  final String? author;
  final List<Chapter> chapters;

  /// Id dans la bibliothèque persistée, si le document en vient.
  /// Sert à enregistrer la position de lecture au fil de l'écoute.
  final String? libraryId;

  const ReadingDocument({
    required this.title,
    this.author,
    required this.chapters,
    this.libraryId,
  });

  int get sentenceCount =>
      chapters.fold(0, (sum, c) => sum + c.sentences.length);

  ReadingDocument withLibraryId(String id) => ReadingDocument(
    title: title,
    author: author,
    chapters: chapters,
    libraryId: id,
  );

  /// Ramène une position (restaurée, peut-être d'une autre édition du
  /// livre) dans les bornes réelles du document.
  ReadingPosition clampPosition(ReadingPosition pos) {
    if (chapters.isEmpty) return const ReadingPosition(0, 0);
    final chapter = pos.chapterIndex.clamp(0, chapters.length - 1);
    final count = chapters[chapter].sentences.length;
    final sentence = count == 0 ? 0 : pos.sentenceIndex.clamp(0, count - 1);
    return ReadingPosition(chapter, sentence);
  }

  /// Progression globale 0..1 à une position donnée.
  double progressAt(ReadingPosition pos) {
    final total = sentenceCount;
    if (total == 0) return 0;
    final clamped = clampPosition(pos);
    var done = clamped.sentenceIndex;
    for (var i = 0; i < clamped.chapterIndex; i++) {
      done += chapters[i].sentences.length;
    }
    return (done / total).clamp(0.0, 1.0);
  }
}

/// Position de lecture : l'unité de navigation et de reprise.
class ReadingPosition {
  final int chapterIndex;
  final int sentenceIndex;
  const ReadingPosition(this.chapterIndex, this.sentenceIndex);

  @override
  bool operator ==(Object other) =>
      other is ReadingPosition &&
      other.chapterIndex == chapterIndex &&
      other.sentenceIndex == sentenceIndex;

  @override
  int get hashCode => Object.hash(chapterIndex, sentenceIndex);
}
