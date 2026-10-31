import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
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

/// Casos de uso del motor Bettercap.
abstract interface class IBettercapEngineService {
  /// Arranca el proceso y el canal de eventos.
  Future<StartBettercapEngineOutput> startEngine(
    StartBettercapEngineInput input,
  );

  /// Detiene el motor de forma ordenada e idempotente.
  Future<StopBettercapEngineOutput> stopEngine(StopBettercapEngineInput input);

  /// Lee la lista viva de hosts del motor.
  Future<RefreshBettercapHostsOutput> refreshHosts(
    RefreshBettercapHostsInput input,
  );

  /// Ejecuta un descubrimiento activo acotado en segundos.
  Future<DiscoverBettercapHostsOutput> discoverHosts(
    DiscoverBettercapHostsInput input,
  );

  /// Cancela la espera del descubrimiento en curso.
  Future<CancelBettercapDiscoveryOutput> cancelDiscovery(
    CancelBettercapDiscoveryInput input,
  );

  /// Lee el estado de los módulos del motor.
  Future<ReadBettercapModulesOutput> readModules(
    ReadBettercapModulesInput input,
  );

  /// Lista las interfaces de red con IPv4.
  Future<ListBettercapInterfacesOutput> listInterfaces(
    ListBettercapInterfacesInput input,
  );

  /// Eventos crudos del motor, delegados al repositorio.
  Stream<BettercapEvent> get events;
}
