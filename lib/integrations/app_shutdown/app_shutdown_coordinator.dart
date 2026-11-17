import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';

/// [IAppShutdownCoordinator] sin dependencias de Flutter.
///
/// Cada callback recibe un [timeout] propio para que un recurso colgado no
/// bloquee el cierre. Los errores se capturan y quedan en [errors]; [run] nunca
/// lanza, de modo que el resto de las paradas siempre se intenta.
final class AppShutdownCoordinator implements IAppShutdownCoordinator {
  /// 15 s: the DoS supervisor may spend up to 4 s stopping the process (3 s
  /// graceful + 1 s SIGKILL) and then restoring the monitor interface, where
  /// `systemctl start NetworkManager` / `wpa_supplicant` can take several
  /// seconds. This is a ceiling, not a wait: a fast callback still finishes
  /// immediately and a hung one is abandoned.
  AppShutdownCoordinator({this.timeout = const Duration(seconds: 15)});

  final Duration timeout;
  final List<ShutdownCallback> _callbacks = <ShutdownCallback>[];
  final List<Object> _errors = <Object>[];

  Future<void>? _running;

  /// Errores capturados durante la última ejecución (para diagnóstico).
  List<Object> get errors => List<Object>.unmodifiable(_errors);

  @override
  void register(ShutdownCallback callback) {
    if (_running != null) return;
    _callbacks.add(callback);
  }

  @override
  void unregister(ShutdownCallback callback) {
    _callbacks.remove(callback);
  }

  @override
  Future<void> run() {
    final running = _running;
    if (running != null) return running;
    final future = _run();
    _running = future;
    return future;
  }

  Future<void> _run() async {
    final callbacks = List<ShutdownCallback>.of(_callbacks);
    _callbacks.clear();
    for (final callback in callbacks.reversed) {
      try {
        await callback().timeout(timeout);
      } catch (error) {
        _errors.add(error);
      }
    }
  }
}
