import 'dart:async';

/// Temporizador cancelable que dispara el poll de estado de hashcat.
///
/// El cubit depende de esta interfaz para que los tests usen un ticker manual
/// y no esperen relojes reales.
abstract interface class HashcatTicker {
  void cancel();
}

/// Crea un ticker que invoca [onTick] cada [interval].
typedef HashcatTimerFactory = HashcatTicker Function(
  Duration interval,
  void Function() onTick,
);

/// [HashcatTicker] sobre `Timer.periodic`.
final class PeriodicHashcatTicker implements HashcatTicker {
  PeriodicHashcatTicker(Duration interval, void Function() onTick) {
    _timer = Timer.periodic(interval, (_) => onTick());
  }

  Timer? _timer;

  /// Cancela el temporizador. Es idempotente.
  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
