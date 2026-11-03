/// Control de cancelación de un paso de detección.
///
/// El cubit lo crea antes de arrancar el paso, el runner registra cómo detener
/// el proceso activo y el operador puede cancelar desde la UI.
final class VulnStepControl {
  bool _cancelled = false;
  void Function()? _stop;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _stop?.call();
  }

  void attach(void Function() stop) {
    _stop = stop;
    if (_cancelled) stop();
  }

  void detach() {
    _stop = null;
  }
}
