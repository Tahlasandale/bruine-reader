import 'package:bruine/services/sentence_splitter.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> texts(String s) => splitSentences(s).map((e) => e.text).toList();

void main() {
  group('splitSentences', () {
    test('deux phrases simples', () {
      expect(texts('Il pleut. Nous restons ici.'), [
        'Il pleut.',
        'Nous restons ici.',
      ]);
    });

    test('abréviations M. et Mme ne coupent pas', () {
      expect(texts('M. Dupont arrive. Mme Martin le suit.'), [
        'M. Dupont arrive.',
        'Mme Martin le suit.',
      ]);
    });

    test('etc. coupe avant majuscule, pas avant minuscule', () {
      expect(texts('Des pommes, etc. Il part.'), [
        'Des pommes, etc.',
        'Il part.',
      ]);
      expect(texts('Des pommes, etc., puis du pain.'), [
        'Des pommes, etc., puis du pain.',
      ]);
    });

    test('initiales', () {
      expect(texts('J. R. R. Tolkien a écrit. Puis il est mort.'), [
        'J. R. R. Tolkien a écrit.',
        'Puis il est mort.',
      ]);
    });

    test('nombres décimaux', () {
      expect(texts('Pi vaut 3.14 environ. C\'est connu.'), [
        'Pi vaut 3.14 environ.',
        'C\'est connu.',
      ]);
    });

    test('points de suspension', () {
      expect(texts('Il hésita... Puis il parla.'), [
        'Il hésita...',
        'Puis il parla.',
      ]);
      expect(texts('Il hésita... puis il parla.'), [
        'Il hésita... puis il parla.',
      ]);
      expect(texts('Il hésita… Puis il parla.'), [
        'Il hésita…',
        'Puis il parla.',
      ]);
    });

    test('incise de dialogue après ?', () {
      expect(texts('— Viens-tu ? demanda-t-elle. Il hocha la tête.'), [
        '— Viens-tu ? demanda-t-elle.',
        'Il hocha la tête.',
      ]);
    });

    test('guillemets fermants', () {
      expect(texts('« Bonjour. » Il partit.'), ['« Bonjour. »', 'Il partit.']);
      expect(texts('«Bonjour.» Il partit.'), ['«Bonjour.»', 'Il partit.']);
    });

    test('point-virgule et deux-points ne coupent pas', () {
      expect(texts('Il vint ; il vit : il vainquit.'), [
        'Il vint ; il vit : il vainquit.',
      ]);
    });

    test('sans ponctuation finale', () {
      expect(texts('Un titre sans point'), ['Un titre sans point']);
    });

    test('offsets cohérents', () {
      const s = 'Il pleut. Nous restons.';
      final spans = splitSentences(s);
      expect(spans.length, 2);
      expect(
        s.substring(spans[0].startOffset, spans[0].endOffset),
        'Il pleut.',
      );
      expect(spans[1].startOffset, 10);
    });

    test('texte vide ou espaces', () {
      expect(texts(''), isEmpty);
      expect(texts('   \n '), isEmpty);
    });
  });
}
