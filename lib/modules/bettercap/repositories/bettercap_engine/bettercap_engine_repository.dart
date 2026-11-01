import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_channel.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_support.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_plan_runner.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_plan_runner.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/ensure_discovery_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_hosts_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/read_modules_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/run_commands_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_engine_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/stop_plan_query.dart';

/// Crea un canal WebSocket nuevo para cada conexión.
///
/// El canal real es de un solo uso (al fallar cierra su stream), por lo que no
/// se puede reutilizar entre reconexiones.
typedef BettercapEventChannelFactory = IBettercapEventChannel Function();

/// Repositorio que gestiona el proceso, la API y los eventos de Bettercap.
///
/// Es el único punto del módulo que conoce `IProcessRunner` y los clientes de
/// integración. No importa `dart:io` ni Flutter: todo el I/O pasa por las
/// integraciones inyectadas.
final class BettercapEngineRepository implements IBettercapEngineRepository {
  BettercapEngineRepository({
    required IProcessRunner processRunner,
    required IBettercapApiClientFactory apiClientFactory,
    required BettercapEventChannelFactory eventChannelFactory,
    required ICapletStore capletStore,
    required IPortAllocator portAllocator,
    required INetworkInterfacesSource interfacesSource,
    required IAppShutdownCoordinator shutdownCoordinator,
    required IBettercapEventExporter eventExporter,
    IBettercapRunRecorder? runRecorder,
    IBettercapPlanRunner Function(IBettercapApiClient api)? planRunnerFactory,
    String exportDirectory = BettercapCommandBuilder.captureDir,
    Random? random,
    BettercapClock? clock,
    BettercapDelay? delay,
    BettercapTimerFactory? timerFactory,
    Duration readinessTimeout = const Duration(seconds: 20),
    Duration readinessInterval = BettercapConstants.readinessInterval,
    Duration exitTimeout = const Duration(seconds: 5),
    Duration discoveryThrottle = const Duration(seconds: 1),
    Duration orphanWait = BettercapConstants.orphanWait,
  }) : _processRunner = processRunner,
       _apiClientFactory = apiClientFactory,
       _eventChannelFactory = eventChannelFactory,
       _capletStore = capletStore,
       _portAllocator = portAllocator,
       _interfacesSource = interfacesSource,
       _shutdownCoordinator = shutdownCoordinator,
       _eventExporter = eventExporter,
       _runRecorder = runRecorder,
       _planRunnerFactory = planRunnerFactory,
       _exportDirectory = exportDirectory,
       _random = random ?? Random.secure(),
       _clock = clock ?? defaultBettercapClock,
       _delay = delay ?? defaultBettercapDelay,
       _timerFactory = timerFactory ?? defaultBettercapTimer,
       _readinessTimeout = readinessTimeout,
       _readinessInterval = readinessInterval,
       _exitTimeout = exitTimeout,
       _discoveryThrottle = discoveryThrottle,
       _orphanWait = orphanWait;

  final IProcessRunner _processRunner;
  final IBettercapApiClientFactory _apiClientFactory;
  final BettercapEventChannelFactory _eventChannelFactory;
  final ICapletStore _capletStore;
  final IPortAllocator _portAllocator;
  final INetworkInterfacesSource _interfacesSource;
  final IAppShutdownCoordinator _shutdownCoordinator;
  final IBettercapEventExporter _eventExporter;
  final IBettercapRunRecorder? _runRecorder;
  final IBettercapPlanRunner Function(IBettercapApiClient api)?
  _planRunnerFactory;
  final String _exportDirectory;

  /// Interfaz cuyo power-save se apagó para este plan, para restaurarlo.
  String? _powerSaveInterface;

  final Random _random;
  final BettercapClock _clock;
  final BettercapDelay _delay;
  final BettercapTimerFactory _timerFactory;
  final Duration _readinessTimeout;
  final Duration _readinessInterval;
  final Duration _exitTimeout;
  final Duration _discoveryThrottle;
  final Duration _orphanWait;

  final StreamController<BettercapEvent> _eventsController =
      StreamController<BettercapEvent>.broadcast();
  final StreamController<BettercapEngineNotice> _noticesController =
      StreamController<BettercapEngineNotice>.broadcast();

  final ListQueue<BettercapEvent> _eventRing = ListQueue<BettercapEvent>();
  final Set<String> _dedupeKeys = <String>{};
  final ListQueue<String> _stdoutBuffer = ListQueue<String>();
  final ListQueue<String> _stderrBuffer = ListQueue<String>();

