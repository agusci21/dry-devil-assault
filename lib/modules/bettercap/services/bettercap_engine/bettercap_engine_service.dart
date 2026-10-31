import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/ensure_discovery_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_hosts_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_modules_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/i_bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/cancel_discovery/cancel_discovery_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/cancel_discovery/cancel_discovery_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/read_modules/read_modules_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/read_modules/read_modules_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/stop_engine/stop_engine_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/stop_engine/stop_engine_output.dart';

/// Implementación de [IBettercapEngineService].
///
/// Solo traduce entradas tipadas a queries del repositorio y mapea
/// `Result<T>` a `XxxOutput`. Toda la E/S vive en el repositorio y en la fuente
/// de interfaces.
final class BettercapEngineService implements IBettercapEngineService {
  BettercapEngineService({
    required IBettercapEngineRepository repository,
    required INetworkInterfacesSource interfacesSource,
  }) : _repository = repository,
       _interfacesSource = interfacesSource;

  final IBettercapEngineRepository _repository;
  final INetworkInterfacesSource _interfacesSource;

  @override
  Stream<BettercapEvent> get events => _repository.events;

  @override
  Future<StartBettercapEngineOutput> startEngine(
    StartBettercapEngineInput input,
  ) async {
    final result = await _repository.start(
      StartBettercapEngineQuery(interfaceName: input.interfaceName),
    );
    return result.fold(
      onSuccess: StartBettercapEngineSuccess.new,
      onFailure: StartBettercapEngineFailed.new,
    );
  }

  @override
  Future<StopBettercapEngineOutput> stopEngine(
    StopBettercapEngineInput input,
  ) async {
    final result = await _repository.stop(
      StopBettercapEngineQuery(reason: input.reason),
    );
    return result.fold(
      onSuccess: StopBettercapEngineSuccess.new,
      onFailure: StopBettercapEngineFailed.new,
    );
  }

  @override
  Future<RefreshBettercapHostsOutput> refreshHosts(
    RefreshBettercapHostsInput input,
  ) async {
    final result = await _repository.readHosts(const ReadBettercapHostsQuery());
    return result.fold(
      onSuccess: RefreshBettercapHostsSuccess.new,
      onFailure: RefreshBettercapHostsFailed.new,
    );
  }

  @override
  Future<DiscoverBettercapHostsOutput> discoverHosts(
    DiscoverBettercapHostsInput input,
  ) async {
    final result = await _repository.ensureDiscovery(
      EnsureBettercapDiscoveryQuery(seconds: input.seconds),
    );
    return result.fold(
      onSuccess: DiscoverBettercapHostsSuccess.new,
      onFailure: DiscoverBettercapHostsFailed.new,
    );
  }

  @override
  Future<CancelBettercapDiscoveryOutput> cancelDiscovery(
    CancelBettercapDiscoveryInput input,
  ) {
    _repository.cancelDiscovery();
    return Future<CancelBettercapDiscoveryOutput>.value(
      const CancelBettercapDiscoverySuccess(),
    );
  }

  @override
  Future<ReadBettercapModulesOutput> readModules(
    ReadBettercapModulesInput input,
  ) async {
    final result = await _repository.readModules(
      const ReadBettercapModulesQuery(),
    );
    return result.fold(
      onSuccess: ReadBettercapModulesSuccess.new,
      onFailure: ReadBettercapModulesFailed.new,
    );
  }

  @override
  Future<ListBettercapInterfacesOutput> listInterfaces(
    ListBettercapInterfacesInput input,
  ) async {
    final result = await _interfacesSource.list();
    return result.fold(
      onSuccess: ListBettercapInterfacesSuccess.new,
      onFailure: ListBettercapInterfacesFailed.new,
    );
  }
}
