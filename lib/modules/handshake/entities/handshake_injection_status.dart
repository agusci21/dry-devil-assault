import 'package:equatable/equatable.dart';

/// Fase observable de la inyección de deauth durante una captura.
///
/// `passive` significa que la captura sigue activa pero sin deauth: no se pudo
/// inyectar y se continúa en modo pasivo para no perder el objetivo.
enum HandshakeInjectionPhase {
  unknown,
  testing,
  active,
  retrying,
  passive,
  unavailable,
}

/// Estado observable de la inyección, publicado por el repositorio.
///
/// La UI local y SDUI lo consumen vía `ValueListenable` sin conocer el backend
/// que lo produce. No contiene lógica de reintentos: solo describe la fase
/// actual y, si aplica, el próximo intento programado.
final class HandshakeInjectionStatus extends Equatable {
  const HandshakeInjectionStatus({
    required this.phase,
    required this.message,
    this.attempt = 0,
    this.maxAttempts = 0,
    this.nextRetry,
  });

  const HandshakeInjectionStatus.unknown()
    : phase = HandshakeInjectionPhase.unknown,
      message = '',
      attempt = 0,
      maxAttempts = 0,
      nextRetry = null;

  final HandshakeInjectionPhase phase;
  final String message;

  /// Intento actual de inyección (0 antes del primero).
  final int attempt;

  /// Máximo de intentos configurado (0 si no aplica).
  final int maxAttempts;

  /// Tiempo hasta el próximo reintento, si [phase] es `retrying`.
  final Duration? nextRetry;

  /// `true` cuando la captura sigue pero la inyección no está operativa.
  bool get isWarning =>
      phase == HandshakeInjectionPhase.retrying ||
      phase == HandshakeInjectionPhase.passive ||
      phase == HandshakeInjectionPhase.unavailable;

  /// `true` cuando la inyección está confirmada y activa.
  bool get isActive => phase == HandshakeInjectionPhase.active;

  @override
  List<Object?> get props => [phase, message, attempt, maxAttempts, nextRetry];
}
