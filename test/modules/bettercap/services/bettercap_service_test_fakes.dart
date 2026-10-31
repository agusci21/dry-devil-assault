import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/ensure_discovery_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_hosts_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_modules_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/run_commands_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/delete_run_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/read_runs_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/i_bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/read_draft_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/query/save_draft_query.dart';

/// Repositorio del motor falso, con contadores y últimas queries recibidas.
final class FakeBettercapEngineRepository
    implements IBettercapEngineRepository {
  Result<BettercapEngine> startResult = const Failure(GenericError());
  Result<BettercapStopReport> stopResult = const Success(BettercapStopReport());
  Result<List<BettercapHost>> hostsResult = const Success(<BettercapHost>[]);
  Result<List<BettercapModuleState>> modulesResult = const Success(
    <BettercapModuleState>[],
  );
  Result<void> commandsResult = const Success<void>(null);
  Result<BettercapDiscoveryReport> discoveryResult = const Success(
    BettercapDiscoveryReport(),
  );
  Result<BettercapExecution>? startPlanResult;
  Result<BettercapStopReport> stopPlanResult = const Success(
    BettercapStopReport(),
  );

  BettercapEngine? engineValue;
  final Stream<BettercapEvent> eventsValue =
      const Stream<BettercapEvent>.empty();

  int startCalls = 0;
  int stopCalls = 0;
  int readHostsCalls = 0;
  int readModulesCalls = 0;
  int runCommandsCalls = 0;
  int ensureDiscoveryCalls = 0;
  int cancelDiscoveryCalls = 0;
  int startPlanCalls = 0;
  int stopPlanCalls = 0;

  StartBettercapEngineQuery? lastStartQuery;
  StopBettercapEngineQuery? lastStopQuery;
  EnsureBettercapDiscoveryQuery? lastDiscoveryQuery;
  StartBettercapPlanQuery? lastStartPlanQuery;
  StopBettercapPlanQuery? lastStopPlanQuery;

  @override
  BettercapEngine? get engine => engineValue;

  @override
  Stream<BettercapEvent> get events => eventsValue;

  @override
  Future<Result<BettercapEngine>> start(StartBettercapEngineQuery query) async {
    startCalls++;
    lastStartQuery = query;
    return startResult;
  }

  @override
  Future<Result<BettercapStopReport>> stop(
    StopBettercapEngineQuery query,
  ) async {
    stopCalls++;
    lastStopQuery = query;
    return stopResult;
  }

  @override
  Future<Result<List<BettercapHost>>> readHosts(
    ReadBettercapHostsQuery query,
  ) async {
    readHostsCalls++;
    return hostsResult;
  }

  @override
  Future<Result<List<BettercapModuleState>>> readModules(
    ReadBettercapModulesQuery query,
  ) async {
    readModulesCalls++;
    return modulesResult;
  }

  @override
  Future<Result<void>> runCommands(RunBettercapCommandsQuery query) async {
    runCommandsCalls++;
    return commandsResult;
  }

  @override
  Future<Result<BettercapDiscoveryReport>> ensureDiscovery(
    EnsureBettercapDiscoveryQuery query,
  ) async {
    ensureDiscoveryCalls++;
    lastDiscoveryQuery = query;
    return discoveryResult;
  }

  @override
  void cancelDiscovery() {
    cancelDiscoveryCalls++;
  }

  @override
  Future<Result<BettercapExecution>> startPlan(
    StartBettercapPlanQuery query,
  ) async {
    startPlanCalls++;
    lastStartPlanQuery = query;
    return startPlanResult!;
  }

  @override
  Future<Result<BettercapStopReport>> stopPlan(
    StopBettercapPlanQuery query,
  ) async {
    stopPlanCalls++;
    lastStopPlanQuery = query;
    return stopPlanResult;
  }
}

/// Fuente de interfaces falsa con contador.
final class FakeNetworkInterfacesSource implements INetworkInterfacesSource {
  Result<List<BettercapInterface>> result = const Success(
    <BettercapInterface>[],
  );
  int listCalls = 0;

  @override
  Future<Result<List<BettercapInterface>>> list() async {
    listCalls++;
    return result;
  }
}

/// Repositorio de settings falso con contadores.
final class FakeBettercapSettingsRepository
    implements IBettercapSettingsRepository {
  Result<BettercapPlanDraft> loadResult = const Success(BettercapPlanDraft());
  Result<void> saveResult = const Success<void>(null);
  int loadCalls = 0;
  int saveCalls = 0;
  SaveBettercapDraftQuery? lastSaveQuery;

  @override
  Future<Result<BettercapPlanDraft>> loadDraft([
    ReadBettercapDraftQuery query = const ReadBettercapDraftQuery(),
  ]) async {
    loadCalls++;
    return loadResult;
  }

  @override
  Future<Result<void>> saveDraft(SaveBettercapDraftQuery query) async {
    saveCalls++;
    lastSaveQuery = query;
    return saveResult;
  }
}

/// Repositorio del historial falso con contadores.
final class FakeBettercapHistoryRepository
    implements IBettercapHistoryRepository {
  Result<List<BettercapRun>> readResult = const Success(<BettercapRun>[]);
  Result<void> saveResult = const Success<void>(null);
  Result<void> deleteResult = const Success<void>(null);
  int readCalls = 0;
  int saveCalls = 0;
  int deleteCalls = 0;
  ReadBettercapRunsQuery? lastReadQuery;
  SaveBettercapRunQuery? lastSaveQuery;

  @override
  Future<Result<List<BettercapRun>>> read(ReadBettercapRunsQuery query) async {
    readCalls++;
    lastReadQuery = query;
    return readResult;
  }

  @override
  Future<Result<void>> save(SaveBettercapRunQuery query) async {
    saveCalls++;
    lastSaveQuery = query;
    return saveResult;
  }

  @override
  Future<Result<void>> delete(DeleteBettercapRunQuery query) async {
    deleteCalls++;
    return deleteResult;
  }
}
