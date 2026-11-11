import 'dart:async';

/// Vigila que nmap siga emitiendo salida durante un escaneo.
///
/// Cada llamada a [touch] reinicia la cuenta atrás; si el plazo [timeout]
/// vence sin actividad se invoca [onStall] una sola vez. Un [timeout] menor o
/// igual a cero deshabilita el watchdog y [arm] no crea ningún timer.
final class NmapInactivityWatchdog {
  NmapInactivityWatchdog({required this.timeout, required this.onStall});

  final Duration timeout;
  final void Function() onStall;

  Timer? _timer;

  /// `true` mientras haya una cuenta atrás activa.
  bool get isArmed => _timer != null;

  /// Arranca el watchdog. Es un no-op si [timeout] es cero o negativo.
  void arm() {
    if (timeout <= Duration.zero) return;
    _restart();
  }

  /// Reinicia la cuenta atrás si el watchdog está armado.
  void touch() {
    if (_timer == null) return;
    _restart();
  }

  /// Cancela la cuenta atrás y libera el timer.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void _restart() {
    _timer?.cancel();
    _timer = Timer(timeout, () {
      _timer = null;
      onStall();
    });
  }
}
