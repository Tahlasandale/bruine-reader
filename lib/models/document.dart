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
  const ReadingDocument({
    required this.title,
    this.author,
    required this.chapters,
  });

  int get sentenceCount =>
      chapters.fold(0, (sum, c) => sum + c.sentences.length);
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
