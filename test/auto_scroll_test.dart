import 'package:bruine/services/auto_scroll.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const policy = AutoScrollPolicy();
  const viewport = 800.0;

  group('AutoScrollPolicy.scrollDelta', () {
    test('phrase dans la zone confortable : pas de défilement', () {
      expect(
        policy.scrollDelta(
          itemTop: 200,
          itemHeight: 60,
          viewportHeight: viewport,
        ),
        isNull,
      );
      expect(
        policy.scrollDelta(
          itemTop: 400,
          itemHeight: 60,
          viewportHeight: viewport,
        ),
        isNull,
      );
    });

    test('phrase trop basse : défile vers le tiers supérieur', () {
      final delta = policy.scrollDelta(
        itemTop: 700,
        itemHeight: 60,
        viewportHeight: viewport,
      );
      expect(delta, 700 - viewport * 0.30);
    });

    test('phrase au-dessus de l\'écran : défile en arrière', () {
      final delta = policy.scrollDelta(
        itemTop: -300,
        itemHeight: 60,
        viewportHeight: viewport,
      );
      expect(delta, -300 - viewport * 0.30);
      expect(delta! < 0, isTrue);
    });

    test('phrase collée en haut : recentrée vers le tiers', () {
      final delta = policy.scrollDelta(
        itemTop: 10,
        itemHeight: 60,
        viewportHeight: viewport,
      );
      expect(delta, 10 - viewport * 0.30);
    });

    test('force défile même en zone confortable', () {
      final delta = policy.scrollDelta(
        itemTop: 240,
        itemHeight: 60,
        viewportHeight: viewport,
        force: true,
      );
      expect(delta, 0);
    });

    test('viewport nul : rien', () {
      expect(
        policy.scrollDelta(itemTop: 0, itemHeight: 10, viewportHeight: 0),
        isNull,
      );
    });
  });

  group('estimatedOffset', () {
    test('proportionnel dans le chapitre, borné', () {
      expect(
        policy.estimatedOffset(index: 0, itemCount: 101, maxScrollExtent: 1000),
        0,
      );
      expect(
        policy.estimatedOffset(
          index: 50,
          itemCount: 101,
          maxScrollExtent: 1000,
        ),
        500,
      );
      expect(
        policy.estimatedOffset(
          index: 100,
          itemCount: 101,
          maxScrollExtent: 1000,
        ),
        1000,
      );
      expect(
        policy.estimatedOffset(index: 5, itemCount: 1, maxScrollExtent: 1000),
        0,
      );
    });
  });
}
