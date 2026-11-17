import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/infrastructure/app_bootstrap.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_restore_result.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/query/enable_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/query/restore_monitor_mode_query.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_output.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

import '../core/logging/logging_test_helpers.dart';
import '../modules/settings/settings_test_helpers.dart';

/// Daemon fake that keeps the boot on the in-process control server.
final class _InactiveDaemon implements IRemoteAccessDaemon {
  @override
  Future<bool> isInstalled() async => false;

  @override
  Future<bool> isActive() async => false;

  @override
  Future<Result<void>> restart() async => const Success<void>(null);

  @override
  Future<bool> isPortListening(int port) async => false;
}

/// Service fake that records the start calls instead of binding a socket.
final class _RecordingDebugHttpService implements IDebugHttpService {
  final List<StartDebugHttpInput> starts = <StartDebugHttpInput>[];

  @override
  Future<StartDebugHttpOutput> start(StartDebugHttpInput input) async {
    starts.add(input);
    return StartDebugHttpSuccess(host: input.host, port: input.port);
  }

  @override
  Future<void> stop() async {}
}

/// Control server fake that records starts instead of binding a socket.
final class _RecordingControlServer implements IControlServer {
  _RecordingControlServer({
    this.output = const StartControlServerSuccess(8765),
  });

  StartControlServerOutput output;
  int starts = 0;
  bool _running = false;

  @override
  Future<StartControlServerOutput> start() async {
    starts++;
    _running = output is StartControlServerSuccess;
    return output;
  }

  @override
  Future<void> stop() async => _running = false;

  @override
  bool get isRunning => _running;

  @override
  int? get port => switch (output) {
    StartControlServerSuccess(:final port) => port,
    StartControlServerFailed() => null,
  };
}

/// Remote runtime fake that records the status reads and applies.
final class _RecordingRemoteRuntime implements IRemoteAccessRuntime {
  _RecordingRemoteRuntime({
    this.statusOutput = const RemoteApiStatusSuccess(RemoteApiStatus()),
  });

  RemoteApiStatusOutput statusOutput;
  RemoteApiStatusOutput applyOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  int statusCalls = 0;
  final List<RemoteAccessConfig> applied = <RemoteAccessConfig>[];

  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async {
    statusCalls++;
    return statusOutput;
  }

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async {
    applied.add(input.config);
    return applyOutput;
  }

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async =>
      statusOutput;
}

/// Monitor-mode fake: records recovery calls and can hold them open so the
/// test proves the boot does not await the wireless recovery.
final class _RecordingMonitorModeManager implements IMonitorModeManager {
  _RecordingMonitorModeManager({
    this.recovery = const Success<MonitorRestoreResult?>(null),
    this.gate,
  });

  Result<MonitorRestoreResult?> recovery;
  final Completer<void>? gate;
  int recoveries = 0;

  @override
  Future<Result<MonitorRestoreResult?>> recoverStaleLease() async {
    recoveries++;
    await gate?.future;
    return recovery;
  }

  @override
  Future<Result<void>> clearLease() async => const Success<void>(null);

  @override
  Future<Result<MonitorModeLease?>> loadLease() async =>
      const Success<MonitorModeLease?>(null);

  @override
  Future<Result<MonitorModeLease>> enable(EnableMonitorModeQuery query) =>
      throw UnimplementedError();

  @override
  Future<Result<MonitorRestoreResult>> restore(RestoreMonitorModeQuery query) =>
      throw UnimplementedError();
}

