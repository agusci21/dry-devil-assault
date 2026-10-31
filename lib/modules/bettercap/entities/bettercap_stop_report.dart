import 'package:equatable/equatable.dart';

import 'bettercap_engine_phase.dart';

/// Resultado de detener el motor o un plan.
///
/// [restored] indica que no quedó ningún `off` pendiente; [failures] conserva
/// los comandos que fallaron para que la UI muestre el aviso de restauración
/// ARP. [runId] solo se rellena cuando la parada persistió una ejecución.
final class BettercapStopReport extends Equatable {
  const BettercapStopReport({
    this.reason = BettercapStopReason.manual,
    this.restored = true,
    this.failures = const [],
    this.runId,
  });

  /// Motivo de la parada.
  final BettercapStopReason reason;

  /// Todos los módulos se apagaron correctamente.
  final bool restored;

  /// Comandos `off` que fallaron, con el mensaje normalizado.
  final List<String> failures;

  /// Identificador de la ejecución registrada, si la hubo.
  final String? runId;

  @override
  List<Object?> get props => [reason, restored, failures, runId];
}