  BettercapEngine? _engine;
  IProcessHandle? _handle;
  IBettercapApiClient? _apiClient;
  IBettercapEventChannel? _eventChannel;
  StreamSubscription<String>? _channelSubscription;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  ShutdownCallback? _shutdownCallback;
  IBettercapPlanRunner? _planRunner;
  BettercapStopReport? _lastStopReport;

  int _port = 0;
  String _username = '';
  String _password = '';
  int _sequence = 0;
  bool _starting = false;
  bool _stoppingEngine = false;
  bool _processExitHandled = false;
  bool _eventsConnected = false;
  bool _pendingGap = false;
  int _wsFailures = 0;
  BettercapTimer? _wsRetryTimer;
  BettercapTimer? _pollTimer;
  DateTime? _lastDiscoveryAt;
  Completer<void>? _discoveryCancellation;

  @override
  BettercapEngine? get engine => _engine;

  @override
  Stream<BettercapEvent> get events => _eventsController.stream;

  /// Avisos de ciclo de vida (conexión WS, parada, pérdida del proceso).
  Stream<BettercapEngineNotice> get notices => _noticesController.stream;

  @override
  Future<Result<BettercapEngine>> start(StartBettercapEngineQuery query) async {
    final current = _engine;
    if (current != null && _handle != null) return Success(current);
    if (_starting || _stoppingEngine) {
      return const Failure<BettercapEngine>(
        InvalidOperation('engine_starting'),
      );
    }

    _starting = true;
    IProcessHandle? handle;
    IBettercapApiClient? api;
    BettercapCaplet? caplet;
    try {
      final preflight = await _preflight(query.interfaceName);
      if (preflight is Failure<_Preflight>) {
        return Failure<BettercapEngine>(preflight.error);
      }
      final info = (preflight as Success<_Preflight>).value;

      final port = await _portAllocator.allocate();
      final username = 'dd_${_hex(8)}';
      final password = _hex(48);
      caplet = await _capletStore.write(
        _capletContent(port, username, password),
      );

      handle = await _processRunner.start('bettercap', [
        '-no-colors',
        '-no-history',
        '-iface',
        info.interface.name,
        '-caplet',
        caplet.path,
      ]);
      api = _apiClientFactory.create(
        port: port,
        username: username,
        password: password,
      );
      _listenProcess(handle);

      final readinessError = await _waitForReadiness(api);
      if (readinessError != null) {
        await _disposeStartup(handle, api);
        return Failure<BettercapEngine>(
          CouldNotExecute('engine_start_timeout', details: readinessError),
        );
      }

      final interfaceBody = await _getMap(api, 'interface');
      final gatewayBody = await _getMap(api, 'gateway');
      final startedAt = _clock();
      _resetBuffers();

      _handle = handle;
      _apiClient = api;
      _port = port;
      _username = username;
      _password = password;
      _processExitHandled = false;

      final engine = BettercapEngine(
        sessionId: startedAt.microsecondsSinceEpoch.toString(),
        interfaceName: _text(interfaceBody?['name']) ?? info.interface.name,
        ipv4: _ipv4(interfaceBody?['ipv4']) ?? info.interface.ipv4,
        prefix: (_prefix(interfaceBody) ?? info.interface.prefixLength)
            .toString(),
        mac: _text(interfaceBody?['mac']) ?? info.interface.mac,
        gatewayIpv4: _ipv4(gatewayBody?['ipv4']) ?? _ipv4(gatewayBody?['ip']),
        gatewayMac: _text(gatewayBody?['mac']),
        version: info.version,
        startedAt: startedAt,
        events: _eventsController.stream,
        notices: _noticesController.stream,
      );
      _engine = engine;

      _watchExit(handle);
      Future<void> callback() async {
        await stop(
          const StopBettercapEngineQuery(reason: BettercapStopReason.appExit),
        );
      }

      _shutdownCallback = callback;
      _shutdownCoordinator.register(callback);

      await _openEventChannel(port, username, password);
      return Success(engine);
    } catch (error) {
      if (handle != null) await _disposeStartup(handle, api);
      return Failure<BettercapEngine>(
        CouldNotExecute('engine_start_failed', details: '$error'),
      );
    } finally {
      _starting = false;
      await caplet?.delete();
    }
  }

