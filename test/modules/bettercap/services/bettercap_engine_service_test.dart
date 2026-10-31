import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/bettercap_engine_service.dart';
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

import '../entities/bettercap_fixtures.dart';
import 'bettercap_service_test_fakes.dart';

BettercapEngine _engine() {
  return BettercapEngine(
    sessionId: 'session-1',
    interfaceName: 'eth0',
    ipv4: '192.168.1.10',
    prefix: '24',
    mac: 'b8:27:eb:12:34:56',
    version: '2.32.0',
    startedAt: DateTime(2026, 10, 30, 12),
    events: const Stream.empty(),
    notices: const Stream.empty(),
  );
}

BettercapEngineService _service(
  FakeBettercapEngineRepository repository, {
  FakeNetworkInterfacesSource? interfacesSource,
}) {
  return BettercapEngineService(
    repository: repository,
    interfacesSource: interfacesSource ?? FakeNetworkInterfacesSource(),
  );
}

void main() {
  group('BettercapEngineService.startEngine', () {
    test('mapea el éxito y reenvía la interfaz', () async {
      final engine = _engine();
      final repository = FakeBettercapEngineRepository()
        ..startResult = Success(engine);

      final output = await _service(repository)
          .startEngine(const StartBettercapEngineInput(interfaceName: 'wlan0'));

      expect(output, isA<StartBettercapEngineSuccess>());
      expect((output as StartBettercapEngineSuccess).engine, same(engine));
      expect(repository.startCalls, 1);
      expect(repository.lastStartQuery?.interfaceName, 'wlan0');
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..startResult = const Failure(CouldNotExecute('engine_start_failed'));

      final output = await _service(repository)
          .startEngine(const StartBettercapEngineInput(interfaceName: 'eth0'));

      expect(output, isA<StartBettercapEngineFailed>());
      expect(
        (output as StartBettercapEngineFailed).error.code,
        'engine_start_failed',
      );
    });
  });

  group('BettercapEngineService.stopEngine', () {
    test('mapea el informe de parada y reenvía el motivo', () async {
      const report = BettercapStopReport(
        reason: BettercapStopReason.timeout,
        runId: 'run-1',
      );
      final repository = FakeBettercapEngineRepository()
        ..stopResult = const Success(report);

      final output = await _service(repository).stopEngine(
        const StopBettercapEngineInput(reason: BettercapStopReason.timeout),
      );

      expect(output, isA<StopBettercapEngineSuccess>());
      expect((output as StopBettercapEngineSuccess).report, report);
      expect(repository.stopCalls, 1);
      expect(repository.lastStopQuery?.reason, BettercapStopReason.timeout);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..stopResult = const Failure(CouldNotExecute('engine_stop_failed'));

      final output = await _service(repository)
          .stopEngine(const StopBettercapEngineInput());

      expect(output, isA<StopBettercapEngineFailed>());
      expect(
        (output as StopBettercapEngineFailed).error.code,
        'engine_stop_failed',
      );
    });
  });

  group('BettercapEngineService.refreshHosts', () {
    test('devuelve los hosts del repositorio', () async {
      final hosts = [testHost()];
      final repository = FakeBettercapEngineRepository()
        ..hostsResult = Success(hosts);

      final output = await _service(repository)
          .refreshHosts(const RefreshBettercapHostsInput(force: true));

      expect(output, isA<RefreshBettercapHostsSuccess>());
      expect((output as RefreshBettercapHostsSuccess).hosts, same(hosts));
      expect(repository.readHostsCalls, 1);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..hostsResult = const Failure(CouldNotExecute('hosts_failed'));

      final output = await _service(repository)
          .refreshHosts(const RefreshBettercapHostsInput());

      expect(output, isA<RefreshBettercapHostsFailed>());
      expect(
        (output as RefreshBettercapHostsFailed).error.code,
        'hosts_failed',
      );
    });
  });

  group('BettercapEngineService.discoverHosts', () {
    test('devuelve el informe y reenvía los segundos', () async {
      const report = BettercapDiscoveryReport(found: 3, cancelled: true);
      final repository = FakeBettercapEngineRepository()
        ..discoveryResult = const Success(report);

      final output = await _service(repository)
          .discoverHosts(const DiscoverBettercapHostsInput(seconds: 30));

      expect(output, isA<DiscoverBettercapHostsSuccess>());
      expect((output as DiscoverBettercapHostsSuccess).report, report);
      expect(repository.ensureDiscoveryCalls, 1);
      expect(repository.lastDiscoveryQuery?.seconds, 30);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..discoveryResult = const Failure(CouldNotExecute('discovery_failed'));

      final output = await _service(repository)
          .discoverHosts(const DiscoverBettercapHostsInput());

      expect(output, isA<DiscoverBettercapHostsFailed>());
      expect(
        (output as DiscoverBettercapHostsFailed).error.code,
        'discovery_failed',
      );
    });
  });

  group('BettercapEngineService.cancelDiscovery', () {
    test('delega la cancelación en el repositorio', () async {
      final repository = FakeBettercapEngineRepository();

      final output = await _service(repository)
          .cancelDiscovery(const CancelBettercapDiscoveryInput());

      expect(output, isA<CancelBettercapDiscoverySuccess>());
      expect(repository.cancelDiscoveryCalls, 1);
    });
  });

  group('BettercapEngineService.readModules', () {
    test('devuelve el estado de los módulos', () async {
      const modules = [BettercapModuleState(name: 'arp.spoof', running: true)];
      final repository = FakeBettercapEngineRepository()
        ..modulesResult = const Success(modules);

      final output = await _service(repository)
          .readModules(const ReadBettercapModulesInput());

      expect(output, isA<ReadBettercapModulesSuccess>());
      expect((output as ReadBettercapModulesSuccess).modules, modules);
      expect(repository.readModulesCalls, 1);
    });

    test('mapea el fallo del repositorio', () async {
      final repository = FakeBettercapEngineRepository()
        ..modulesResult = const Failure(CouldNotExecute('modules_failed'));

      final output = await _service(repository)
          .readModules(const ReadBettercapModulesInput());

      expect(output, isA<ReadBettercapModulesFailed>());
      expect(
        (output as ReadBettercapModulesFailed).error.code,
        'modules_failed',
      );
    });
  });

  group('BettercapEngineService.listInterfaces', () {
    test('mapea las interfaces de la fuente', () async {
      final interfaces = [testInterface()];
      final repository = FakeBettercapEngineRepository();
      final source = FakeNetworkInterfacesSource()
        ..result = Success(interfaces);

      final output = await _service(
        repository,
        interfacesSource: source,
      ).listInterfaces(const ListBettercapInterfacesInput());

      expect(output, isA<ListBettercapInterfacesSuccess>());
      expect(
        (output as ListBettercapInterfacesSuccess).interfaces,
        same(interfaces),
      );
      expect(source.listCalls, 1);
    });

    test('mapea el fallo de la fuente', () async {
      final repository = FakeBettercapEngineRepository();
      final source = FakeNetworkInterfacesSource()
        ..result = const Failure(CouldNotExecute('interfaces_failed'));

      final output = await _service(
        repository,
        interfacesSource: source,
      ).listInterfaces(const ListBettercapInterfacesInput());

      expect(output, isA<ListBettercapInterfacesFailed>());
      expect(
        (output as ListBettercapInterfacesFailed).error.code,
        'interfaces_failed',
      );
    });
  });

  group('BettercapEngineService.events', () {
    test('delega en el stream del repositorio', () {
      final repository = FakeBettercapEngineRepository();

      expect(_service(repository).events, same(repository.eventsValue));
    });
  });
}
