import 'dart:async';

/// Durées proposées dans l'UI, en minutes.
const sleepTimerChoicesMinutes = [5, 10, 15, 20, 30, 45, 60];

/// Minuteur de sommeil : décompte, annulation, déclenchement à l'échéance.
/// Logique pure (aucune dépendance audio) pour être testable seule ;
/// le handler branche [onExpire] sur pause() et [onTick] sur le fondu.
class SleepTimer {
  SleepTimer({
    required this.onExpire,
    this.onTick,
    this.tickInterval = const Duration(seconds: 1),
  });

  final void Function() onExpire;

  /// Appelé à chaque tick avec le temps restant (fondu d'ambiance).
  final void Function(Duration remaining)? onTick;
  final Duration tickInterval;

  Timer? _timer;
  Duration? _remaining;

  final _controller = StreamController<Duration?>.broadcast();

  /// Temps restant, null si désactivé. Émet à chaque tick et aux changements.
  Stream<Duration?> get stream => _controller.stream;
  Duration? get remaining => _remaining;
  bool get isActive => _timer != null;

  void start(Duration duration) {
    cancel(notify: false);
    if (duration <= Duration.zero) {
      _remaining = null;
      _controller.add(null);
      onExpire();
      return;
    }
    _remaining = duration;
    _controller.add(_remaining);
    _timer = Timer.periodic(tickInterval, (_) {
      final left = (_remaining ?? Duration.zero) - tickInterval;
      if (left <= Duration.zero) {
        _timer?.cancel();
        _timer = null;
        _remaining = null;
        _controller.add(null);
        onExpire();
      } else {
        _remaining = left;
        _controller.add(left);
        onTick?.call(left);
      }
    });
  }

  void cancel({bool notify = true}) {
    _timer?.cancel();
    _timer = null;
    if (_remaining != null) {
      _remaining = null;
      if (notify) _controller.add(null);
    }
  }
}

/// « 19:42 », « 1:05:00 » pour l'affichage du temps restant.
String formatRemaining(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}
