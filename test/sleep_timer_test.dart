import 'package:bruine/services/sleep_timer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SleepTimer', () {
    test('décompte et déclenche à l\'échéance', () async {
      var expired = 0;
      final ticks = <Duration>[];
      final timer = SleepTimer(
        onExpire: () => expired++,
        onTick: ticks.add,
        tickInterval: const Duration(milliseconds: 50),
      );
      timer.start(const Duration(milliseconds: 220));
      expect(timer.isActive, isTrue);
      expect(timer.remaining, const Duration(milliseconds: 220));

      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(expired, 1);
      expect(timer.isActive, isFalse);
      expect(timer.remaining, isNull);
      expect(ticks, isNotEmpty);
      expect(ticks.last < ticks.first, isTrue);
    });

    test('annulation : pas de déclenchement', () async {
      var expired = 0;
      final timer = SleepTimer(
        onExpire: () => expired++,
        tickInterval: const Duration(milliseconds: 50),
      );
      timer.start(const Duration(milliseconds: 200));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      timer.cancel();
      expect(timer.isActive, isFalse);
      expect(timer.remaining, isNull);

      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(expired, 0);
    });

    test('réarmer remplace l\'ancien minuteur', () async {
      var expired = 0;
      final timer = SleepTimer(
        onExpire: () => expired++,
        tickInterval: const Duration(milliseconds: 50),
      );
      timer.start(const Duration(milliseconds: 150));
      timer.start(const Duration(milliseconds: 400));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(expired, 0);
      expect(timer.isActive, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(expired, 1);
    });

    test('durée nulle : déclenchement immédiat', () {
      var expired = 0;
      final timer = SleepTimer(onExpire: () => expired++);
      timer.start(Duration.zero);
      expect(expired, 1);
      expect(timer.isActive, isFalse);
    });

    test('le stream émet restant puis null', () async {
      final timer = SleepTimer(
        onExpire: () {},
        tickInterval: const Duration(milliseconds: 50),
      );
      final events = <Duration?>[];
      final sub = timer.stream.listen(events.add);
      timer.start(const Duration(milliseconds: 120));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await sub.cancel();
      expect(events.first, const Duration(milliseconds: 120));
      expect(events.last, isNull);
    });
  });

  group('formatRemaining', () {
    test('minutes:secondes', () {
      expect(formatRemaining(const Duration(minutes: 20)), '20:00');
      expect(formatRemaining(const Duration(minutes: 19, seconds: 42)),
          '19:42');
      expect(formatRemaining(const Duration(seconds: 5)), '0:05');
    });

    test('heures', () {
      expect(formatRemaining(const Duration(minutes: 65)), '1:05:00');
    });
  });

  test('choix proposés', () {
    expect(sleepTimerChoicesMinutes, contains(20));
    expect(sleepTimerChoicesMinutes.first, 5);
    expect(sleepTimerChoicesMinutes.last, 60);
  });
}
