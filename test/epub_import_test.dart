import 'package:bruine/services/epub_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('htmlToParagraphs', () {
    test('paragraphes, entités et scripts retirés', () {
      const html = '''
        <html><head><style>p{color:red}</style></head><body>
        <h1>Chapitre &eacute;trange</h1>
        <p>M. Dupont arrive &agrave; No&euml;l&#8230;</p>
        <script>alert(1)</script>
        <p>Deuxi&egrave;me paragraphe &amp; suite.</p>
        </body></html>''';
      expect(htmlToParagraphs(html), [
        'Chapitre étrange',
        'M. Dupont arrive à Noël…',
        'Deuxième paragraphe & suite.',
      ]);
    });
  });

  group('documentFromText', () {
    test('découpe en phrases', () {
      final doc = documentFromText('Note', 'Il pleut. Nous restons.\n\nFin.');
      expect(doc.chapters.single.sentences.map((s) => s.text),
          ['Il pleut.', 'Nous restons.', 'Fin.']);
    });
  });
}
