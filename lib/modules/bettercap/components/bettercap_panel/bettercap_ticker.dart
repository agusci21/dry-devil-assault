import 'dart:async';

/// Fábrica de temporizadores inyectable para tests deterministas.
///
/// El valor por defecto usa `Timer.periodic`; los tests pueden devolver un
/// `Timer` falso y disparar sus callbacks manualmente.
typedef BettercapTimerFactory = Timer Function(
  Duration interval,
  void Function() onTick,
);

/// Fábrica por defecto: repite [onTick] cada [interval].
Timer periodicBettercapTimer(Duration interval, void Function() onTick) {
  return Timer.periodic(interval, (_) => onTick());
}

/// Reloj cancelable que emite la hora actual a intervalos regulares.
///
/// El cubit no depende de este reloj para el contador de ejecución, pero la
/// clase existe como pieza testeable y reutilizable por vistas que necesiten
/// refrescar la hora sin polling de red.
final class BettercapTicker {
  BettercapTicker({
    this.interval = const Duration(seconds: 1),
    DateTime Function()? clock,
    BettercapTimerFactory? timerFactory,
  }) : _clock = clock ?? DateTime.now,
       _factory = timerFactory ?? periodicBettercapTimer;

  /// Intervalo entre emisiones.
  final Duration interval;

  final DateTime Function() _clock;
  final BettercapTimerFactory _factory;
  final StreamController<DateTime> _controller =
      StreamController<DateTime>.broadcast();

  Timer? _timer;

  /// Hora actual emitida en cada tick.
  Stream<DateTime> get ticks => _controller.stream;

  /// Indica si el temporizador está activo.
  bool get isRunning => _timer?.isActive ?? false;

  /// Arranca el ticker. Es idempotente.
  void start() {
    if (isRunning || _controller.isClosed) return;
    _timer = _factory(interval, _emitNow);
  }

  /// Detiene el ticker sin cerrar el stream. Es idempotente.
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Detiene el ticker y cierra el stream.
  Future<void> dispose() async {
    stop();
    if (!_controller.isClosed) await _controller.close();
  }

  void _emitNow() {
    if (_controller.isClosed) return;
    _controller.add(_clock());
  }
}
