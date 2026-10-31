import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';

/// Ejecuta un plan contra un motor ya listo y gestiona su auto-parada.
abstract interface class IBettercapPlanRunner {
  /// Plan activo, o `null` si no hay ejecución.
  BettercapPlan? get activePlan;

  /// Snapshot de la ejecución en curso.
  BettercapExecution? get activeExecution;

  /// Arranca el setup y los módulos del plan en orden.
  Future<Result<BettercapExecution>> start(BettercapPlan plan);

  /// Detiene el plan (idempotente) y registra la ejecución una sola vez.
  Future<Result<BettercapStopReport>> stop(BettercapStopReason reason);

  /// Reenvía un evento al contador y al exportador, si están activos.
  void addEvent(BettercapEvent event);
}