  @override
  Future<Result<BettercapStopReport>> stop(
    StopBettercapEngineQuery query,
  ) async {
    if (_stoppingEngine) {
      return Success(
        _lastStopReport ?? BettercapStopReport(reason: query.reason),
      );
    }
    if (_engine == null && _handle == null) {
      return Success(
        _lastStopReport ?? BettercapStopReport(reason: query.reason),
      );
    }

    _stoppingEngine = true;
    final failures = <String>[];
    String? runId;
    try {
      _stopEventPipeline();
      final runner = _planRunner;
      if (runner != null && runner.activePlan != null) {
        final planStop = await runner.stop(query.reason);
        planStop.fold(
          onSuccess: (report) {
            runId = report.runId;
            failures.addAll(report.failures);
          },
          onFailure: (error) => failures.add(error.code),
        );
      }

      final api = _apiClient;
      if (api != null) {
        for (final command in _engineStopCommands) {
          final failure = await _postCommandIgnoring(api, command);
          if (failure != null) failures.add(failure);
        }
      }

      var exitCode = 0;
      final handle = _handle;
      if (handle != null) {
        handle.interrupt();
        exitCode = await _awaitExit(handle);
      }

      final report = BettercapStopReport(
        reason: query.reason,
        restored: failures.isEmpty,
        failures: List.unmodifiable(failures),
        runId: runId,
      );
      _lastStopReport = report;
      _emitNotice(BettercapProcessExited(exitCode));
      return Success(report);
    } catch (error) {
      final report = BettercapStopReport(
        reason: query.reason,
        restored: false,
        failures: <String>['unexpected: $error'],
        runId: runId,
      );
      _lastStopReport = report;
      return Success(report);
    } finally {
      await _releaseResources();
      _stoppingEngine = false;
    }
  }

  @override
  Future<Result<List<BettercapHost>>> readHosts(
    ReadBettercapHostsQuery query,
  ) async {
    final api = _apiClient;
    if (api == null) {
      return const Failure<List<BettercapHost>>(
        InvalidOperation('engine_not_ready'),
      );
    }
    var result = await api.get('lan');
    var body = result is BettercapApiOk ? result.body : null;
    if (body == null) {
      result = await api.get('session');
      body = result is BettercapApiOk ? result.body : null;
    }
    if (body == null) {
      return Failure<List<BettercapHost>>(
        _apiError(result, 'hosts_unavailable'),
      );
    }
    return Success(_parseHosts(body));
  }

  @override
  Future<Result<List<BettercapModuleState>>> readModules(
    ReadBettercapModulesQuery query,
  ) async {
    final api = _apiClient;
    if (api == null) {
      return const Failure<List<BettercapModuleState>>(
        InvalidOperation('engine_not_ready'),
      );
    }
    final result = await api.get('modules');
    if (result is! BettercapApiOk) {
      return Failure<List<BettercapModuleState>>(
        _apiError(result, 'modules_unavailable'),
      );
    }
    return Success(_parseModules(result.body));
  }

  @override
  Future<Result<void>> runCommands(RunBettercapCommandsQuery query) async {
    final api = _apiClient;
    if (api == null) {
      return const Failure<void>(InvalidOperation('engine_not_ready'));
    }

    final commands = <String>[];
    for (final command in query.commands) {
      final sanitized = BettercapCommandBuilder.sanitize(command);
      if (sanitized == null) {
        return const Failure<void>(InvalidOperation('command_rejected'));
      }
      commands.add(sanitized);
    }

    for (final command in commands) {
      final result = await api.postCommand(command);
      if (result is BettercapApiOk) {
        final body = result.body;
        if (body is Map && body['success'] == false) {
          return Failure<void>(
            CouldNotExecute('command_failed', details: command),
          );
        }
        continue;
      }
      if (result is BettercapApiError &&
          result.kind == BettercapApiErrorKind.unauthorized) {
        return const Failure<void>(CouldNotExecute('unauthorized'));
      }
      return Failure<void>(CouldNotExecute('command_failed', details: command));
    }
    return const Success<void>(null);
  }

  @override
  Future<Result<BettercapDiscoveryReport>> ensureDiscovery(
    EnsureBettercapDiscoveryQuery query,
  ) async {
    final api = _apiClient;
    if (api == null || _engine == null) {
      return const Failure<BettercapDiscoveryReport>(
        InvalidOperation('engine_not_ready'),
      );
    }

    final now = _clock();
    final previous = _lastDiscoveryAt;
    if (previous != null && now.difference(previous) < _discoveryThrottle) {
      return const Failure<BettercapDiscoveryReport>(
        InvalidOperation('discovery_throttled'),
      );
    }
    _lastDiscoveryAt = now;

    final recon = await _sendCommand(api, 'net.recon on');
    if (recon != null) {
      return Failure<BettercapDiscoveryReport>(
        CouldNotExecute('discovery_failed', details: recon),
      );
    }
    await _applyDiscoveryTuning(api);
    final probe = await _sendCommand(api, 'net.probe on');
    if (probe != null) {
      await _postCommandIgnoring(api, 'net.probe off');
      return Failure<BettercapDiscoveryReport>(
        CouldNotExecute('discovery_failed', details: probe),
      );
    }

    final cancellation = Completer<void>();
    _discoveryCancellation = cancellation;
    var cancelled = false;
    String? stopFailure;
    try {
      final seconds = query.seconds <= 0 ? 0 : query.seconds;
      if (seconds > 0) {
        final delay = _delay(Duration(seconds: seconds)).then((_) => false);
        final cancel = cancellation.future.then((_) => true);
        cancelled = await Future.any<bool>([delay, cancel]);
      }
    } finally {
      stopFailure = await _postCommandIgnoring(api, 'net.probe off');
      _discoveryCancellation = null;
    }

    if (stopFailure != null) {
      return Failure<BettercapDiscoveryReport>(
        CouldNotExecute('discovery_stop_failed', details: stopFailure),
      );
    }

    final hosts = await readHosts(const ReadBettercapHostsQuery());
    final found = hosts.valueOrNull?.length ?? 0;
    return Success(
      BettercapDiscoveryReport(found: found, cancelled: cancelled),
    );
  }

