import 'dart:math';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_support.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_plan_runner.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_engine_test_fakes.dart';

/// Comandos `off` que el repositorio envía al detener el motor.
const List<String> engineStopCommands = [
  'https.proxy off',
  'http.proxy off',
  'dns.spoof off',
  'net.sniff off',
  'arp.spoof off',
  'net.probe off',
  'net.recon off',
];

/// Arma un repositorio con todos sus límites falsos y un preflight exitoso.
///
/// Los tests pueden cambiar cualquier fake (por ejemplo [api] o [process])
/// después de construirlo; [repo] ya queda cableado a esas mismas instancias.
final class EngineRepoHarness {
  EngineRepoHarness({
    FakeProcessHandle? handle,
    FakeApiClient? api,
    FakeInterfacesSource? interfaces,
    FakeCapletStore? caplet,
    IPortAllocator? portAllocator,
    ICapletStore? capletStore,
    IBettercapApiClientFactory? apiClientFactory,
    BettercapEventChannelFactory? eventChannelFactory,
    IBettercapPlanRunner Function(IBettercapApiClient api)? planRunnerFactory,
    Duration readinessTimeout = const Duration(milliseconds: 50),
    Duration readinessInterval = const Duration(milliseconds: 10),
    Duration exitTimeout = const Duration(milliseconds: 50),
    Duration orphanWait = Duration.zero,
    Duration discoveryThrottle = const Duration(seconds: 1),
    BettercapClock? clock,
    BettercapDelay? delay,
  }) {
    process = FakeProcessRunner();
    this.handle = handle ?? FakeProcessHandle();
    this.api = api ?? FakeApiClient();
    this.caplet = caplet ?? FakeCapletStore();
    this.interfaces =
        interfaces ??
        FakeInterfacesSource(
          Success<List<BettercapInterface>>(<BettercapInterface>[
            testInterface(),
          ]),
        );
    apiFactory = FakeApiClientFactory(this.api);
    channels = FakeEventChannelFactory();
    shutdown = FakeShutdownCoordinator();
    exporter = FakeEventExporter();
    recorder = FakeRunRecorder();
    timers = FakeTimerFactory();

    process.startHandle = this.handle;
    _seedProcessResults();
    _seedApiResults();

    repo = BettercapEngineRepository(
      processRunner: process,
      apiClientFactory: apiClientFactory ?? apiFactory,
      eventChannelFactory: eventChannelFactory ?? channels.call,
      capletStore: capletStore ?? this.caplet,
      portAllocator: portAllocator ?? FakePortAllocator(),
      interfacesSource: this.interfaces,
      shutdownCoordinator: shutdown,
      eventExporter: exporter,
      runRecorder: recorder,
      planRunnerFactory: planRunnerFactory,
      exportDirectory: '/tmp/dd_bettercap_test/export',
      random: Random(1),
      clock: clock ?? () => DateTime(2026, 10, 30, 12),
      delay: delay ?? immediateDelay,
      timerFactory: timers.create,
      readinessTimeout: readinessTimeout,
      readinessInterval: readinessInterval,
      exitTimeout: exitTimeout,
      discoveryThrottle: discoveryThrottle,
      orphanWait: orphanWait,
    );
  }

  late final FakeProcessRunner process;
  late final FakeProcessHandle handle;
  late final FakeApiClient api;
  late final FakeApiClientFactory apiFactory;
  late final FakeEventChannelFactory channels;
  late final FakeCapletStore caplet;
  late final FakeInterfacesSource interfaces;
  late final FakeShutdownCoordinator shutdown;
  late final FakeEventExporter exporter;
  late final FakeRunRecorder recorder;
  late final FakeTimerFactory timers;
  late final BettercapEngineRepository repo;

  bool _disposed = false;

  /// Arranca el motor con la interfaz indicada.
  Future<Result<BettercapEngine>> start([String interfaceName = 'eth0']) {
    return repo.start(StartBettercapEngineQuery(interfaceName: interfaceName));
  }

  /// Detiene el motor con el motivo indicado.
  Future<Result<BettercapStopReport>> stop([
    BettercapStopReason reason = BettercapStopReason.manual,
  ]) {
    return repo.stop(StopBettercapEngineQuery(reason: reason));
  }

  /// Cierra el repositorio una sola vez; es seguro llamarlo en `tearDown`.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await repo.dispose();
  }

  void _seedProcessResults() {
    process.setResult(
      'which',
      const ['bettercap'],
      const CommandResult(
        exitCode: 0,
        stdout: '/usr/bin/bettercap',
        stderr: '',
      ),
    );
    process.setResult(
      'bettercap',
      const ['-version'],
      const CommandResult(exitCode: 0, stdout: 'bettercap 2.32.0', stderr: ''),
    );
    process.setResult('id', const [
      '-u',
    ], const CommandResult(exitCode: 0, stdout: '0', stderr: ''));
    process.setResult('pgrep', const [
      '-x',
      'bettercap',
    ], const CommandResult(exitCode: 1, stdout: '', stderr: ''));
  }

  void _seedApiResults() {
    api.getResults['interface'] = const BettercapApiOk(<String, Object?>{
      'name': 'eth0',
      'ipv4': '192.168.1.10/24',
      'mac': 'b8:27:eb:12:34:56',
      'prefix': 24,
    });
    api.getResults['gateway'] = const BettercapApiOk(<String, Object?>{
      'ipv4': '192.168.1.1',
      'mac': 'aa:bb:cc:dd:ee:ff',
    });
    api.getResults['modules'] = const BettercapApiOk(<String, Object?>{});
    api.getResults['lan'] = const BettercapApiOk(<String, Object?>{});
    api.getResults['started-at'] = const BettercapApiOk(null);
  }
}
