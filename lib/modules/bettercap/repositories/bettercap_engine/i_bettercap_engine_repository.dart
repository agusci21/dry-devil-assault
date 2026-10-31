import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/ensure_discovery_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_hosts_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_modules_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/run_commands_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_plan_query.dart';

/// Contrato del repositorio que gestiona el proceso y la API de Bettercap.
abstract interface class IBettercapEngineRepository {
  /// Motor activo, o `null` si está detenido.
  BettercapEngine? get engine;

  /// Stream broadcast de eventos (vivo mientras el motor está activo).
  Stream<BettercapEvent> get events;

  /// Preflight + arranque del proceso y del canal de eventos.
  Future<Result<BettercapEngine>> start(StartBettercapEngineQuery query);

  /// Parada ordenada e idempotente del motor.
  Future<Result<BettercapStopReport>> stop(StopBettercapEngineQuery query);

  /// Lista de hosts ordenada y acotada.
  Future<Result<List<BettercapHost>>> readHosts(ReadBettercapHostsQuery query);

  /// Estado tolerante de los módulos.
  Future<Result<List<BettercapModuleState>>> readModules(
    ReadBettercapModulesQuery query,
  );

  /// Envía comandos saneados en orden; aborta en el primer fallo.
  Future<Result<void>> runCommands(RunBettercapCommandsQuery query);

  /// Ejecuta un descubrimiento activo y siempre apaga `net.probe`.
  Future<Result<BettercapDiscoveryReport>> ensureDiscovery(
    EnsureBettercapDiscoveryQuery query,
  );

  /// Cancela la espera del descubrimiento en curso.
  void cancelDiscovery();

  /// Arranca un plan y su temporizador de auto-parada.
  Future<Result<BettercapExecution>> startPlan(StartBettercapPlanQuery query);

  /// Detiene el plan activo y persiste la ejecución una sola vez.
  Future<Result<BettercapStopReport>> stopPlan(StopBettercapPlanQuery query);
}