  @override
  void cancelDiscovery() {
    final cancellation = _discoveryCancellation;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
  }

  @override
  Future<Result<BettercapExecution>> startPlan(
    StartBettercapPlanQuery query,
  ) async {
    final api = _apiClient;
    if (api == null || _engine == null) {
      return const Failure<BettercapExecution>(
        InvalidOperation('engine_not_ready'),
      );
    }
    cancelDiscovery();
    if (query.plan.arp.powerSaveOff &&
        (query.plan.hasTechnique(BettercapTechnique.arpSpoof) ||
            query.plan.hasTechnique(BettercapTechnique.arpBan))) {
      await _disablePowerSave(query.plan.interfaceName);
    }
    final runner = _planRunner ??= (_planRunnerFactory ?? _createPlanRunner)(
      api,
    );
    final result = await runner.start(query.plan);
    if (result is Failure<BettercapExecution>) {
      await _restorePowerSave();
    }
    return result;
  }

  @override
  Future<Result<BettercapStopReport>> stopPlan(
    StopBettercapPlanQuery query,
  ) async {
    final runner = _planRunner;
    if (runner == null) {
      return Success(BettercapStopReport(reason: query.reason));
    }
    final result = await runner.stop(query.reason);
    await _restorePowerSave();
    if (query.reason == BettercapStopReason.timeout) {
      final report = result.valueOrNull;
      if (report != null) {
        _emitNotice(BettercapPlanAutoStopped(report.reason));
      }
    }
    return result;
  }

  /// Libera los controllers y cancela todo lo pendiente.
  Future<void> dispose() async {
    await stop(
      const StopBettercapEngineQuery(reason: BettercapStopReason.manual),
    );
    _stopEventPipeline();
    await _eventsController.close();
    await _noticesController.close();
  }

  BettercapPlanRunner _createPlanRunner(IBettercapApiClient api) {
    return BettercapPlanRunner(
      apiClient: api,
      onAutoStop: (reason) => stopPlan(StopBettercapPlanQuery(reason: reason)),
      exporter: _eventExporter,
      recorder: _runRecorder,
      exportDirectory: _exportDirectory,
      clock: _clock,
      timerFactory: _timerFactory,
    );
  }

  Future<Result<_Preflight>> _preflight(String interfaceName) async {
    final CommandResult which;
    try {
      which = await _processRunner.run('which', const ['bettercap']);
    } catch (error) {
      return Failure<_Preflight>(
        CouldNotExecute('bettercap_unavailable', details: '$error'),
      );
    }
    if (which.exitCode == 1) {
      return const Failure<_Preflight>(NotFound('bettercap_unavailable'));
    }
    if (which.exitCode != 0) {
      return Failure<_Preflight>(
        CouldNotExecute('bettercap_unavailable', details: which.stderrTrimmed),
      );
    }

    final versionResult = await _processRunner.run('bettercap', const [
      '-version',
    ]);
    final versionText = '${versionResult.stdout}\n${versionResult.stderr}';
    if (!isBettercapVersionAtLeast(
      versionText,
      BettercapConstants.minVersion,
    )) {
      return const Failure<_Preflight>(
        InvalidOperation('bettercap_version_unsupported'),
      );
    }

    final uid = await _processRunner.run('id', const ['-u']);
    if (uid.exitCode != 0 || uid.stdoutTrimmed != '0') {
      return const Failure<_Preflight>(InvalidOperation('root_required'));
    }

    final orphan = await _processRunner.run('pgrep', const ['-x', 'bettercap']);
    if (orphan.exitCode == 0) {
      await _processRunner.run('pkill', const ['-INT', '-x', 'bettercap']);
      await _delay(_orphanWait);
      final stillAlive = await _processRunner.run('pgrep', const [
        '-x',
        'bettercap',
      ]);
      if (stillAlive.exitCode == 0) {
        return const Failure<_Preflight>(InvalidOperation('engine_orphan'));
      }
    } else if (orphan.exitCode != 1) {
      return Failure<_Preflight>(
        CouldNotExecute(
          'engine_orphan_check_failed',
          details: orphan.stderrTrimmed,
        ),
      );
    }

    final interfaces = await _interfacesSource.list();
    final list = interfaces.valueOrNull;
    if (list == null) {
      return Failure<_Preflight>(
        interfaces.errorOrNull ?? const GenericError(),
      );
    }
    if (list.isEmpty) {
      return const Failure<_Preflight>(NotFound('invalid_interface'));
    }

    BettercapInterface? selected;
    for (final candidate in list) {
      if (candidate.name == interfaceName) {
        selected = candidate;
        break;
      }
    }
    if (selected == null) {
      return const Failure<_Preflight>(NotFound('invalid_interface'));
    }

    final version = parseBettercapVersion(versionText)!;
    return Success(_Preflight(version: version, interface: selected));
  }

