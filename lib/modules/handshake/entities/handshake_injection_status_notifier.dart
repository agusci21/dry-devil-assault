import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';

/// Estado observable de la inyección implementado en Dart puro.
///
/// El daemon headless se compila con `dart compile exe` y no enlaza Flutter,
/// así que este notifier reemplaza a `ValueNotifier` para que el camino del
/// daemon (`tool/control/main.dart`) no dependa de Flutter.
final class HandshakeInjectionStatusNotifier {
  HandshakeInjectionStatusNotifier([
    HandshakeInjectionStatus value = const HandshakeInjectionStatus.unknown(),
  ]) : _value = value;

  HandshakeInjectionStatus _value;
  final List<void Function()> _listeners = <void Function()>[];

  HandshakeInjectionStatus get value => _value;

  set value(HandshakeInjectionStatus next) {
    if (_value == next) return;
    _value = next;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void dispose() {
    _listeners.clear();
  }
}