void main() {
  setUp(IoCManager.reset);
  tearDown(IoCManager.reset);

  test('runs storage, DI and launch in order and logs readiness', () async {
    final logger = RecordingLogger();
    final steps = <String>[];
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async => steps.add('storage'),
      registerDependencies: (_) => steps.add('di'),
      launch: () => steps.add('launch'),
      startDebugHttp: () async {},
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();

    expect(steps, ['storage', 'di', 'launch']);
    expect(logger.events('app.start'), hasLength(1));
    expect(logger.events('app.ready'), hasLength(1));
  });

  test('logs fatal failure, flushes and rethrows', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async => throw StateError('sin disco'),
      registerDependencies: (_) {},
      launch: () {},
      startRemoteApi: () async {},
    );

    await expectLater(bootstrap.run(), throwsA(isA<StateError>()));

    final fatal = logger.events('app.start_failed').single;
    expect(fatal.level.name, 'fatal');
    expect(fatal.message, contains('No se pudo arrancar'));
    expect(fatal.data['error'], contains('sin disco'));
    expect(logger.flushCalls, 1);
  });

  test('starts the debug server once, after launch', () async {
    final logger = RecordingLogger();
    final steps = <String>[];
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async => steps.add('storage'),
      registerDependencies: (_) => steps.add('di'),
      launch: () => steps.add('launch'),
      startDebugHttp: () async => steps.add('debug'),
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(steps, ['storage', 'di', 'launch', 'debug']);
    expect(logger.events('app.ready'), hasLength(1));
  });

  test('swallows debug server failures and logs them', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async => throw StateError('sin permisos'),
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('debug_http.bootstrap_failed').single;
    expect(failure.level.name, 'error');
    expect(failure.data['error'], contains('sin permisos'));
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('app.start_failed'), isEmpty);
  });

  test('does not wait for the debug server to finish starting', () async {
    final logger = RecordingLogger();
    final gate = Completer<void>();
    var called = false;
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () {
        called = true;
        return gate.future;
      },
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();

    expect(called, isTrue);
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('debug_http.bootstrap_failed'), isEmpty);

    gate.complete();
    await pumpEventQueue();
  });

  test(
    'default start resolves the service and uses the settings port',
    () async {
      final logger = RecordingLogger();
      final injector = Injector();
      final service = _RecordingDebugHttpService();
      IoCManager.registerDependencies(injector: injector, logger: logger);
      injector.registerSingleton<IDebugHttpService>(service);
      final bootstrap = AppBootstrap(
        logger: logger,
        settings: const AppSettings(
          debugHttpEnabled: true,
          debugHttpPort: 9090,
        ),
        initializeStorage: () async {},
        // Keep the fake registered: do not let the default DI overwrite it.
        registerDependencies: (_) {},
        launch: () {},
        startControlServer: () async {},
        startRemoteApi: () async {},
        recoverMonitorLease: () async {},
      );

      await bootstrap.run();
      await pumpEventQueue();

      final input = service.starts.single;
      expect(input.host, '0.0.0.0');
      expect(input.port, 9090);
      expect(logger.events('debug_http.disabled'), isEmpty);
      expect(logger.events('debug_http.bootstrap_failed'), isEmpty);
    },
  );

  test('does not start the debug server when settings disable it', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final service = _RecordingDebugHttpService();
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IDebugHttpService>(service);
    final bootstrap = AppBootstrap(
      logger: logger,
      settings: const AppSettings(debugHttpEnabled: false),
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startControlServer: () async {},
      startRemoteApi: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(service.starts, isEmpty);
    final disabled = logger.events('debug_http.disabled').single;
    expect(disabled.level.name, 'info');
    expect(logger.events('debug_http.bootstrap_failed'), isEmpty);
  });

  test(
    'default DI receives the provided log feed and settings store',
    () async {
      final logger = RecordingLogger();
      final feed = InMemoryLogSink();
      final store = FakeSettingsStore(<String, Object?>{'logLevel': 'debug'});
      final bootstrap = AppBootstrap(
        logger: logger,
        logFeed: feed,
        settingsStore: store,
        initializeStorage: () async {},
        launch: () {},
        startDebugHttp: () async {},
        startControlServer: () async {},
        startRemoteApi: () async {},
        recoverMonitorLease: () async {},
      );

      await bootstrap.run();

      expect(IoCManager.get<ILogFeed>(), same(feed));
      expect(IoCManager.get<ISettingsStore>(), same(store));
    },
  );

  test('logs the effective settings at startup', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      settings: const AppSettings(
        logDirectory: '/tmp/dry_devil_logs',
        logLevel: AppLogLevel.debug,
        debugHttpEnabled: true,
        debugHttpPort: 9090,
      ),
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();

    final entry = logger.events('app.settings').single;
    expect(entry.level.name, 'info');
    expect(entry.data, <String, Object?>{
      'logDirectory': '/tmp/dry_devil_logs',
      'logLevel': 'debug',
      'debugHttpEnabled': true,
      'debugHttpPort': 9090,
    });
    expect(logger.entries.first.event, 'app.start');
    expect(logger.entries[1].event, 'app.settings');
  });

  test('logs the default log directory when settings have none', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();

    final entry = logger.events('app.settings').single;
    expect(entry.data['logDirectory'], AppConstants.defaultLogDirectory);
    expect(entry.data['logLevel'], 'info');
    expect(entry.data['debugHttpEnabled'], isFalse);
    expect(entry.data['debugHttpPort'], AppSettings.defaultDebugHttpPort);
  });

  test('starts the control server once, after launch', () async {
    final logger = RecordingLogger();
    final steps = <String>[];
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async => steps.add('storage'),
      registerDependencies: (_) => steps.add('di'),
      launch: () => steps.add('launch'),
      startDebugHttp: () async {},
      startControlServer: () async => steps.add('control'),
      startRemoteApi: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(steps, ['storage', 'di', 'launch', 'control']);
    expect(logger.events('app.ready'), hasLength(1));
  });

  test('swallows control server failures and logs them', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async => throw StateError('sin puerto'),
      startRemoteApi: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('control_api.bootstrap_failed').single;
    expect(failure.level.name, 'error');
    expect(failure.data['error'], contains('sin puerto'));
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('app.start_failed'), isEmpty);
  });

  test('does not wait for the control server to finish starting', () async {
    final logger = RecordingLogger();
    final gate = Completer<void>();
    var called = false;
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () {
        called = true;
        return gate.future;
      },
      startRemoteApi: () async {},
    );

    await bootstrap.run();

    expect(called, isTrue);
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('control_api.bootstrap_failed'), isEmpty);

    gate.complete();
    await pumpEventQueue();
  });

  test('default control start resolves the service and starts it', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final server = _RecordingControlServer();
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IControlServer>(server);
    injector.registerSingleton<IRemoteAccessDaemon>(_InactiveDaemon());
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startRemoteApi: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(server.starts, 1);
    expect(server.isRunning, isTrue);
    expect(logger.events('control_api.start_failed'), isEmpty);
  });

  test('default control start logs a failed bind', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final server = _RecordingControlServer(
      output: const StartControlServerFailed(
        CouldNotExecute('control_bind_failed'),
      ),
    );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IControlServer>(server);
    injector.registerSingleton<IRemoteAccessDaemon>(_InactiveDaemon());
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startRemoteApi: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(server.starts, 1);
    expect(server.isRunning, isFalse);
    final failure = logger.events('control_api.start_failed').single;
    expect(failure.level.name, 'error');
    expect(failure.data['error'], 'control_bind_failed');
    expect(logger.events('control_api.bootstrap_failed'), isEmpty);
  });

  test('starts the remote API once, after the control server', () async {
    final logger = RecordingLogger();
    final steps = <String>[];
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async => steps.add('storage'),
      registerDependencies: (_) => steps.add('di'),
      launch: () => steps.add('launch'),
      startDebugHttp: () async => steps.add('debug'),
      startControlServer: () async => steps.add('control'),
      startRemoteApi: () async => steps.add('remote'),
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(steps, ['storage', 'di', 'launch', 'debug', 'control', 'remote']);
    expect(logger.events('app.ready'), hasLength(1));
  });

  test('swallows remote API failures and logs them', () async {
    final logger = RecordingLogger();
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      startRemoteApi: () async => throw StateError('sin red'),
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('control_api.remote_start_failed').single;
    expect(failure.level.name, 'error');
    expect(failure.data['error'], contains('sin red'));
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('app.start_failed'), isEmpty);
  });

  test('default remote start applies an enabled configuration', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    const config = RemoteAccessConfig(enabled: true, token: 'token');
    final runtime = _RecordingRemoteRuntime(
      statusOutput: const RemoteApiStatusSuccess(
        RemoteApiStatus(config: config),
      ),
    );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(runtime.statusCalls, 1);
    expect(runtime.applied.single, config);
    expect(logger.events('control_api.remote_start_failed'), isEmpty);
  });

  test('default remote start skips an already running listener', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    const config = RemoteAccessConfig(enabled: true, token: 'token');
    final runtime = _RecordingRemoteRuntime(
      statusOutput: const RemoteApiStatusSuccess(
        RemoteApiStatus(running: true, config: config),
      ),
    );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(runtime.statusCalls, 1);
    expect(runtime.applied, isEmpty);
    expect(logger.events('control_api.remote_start_failed'), isEmpty);
  });

  test('default remote start ignores a disabled configuration', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final runtime = _RecordingRemoteRuntime();
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    expect(runtime.statusCalls, 1);
    expect(runtime.applied, isEmpty);
    expect(logger.events('control_api.remote_start_failed'), isEmpty);
  });

  test('default remote start logs a failed status read', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final runtime = _RecordingRemoteRuntime(
      statusOutput: const RemoteApiStatusFailed(
        CouldNotExecute('remote_access_read_failed'),
      ),
    );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('control_api.remote_start_failed').single;
    expect(failure.data['error'], 'remote_access_read_failed');
    expect(runtime.applied, isEmpty);
  });

  test('default remote start logs a failed apply', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    const config = RemoteAccessConfig(enabled: true, token: 'token');
    final runtime =
        _RecordingRemoteRuntime(
            statusOutput: const RemoteApiStatusSuccess(
              RemoteApiStatus(config: config),
            ),
          )
          ..applyOutput = const RemoteApiStatusFailed(
            CouldNotExecute('control_http_start_failed'),
          );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      recoverMonitorLease: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('control_api.remote_start_failed').single;
    expect(failure.data['error'], 'control_http_start_failed');
    expect(runtime.applied.single, config);
  });

  test(
    'recovers a stale monitor lease after DI without blocking the boot',
    () async {
      final logger = RecordingLogger();
      final injector = Injector();
      final gate = Completer<void>();
      final manager = _RecordingMonitorModeManager(gate: gate);
      IoCManager.registerDependencies(injector: injector, logger: logger);
      injector.registerSingleton<IMonitorModeManager>(manager);
      final bootstrap = AppBootstrap(
        logger: logger,
        initializeStorage: () async {},
        registerDependencies: (_) {},
        launch: () {},
        startDebugHttp: () async {},
        startControlServer: () async {},
        startRemoteApi: () async {},
      );

      // The recovery is still awaiting its gate: the boot already finished.
      await bootstrap.run();

      expect(manager.recoveries, 1);
      expect(logger.events('app.ready'), hasLength(1));
      expect(logger.events('dos.monitor_recover_failed'), isEmpty);

      gate.complete();
      await pumpEventQueue();
    },
  );

  test('logs a failed monitor lease recovery and keeps booting', () async {
    final logger = RecordingLogger();
    final injector = Injector();
    final manager = _RecordingMonitorModeManager(
      recovery: const Failure<MonitorRestoreResult?>(
        CouldNotExecute('monitor_mode_restore_failed'),
      ),
    );
    IoCManager.registerDependencies(injector: injector, logger: logger);
    injector.registerSingleton<IMonitorModeManager>(manager);
    final bootstrap = AppBootstrap(
      logger: logger,
      initializeStorage: () async {},
      registerDependencies: (_) {},
      launch: () {},
      startDebugHttp: () async {},
      startControlServer: () async {},
      startRemoteApi: () async {},
    );

    await bootstrap.run();
    await pumpEventQueue();

    final failure = logger.events('dos.monitor_recover_failed').single;
    expect(failure.level.name, 'warning');
    expect(failure.data['errorCode'], 'monitor_mode_restore_failed');
    expect(logger.events('app.ready'), hasLength(1));
    expect(logger.events('app.start_failed'), isEmpty);
  });
}