  /// Sondea la API hasta que el motor responde.
  ///
  /// Devuelve `null` cuando está listo o el detalle del último fallo (API,
  /// stderr y cola de stdout) cuando se agota [readinessTimeout]. Se prueba
  /// `started-at` y, si esa ruta no existe en la versión instalada, la raíz
  /// `/api/session`.
  Future<String?> _waitForReadiness(IBettercapApiClient api) async {
    final intervalMs = _readinessInterval.inMilliseconds < 1
        ? 1
        : _readinessInterval.inMilliseconds;
    final timeoutMs = _readinessTimeout.inMilliseconds;
    final attempts = timeoutMs <= 0 ? 1 : (timeoutMs / intervalMs).ceil();
    String? lastApiError;

    for (var attempt = 0; attempt < attempts; attempt++) {
      final startedAt = await api.get('started-at');
      if (startedAt is BettercapApiOk) return null;
      if (startedAt is BettercapApiError) {
        lastApiError = 'started-at: ${_describeApiError(startedAt)}';
      }

      final session = await api.get('');
      if (session is BettercapApiOk) return null;
      if (session is BettercapApiError) {
        lastApiError =
            '$lastApiError; /api/session: ${_describeApiError(session)}';
      }

      if (attempt < attempts - 1) await _delay(_readinessInterval);
    }

    final stderr = _stderrBuffer.join('\n').trim();
    final stdoutTail = _stdoutBuffer.length > 4
        ? _stdoutBuffer.skip(_stdoutBuffer.length - 4).join('\n').trim()
        : _stdoutBuffer.join('\n').trim();
    final detail = <String>[
      if (lastApiError != null) 'api: $lastApiError',
      if (stderr.isNotEmpty) 'stderr: $stderr',
      if (stdoutTail.isNotEmpty) 'stdout: $stdoutTail',
    ];
    return detail.isEmpty ? 'sin respuesta de la API' : detail.join('\n');
  }

  /// Describe un fallo de API sin credenciales ni cuerpos completos.
  static String _describeApiError(BettercapApiError result) {
    final status = result.status == null ? '' : ' status=${result.status}';
    final message = result.message.isEmpty ? '' : ' ${result.message}';
    return '${result.kind.name}$status$message';
  }

