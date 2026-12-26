import 'dart:typed_data';

import 'package:epub_pro/epub_pro.dart';

import '../models/document.dart';

/// Convertit le HTML d'un chapitre EPUB en paragraphes de texte brut.
List<String> htmlToParagraphs(String html) {
  var s = html;
  s = s.replaceAll(
    RegExp(
      r'<(script|style)[^>]*>.*?</\1>',
      caseSensitive: false,
      dotAll: true,
    ),
    ' ',
  );
  // Les blocs deviennent des séparateurs de paragraphes.
  s = s.replaceAll(
    RegExp(
      r'</(p|div|h[1-6]|li|blockquote|section|article)>',
      caseSensitive: false,
    ),
    '\n\n',
  );
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  s = _decodeEntities(s);
  return s
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim())
      .where((p) => p.isNotEmpty)
      .toList();
}

String _decodeEntities(String s) {
  const named = {
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&nbsp;': '\u00A0',
    '&rsquo;': '’',
    '&lsquo;': '‘',
    '&rdquo;': '”',
    '&ldquo;': '“',
    '&hellip;': '…',
    '&mdash;': '—',
    '&ndash;': '–',
    '&eacute;': 'é',
    '&egrave;': 'è',
    '&agrave;': 'à',
    '&ccedil;': 'ç',
    '&ecirc;': 'ê',
    '&icirc;': 'î',
    '&ocirc;': 'ô',
    '&ucirc;': 'û',
    '&iuml;': 'ï',
    '&euml;': 'ë',
    '&uuml;': 'ü',
    '&oelig;': 'œ',
  };
  var out = s;
  named.forEach((k, v) => out = out.replaceAll(k, v));
  out = out.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!)),
  );
  out = out.replaceAllMapped(
    RegExp(r'&#x([0-9a-fA-F]+);'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  return out;
}

Future<ReadingDocument> importEpub(
  Uint8List bytes, {
  String fallbackTitle = 'Sans titre',
}) async {
  final book = await EpubReader.readBook(bytes);
  final chapters = <Chapter>[];

  void addChapter(EpubChapter epubChapter) {
    final paragraphs = htmlToParagraphs(epubChapter.htmlContent ?? '');
    if (paragraphs.isNotEmpty) {
      chapters.add(
        Chapter(
          title: (epubChapter.title?.trim().isNotEmpty ?? false)
              ? epubChapter.title!.trim()
              : 'Chapitre ${chapters.length + 1}',
          paragraphs: paragraphs,
          index: chapters.length,
        ),
      );
    }
    for (final sub in epubChapter.subChapters) {
      addChapter(sub);
    }
  }

  for (final c in book.chapters) {
    addChapter(c);
  }

  return ReadingDocument(
    title: (book.title?.trim().isNotEmpty ?? false)
        ? book.title!.trim()
        : fallbackTitle,
    author: book.author,
    chapters: chapters,
  );
}

/// Document d'un seul chapitre à partir d'un texte collé (article, note).
ReadingDocument documentFromText(String title, String text) {
  final paragraphs = text
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  return ReadingDocument(
    title: title,
    chapters: [Chapter(title: title, paragraphs: paragraphs, index: 0)],
  );
}
