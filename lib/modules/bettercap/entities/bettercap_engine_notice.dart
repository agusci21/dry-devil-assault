import 'package:equatable/equatable.dart';

import 'bettercap_engine_phase.dart';

/// Aviso emitido por el motor durante su ciclo de vida.
///
/// El cubit reacciona a estos avisos para marcar `degraded`, mostrar el gap de
/// eventos o reaccionar a la auto-parada del plan. No transportan el proceso ni
/// handles internos.
sealed class BettercapEngineNotice extends Equatable {
  const BettercapEngineNotice();
}

/// El canal de eventos (WebSocket) quedó conectado.
final class BettercapEventsConnected extends BettercapEngineNotice {
  const BettercapEventsConnected();

  @override
  List<Object?> get props => const <Object?>[];
}

/// El canal de eventos se desconectó; el motor sigue vivo.
final class BettercapEventsDisconnected extends BettercapEngineNotice {
  const BettercapEventsDisconnected();

  @override
  List<Object?> get props => const <Object?>[];
}

/// La reconexión puede haber dejado un hueco en el stream de eventos.
final class BettercapEventsGap extends BettercapEngineNotice {
  const BettercapEventsGap();

  @override
  List<Object?> get props => const <Object?>[];
}

/// El proceso del motor terminó por su cuenta con [code].
final class BettercapProcessExited extends BettercapEngineNotice {
  const BettercapProcessExited(this.code);

  final int code;

  @override
  List<Object?> get props => [code];
}

/// El motor funciona en modo degradado (por ejemplo, sin WebSocket).
final class BettercapDegraded extends BettercapEngineNotice {
  const BettercapDegraded();

  @override
  List<Object?> get props => const <Object?>[];
}

/// El plan se detuvo solo al vencer su temporizador de seguridad.
final class BettercapPlanAutoStopped extends BettercapEngineNotice {
  const BettercapPlanAutoStopped(this.reason);

  final BettercapStopReason reason;

  @override
  List<Object?> get props => [reason];
}
