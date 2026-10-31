import 'dart:async';

/// Fuente de tiempo inyectable para tests deterministas.
typedef BettercapClock = DateTime Function();

/// Espera inyectable; los tests pueden resolverla sin dormir.
typedef BettercapDelay = Future<void> Function(Duration duration);

/// Temporizador cancelable mínimo usado por la auto-parada del plan.
abstract interface class BettercapTimer {
  /// Cancela el temporizador; es idempotente.
  void cancel();

  /// Indica si el temporizador sigue pendiente.
  bool get isActive;
}

/// Crea un [BettercapTimer] para [callback].
typedef BettercapTimerFactory = BettercapTimer Function(
  Duration duration,
  void Function() callback,
);

/// Reloj de pared por defecto.
DateTime defaultBettercapClock() => DateTime.now();

/// `Future.delayed` por defecto.
Future<void> defaultBettercapDelay(Duration duration) =>
    Future<void>.delayed(duration);

/// Timer real de `dart:async`.
BettercapTimer defaultBettercapTimer(
  Duration duration,
  void Function() callback,
) => _DartBettercapTimer(Timer(duration, callback));

/// Implementación de [BettercapTimer] sobre `Timer`.
final class _DartBettercapTimer implements BettercapTimer {
  _DartBettercapTimer(this._timer);

  final Timer _timer;

  @override
  void cancel() => _timer.cancel();

  @override
  bool get isActive => _timer.isActive;
}

final RegExp _semverPattern = RegExp(r'(\d+)\.(\d+)\.(\d+)');

/// Extrae `X.Y.Z` del texto de `bettercap -version`.
String? parseBettercapVersion(String text) {
  final match = _semverPattern.firstMatch(text);
  if (match == null) return null;
  return '${match.group(1)}.${match.group(2)}.${match.group(3)}';
}

/// Compara dos versiones semánticas de tres componentes.
///
/// Devuelve un valor negativo, cero o positivo al estilo de `compareTo`.
int compareBettercapVersions(String left, String right) {
  final leftMatch = _semverPattern.firstMatch(left);
  final rightMatch = _semverPattern.firstMatch(right);
  if (leftMatch == null || rightMatch == null) return 0;

  for (var index = 1; index <= 3; index++) {
    final a = int.parse(leftMatch.group(index)!);
    final b = int.parse(rightMatch.group(index)!);
    final result = a.compareTo(b);
    if (result != 0) return result;
  }
  return 0;
}

/// Indica si [text] contiene una versión mayor o igual que [minimum].
bool isBettercapVersionAtLeast(String text, String minimum) {
  final version = parseBettercapVersion(text);
  if (version == null) return false;
  return compareBettercapVersions(version, minimum) >= 0;
}