  Future<Map<String, Object?>?> _getMap(
    IBettercapApiClient api,
    String path,
  ) async {
    final result = await api.get(path);
    if (result is! BettercapApiOk) return null;
    final body = result.body;
    if (body is Map) {
      return <String, Object?>{
        for (final entry in body.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }

  Future<void> _openEventChannel(
    int port,
    String username,
    String password,
  ) async {
    _eventsConnected = false;
    _pendingGap = false;
    _wsFailures = 0;
    await _connectEventChannel(port, username, password);
  }

  Future<void> _connectEventChannel(
    int port,
    String username,
    String password,
  ) async {
    final channel = _eventChannelFactory();
    _eventChannel = channel;
    var handled = false;

    void down() {
      if (handled) return;
      handled = true;
      _onChannelDown(channel);
    }

    _channelSubscription = channel.frames.listen(
      _ingestRawFrame,
      onError: (Object _) => down(),
      onDone: down,
      cancelOnError: true,
    );

    final authorization =
        'Basic ${base64Encode(utf8.encode('$username:$password'))}';
    final uri = Uri.parse('ws://127.0.0.1:$port/api/events?n=100');
    try {
      await channel.connect(
        uri,
        headers: <String, String>{'Authorization': authorization},
      );
    } catch (_) {
      down();
      return;
    }

    if (!handled && identical(_eventChannel, channel)) {
      _markEventsConnected();
    }
  }

  void _onChannelDown(IBettercapEventChannel channel) {
    if (!identical(_eventChannel, channel)) return;
    _eventChannel = null;
    unawaited(_channelSubscription?.cancel());
    _channelSubscription = null;
    unawaited(channel.close());
    if (_stoppingEngine) return;

    final wasConnected = _eventsConnected;
    _eventsConnected = false;
    _emitNotice(const BettercapEventsDisconnected());
    if (wasConnected) _pendingGap = true;
    if (_pollTimer != null) return;

    _wsFailures++;
    if (_wsFailures >= 3) {
      _startPolling();
      return;
    }

    final seconds = 1 << (_wsFailures - 1);
    _wsRetryTimer?.cancel();
    _wsRetryTimer = _timerFactory(Duration(seconds: seconds), () {
      unawaited(_reconnectEvents());
    });
  }

  Future<void> _reconnectEvents() async {
    if (_stoppingEngine || _engine == null || _port == 0) return;
    await _connectEventChannel(_port, _username, _password);
  }

  void _markEventsConnected() {
    if (_eventsConnected) return;
    _eventsConnected = true;
    _wsFailures = 0;
    _emitNotice(const BettercapEventsConnected());
    if (_pendingGap) {
      _pendingGap = false;
      _emitNotice(const BettercapEventsGap());
    }
  }

  void _startPolling() {
    if (_pollTimer != null) return;
    _emitNotice(const BettercapDegraded());
    _schedulePoll();
    unawaited(_pollEvents());
  }

  void _schedulePoll() {
    _pollTimer = _timerFactory(BettercapConstants.eventsPollInterval, () {
      if (_pollTimer == null) return;
      unawaited(_pollEvents());
      _schedulePoll();
    });
  }

  Future<void> _pollEvents() async {
    if (_stoppingEngine) return;
    final api = _apiClient;
    if (api == null) return;
    final result = await api.get('../events?n=100');
    if (result is! BettercapApiOk) return;
    final body = result.body;
    if (body is List) {
      for (final raw in body) {
        _ingest(BettercapEvent.parse(raw, _sequence++));
      }
    } else if (body is Map && body['events'] is List) {
      for (final raw in body['events'] as List) {
        _ingest(BettercapEvent.parse(raw, _sequence++));
      }
    }
  }

  void _ingestRawFrame(String raw) {
    _markEventsConnected();
    _ingest(BettercapEvent.parse(raw, _sequence++));
  }

  void _ingest(BettercapEvent event) {
    final key =
        '${event.tag}|${event.time?.toIso8601String() ?? ''}|${event.rawJson}';
    if (!_dedupeKeys.add(key)) return;
    while (_dedupeKeys.length > BettercapConstants.eventsDedupWindow) {
      _dedupeKeys.remove(_dedupeKeys.first);
    }

    _eventRing.addLast(event);
    while (_eventRing.length > BettercapConstants.eventsCapacity) {
      _eventRing.removeFirst();
    }

    if (!_eventsController.isClosed) _eventsController.add(event);
    _planRunner?.addEvent(event);
  }

  void _listenProcess(IProcessHandle handle) {
    _stdoutSubscription = handle.stdoutLines.listen(
      (line) => _pushLine(_stdoutBuffer, line),
    );
    _stderrSubscription = handle.stderrLines.listen(
      (line) => _pushLine(_stderrBuffer, line),
    );
  }

  void _watchExit(IProcessHandle handle) {
    unawaited(
      handle.exitCode.then((code) {
        if (_processExitHandled) return;
        if (!identical(_handle, handle)) return;
        if (_stoppingEngine) return;
        _processExitHandled = true;
        _emitNotice(BettercapProcessExited(code));
        unawaited(_onEngineLost());
      }),
    );
  }

  Future<void> _onEngineLost() async {
    if (_stoppingEngine) return;
    _stoppingEngine = true;
    try {
      _stopEventPipeline();
      final runner = _planRunner;
      if (runner != null && runner.activePlan != null) {
        await runner.stop(BettercapStopReason.engineLost);
      }
    } finally {
      await _releaseResources();
      _stoppingEngine = false;
    }
  }

  /// Apaga el power-save Wi-Fi sólo si estaba encendido; best-effort.
  Future<void> _disablePowerSave(String interfaceName) async {
    if (_powerSaveInterface != null) return;
    try {
      final current = await _processRunner.run('iw', [
        'dev',
        interfaceName,
        'get',
        'power_save',
      ]);
      if (!current.isSuccess) return;
      if (!current.stdout.toLowerCase().contains('on')) return;
      final result = await _processRunner.run('iw', [
        'dev',
        interfaceName,
        'set',
        'power_save',
        'off',
      ]);
      if (result.isSuccess) _powerSaveInterface = interfaceName;
    } catch (_) {
      // El driver o `iw` pueden no soportarlo: el ataque sigue igual.
    }
  }

  /// Restaura el power-save Wi-Fi si este plan lo apagó.
  Future<void> _restorePowerSave() async {
    final interfaceName = _powerSaveInterface;
    if (interfaceName == null) return;
    _powerSaveInterface = null;
    try {
      await _processRunner.run('iw', [
        'dev',
        interfaceName,
        'set',
        'power_save',
        'on',
      ]);
    } catch (_) {
      // Sin `iw` o sin permisos: no hay nada más que hacer.
    }
  }

  Future<void> _releaseResources() async {
    await _restorePowerSave();
    _stopEventPipeline();
    final callback = _shutdownCallback;
    if (callback != null) {
      _shutdownCoordinator.unregister(callback);
      _shutdownCallback = null;
    }

    await _stdoutSubscription?.cancel();
    _stdoutSubscription = null;
    await _stderrSubscription?.cancel();
    _stderrSubscription = null;

    final api = _apiClient;
    _apiClient = null;
    if (api != null) await api.close();

    _engine = null;
    _handle = null;
    _planRunner = null;
    _port = 0;
    _username = '';
    _password = '';
  }

  void _stopEventPipeline() {
    _wsRetryTimer?.cancel();
    _wsRetryTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_channelSubscription?.cancel());
    _channelSubscription = null;
    final channel = _eventChannel;
    _eventChannel = null;
    if (channel != null) unawaited(channel.close());
    _eventsConnected = false;
    _pendingGap = false;
    _wsFailures = 0;
  }

  Future<void> _disposeStartup(
    IProcessHandle handle,
    IBettercapApiClient? api,
  ) async {
    handle.interrupt();
    await _awaitExit(handle);
    if (api != null) await api.close();
    await _stdoutSubscription?.cancel();
    _stdoutSubscription = null;
    await _stderrSubscription?.cancel();
    _stderrSubscription = null;
  }

  Future<int> _awaitExit(IProcessHandle handle) async {
    try {
      return await handle.exitCode.timeout(_exitTimeout);
    } on TimeoutException {
      handle.kill();
      try {
        return await handle.exitCode.timeout(const Duration(seconds: 1));
      } on TimeoutException {
        return -1;
      }
    }
  }

  Future<String?> _sendCommand(IBettercapApiClient api, String command) async {
    final sanitized = BettercapCommandBuilder.sanitize(command);
    if (sanitized == null) return 'command_rejected';

    final result = await api.postCommand(sanitized);
    if (result is BettercapApiOk) {
      final body = result.body;
      if (body is Map && body['success'] == false) {
        final message = _text(body['msg']) ?? '';
        if (_isAlreadyRunning(message)) return null;
        return message.isEmpty ? 'command_failed' : message;
      }
      return null;
    }
    if (result is BettercapApiError) {
      if (result.kind == BettercapApiErrorKind.unauthorized) {
        return 'unauthorized';
      }
      if (result.kind == BettercapApiErrorKind.badRequest &&
          _isAlreadyRunning(result.message)) {
        return null;
      }
      return result.message.isEmpty ? result.kind.name : result.message;
    }
    return 'command_failed';
  }

  /// Activa las sondas opcionales de `net.probe` sin afectar al resultado.
  ///
  /// Es best-effort: versiones de Bettercap sin alguna de las opciones pueden
  /// rechazarla y el descubrimiento debe continuar igualmente.
  Future<void> _applyDiscoveryTuning(IBettercapApiClient api) async {
    for (final command in BettercapCommandBuilder.discoveryTuning()) {
      try {
        await _sendCommand(api, command);
      } catch (_) {
        // Se descarta el fallo: la sonda es opcional.
        continue;
      }
    }
  }

  Future<String?> _postCommandIgnoring(
    IBettercapApiClient api,
    String command,
  ) async {
    final error = await _sendCommand(api, command);
    if (error == null || _isNotRunning(error)) return null;
    return '$command: $error';
  }

  static bool _isAlreadyRunning(String message) {
    final text = message.toLowerCase();
    return text.contains('already running') ||
        text.contains('already started') ||
        text.contains('ya está en ejecución');
  }

  static bool _isNotRunning(String message) {
    final text = message.toLowerCase();
    return text.contains('not running') ||
        text.contains('not active') ||
        text.contains('not started') ||
        text.contains('no está en ejecución');
  }

  AppError _apiError(BettercapApiResult result, String fallback) {
    if (result is BettercapApiError) {
      if (result.kind == BettercapApiErrorKind.unauthorized) {
        return const CouldNotExecute('unauthorized');
      }
      return CouldNotExecute(
        fallback,
        details: result.message.isEmpty ? result.kind.name : result.message,
      );
    }
    return CouldNotExecute(fallback);
  }

  List<BettercapHost> _parseHosts(Object? body) {
    final result = <String, BettercapHost>{};
    for (final raw in _hostEntries(body)) {
      final host = BettercapHost.fromJson(raw);
      if (host == null) continue;
      result[host.mac] = host;
      if (result.length >= BettercapConstants.maxHosts) break;
    }
    return BettercapHost.sorted(result.values);
  }

  Iterable<Object?> _hostEntries(Object? body) sync* {
    if (body is List) {
      yield* body;
      return;
    }
    if (body is! Map) return;

    final raw = body['hosts'] ?? body['endpoints'] ?? body['lan'];
    if (raw is List) {
      yield* raw;
      return;
    }
    if (raw is Map) {
      yield* raw.values;
      return;
    }
    if (body.isNotEmpty && body.values.every((value) => value is Map)) {
      yield* body.values;
    }
  }

  List<BettercapModuleState> _parseModules(Object? body) {
    final modules = <String, BettercapModuleState>{};

    void add(String name, Object? raw) {
      var running = false;
      if (raw is bool) {
        running = raw;
      } else if (raw is Map) {
        running = raw['running'] == true;
      }
      modules[name] = BettercapModuleState(name: name, running: running);
    }

    if (body is List) {
      for (final raw in body) {
        if (raw is! Map) continue;
        final name = _text(raw['name']);
        if (name != null) add(name, raw);
      }
    } else if (body is Map) {
      final rawModules = body['modules'];
      if (rawModules is Map) {
        for (final entry in rawModules.entries) {
          add(entry.key.toString(), entry.value);
        }
      } else {
        for (final entry in body.entries) {
          if (entry.value is Map || entry.value is bool) {
            add(entry.key.toString(), entry.value);
          }
        }
      }
    }

    final result = modules.values.toList(growable: false);
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  void _resetBuffers() {
    _eventRing.clear();
    _dedupeKeys.clear();
    _stdoutBuffer.clear();
    _stderrBuffer.clear();
    _sequence = 0;
    _eventsConnected = false;
    _pendingGap = false;
    _wsFailures = 0;
  }

  void _pushLine(ListQueue<String> buffer, String line) {
    buffer.addLast(line);
    while (buffer.length > BettercapConstants.processLines) {
      buffer.removeFirst();
    }
  }

  void _emitNotice(BettercapEngineNotice notice) {
    if (!_noticesController.isClosed) _noticesController.add(notice);
  }

  String _hex(int length) {
    final buffer = StringBuffer();
    for (var index = 0; index < length; index++) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  String _capletContent(int port, String username, String password) {
    return [
      'set api.rest.address 127.0.0.1',
      'set api.rest.port $port',
      'set api.rest.username $username',
      'set api.rest.password $password',
      'set api.rest.websocket true',
      'set api.rest.alloworigin http://127.0.0.1',
      'api.rest on',
      '',
    ].join('\n');
  }

  static String? _text(Object? raw) {
    final value = raw?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  static String? _ipv4(Object? raw) {
    final text = _text(raw);
    if (text == null) return null;
    final slash = text.indexOf('/');
    return slash < 0 ? text : text.substring(0, slash);
  }

  static int? _prefix(Map<String, Object?>? body) {
    if (body == null) return null;
    final rawPrefix = body['prefix'] ?? body['prefixLength'];
    if (rawPrefix is num) return rawPrefix.toInt();
    final ipv4 = _text(body['ipv4']);
    if (ipv4 != null && ipv4.contains('/')) {
      final parsed = int.tryParse(ipv4.split('/').last);
      if (parsed != null) return parsed;
    }
    final netmask = _text(body['netmask']);
    if (netmask == null) return null;
    final octets = netmask.split('.');
    if (octets.length != 4) return null;
    var bits = 0;
    for (final octet in octets) {
      final value = int.tryParse(octet);
      if (value == null) return null;
      bits += value.toRadixString(2).split('1').length - 1;
    }
    return bits;
  }
}

const List<String> _engineStopCommands = [
  'https.proxy off',
  'http.proxy off',
  'dns.spoof off',
  'net.sniff off',
  'arp.spoof off',
  'net.probe off',
  'net.recon off',
];

/// Datos resueltos por el preflight.
final class _Preflight {
  const _Preflight({required this.version, required this.interface});

  final String version;
  final BettercapInterface interface;
}
