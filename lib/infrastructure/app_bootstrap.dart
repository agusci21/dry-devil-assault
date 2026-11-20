import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/infrastructure/trusted_devices_composition.dart';
import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Boot sequence shared by the real entry point and tests.
///
/// Keeping it outside `main()` makes both the success and failure paths
/// coverable without re-running the Flutter binding or the widget tree.
final class AppBootstrap {
  AppBootstrap({
    required IAppLogger logger,
    ILogFeed? logFeed,
    AppSettings settings = AppSettings.defaults,
    ISettingsStore? settingsStore,
    Future<void> Function()? initializeStorage,
    void Function(IAppLogger logger)? registerDependencies,
    void Function()? launch,
    Future<void> Function()? startDebugHttp,
    Future<void> Function()? startControlServer,
    Future<void> Function()? startRemoteApi,
    Future<void> Function()? recoverMonitorLease,
  }) : _logger = logger,
       _logFeed = logFeed,
       _settings = settings,
       _settingsStore = settingsStore,
       _initializeStorage = initializeStorage ?? HiveBootstrap.initForApp,
       _launch = launch ?? (() => runApp(const DryDevilApp())) {
    _registerDependencies = registerDependencies == null
        ? _defaultRegisterDependencies
        : (logger) async {
            registerDependencies(logger);
          };
    _startDebugHttp = startDebugHttp ?? _defaultStartDebugHttp;
    _startControlServer = startControlServer ?? _defaultStartControlServer;
    _startRemoteApi = startRemoteApi ?? _defaultStartRemoteApi;
    _recoverMonitorLease = recoverMonitorLease ?? _defaultRecoverMonitorLease;
  }

  final IAppLogger _logger;
  final ILogFeed? _logFeed;
  final AppSettings _settings;
  final ISettingsStore? _settingsStore;
  final Future<void> Function() _initializeStorage;
  late final Future<void> Function(IAppLogger logger) _registerDependencies;
  final void Function() _launch;
  late final Future<void> Function() _startDebugHttp;
  late final Future<void> Function() _startControlServer;
  late final Future<void> Function() _startRemoteApi;
  late final Future<void> Function() _recoverMonitorLease;

  Future<void> run() async {
    _logger.info(
      'app.start',
      'Iniciando Dry Devil.',
      data: <String, Object?>{'version': '0.1.2'},
    );
    _logger.info(
      'app.settings',
      'Ajustes cargados para el arranque.',
      data: <String, Object?>{
        'logDirectory':
            _settings.logDirectory ?? AppConstants.defaultLogDirectory,
        'logLevel': _settings.logLevel.name,
        'debugHttpEnabled': _settings.debugHttpEnabled,
        'debugHttpPort': _settings.debugHttpPort,
      },
    );
    try {
      await _initializeStorage();
      await _registerDependencies(_logger);
      // A monitor lease left by a crashed run is restored best-effort before
      // any DoS session exists. A live foreign owner is respected; the boot is
      // never delayed or failed by this recovery.
      unawaited(_recoverStaleMonitorLeaseSafely());
      _launch();
      // The console is auxiliary: it must never delay (or break) the boot.
      unawaited(_startDebugHttpSafely());
      // The control API is auxiliary too: a bind failure keeps the kiosk up.
      unawaited(_startControlServerSafely());
      // The WiFi API is opt-in from Settings; failures never abort the boot.
      // El servidor de confianza usa un puerto propio (8768) para no competir
      // con la API por WiFi; si el daemon ya lo ocupa, la UI lo usa a través
      // del cliente local.
      unawaited(_startRemoteApiThenTrustedDevices());
      _logger.info('app.ready', 'Interfaz iniciada.');
    } catch (error, stackTrace) {
      _logger.fatal(
        'app.start_failed',
        'No se pudo arrancar Dry Devil.',
        data: <String, Object?>{'error': '$error', 'stack': '$stackTrace'},
      );
      await _logger.flush();
      rethrow;
    }
  }

  /// Default composition root: awaits the async registration (the trust device
  /// bundle resolves the application-support root through `path_provider`).
  Future<void> _defaultRegisterDependencies(IAppLogger logger) async {
    await IoCManager.registerDependencies(
      logger: logger,
      logFeed: _logFeed,
      settingsStore: _settingsStore,
    );
  }

  /// Runs the WiFi API first so the trust server never steals its port.
  Future<void> _startRemoteApiThenTrustedDevices() async {
    await _startRemoteApiSafely();
    await _startTrustedDevicesSafely();
  }

  /// Starts the local trust server without propagating failures.
  ///
  /// When the daemon already owns port 8768 the bind fails; that is logged and
  /// the UI keeps using the daemon through the local client.
  Future<void> _startTrustedDevicesSafely() async {
    if (!IoCManager.isRegistered<TrustedDevicesBundle>()) return;
    try {
      final output = await IoCManager.get<TrustedDevicesBundle>().start();
      if (output case Failure(:final error)) {
        _logger.warning(
          'trust_devices.start_failed',
          'No se pudo abrir el servidor de confianza; la app continúa.',
          data: <String, Object?>{'errorCode': error.code},
        );
      }
    } catch (error) {
      _logger.warning(
        'trust_devices.start_failed',
        'No se pudo abrir el servidor de confianza; la app continúa.',
        data: <String, Object?>{'details': '$error'},
      );
    }
  }

  /// Recovers a stale monitor lease without propagating failures.
  Future<void> _recoverStaleMonitorLeaseSafely() async {
    try {
      await _recoverMonitorLease();
    } catch (error) {
      _logger.warning(
        'dos.monitor_recover_failed',
        'No se pudo restaurar el modo monitor de una corrida anterior.',
        data: <String, Object?>{'details': '$error'},
      );
    }
  }

  /// Default recovery: only runs when the locator provides the manager, so a
  /// minimal composition (tests) boots without wireless side effects.
  Future<void> _defaultRecoverMonitorLease() async {
    if (!IoCManager.isRegistered<IMonitorModeManager>()) return;
    final result = await IoCManager.get<IMonitorModeManager>()
        .recoverStaleLease();
    if (result case Failure(:final error)) {
      _logger.warning(
        'dos.monitor_recover_failed',
        'No se pudo restaurar el modo monitor de una corrida anterior.',
        data: <String, Object?>{'errorCode': error.code},
      );
    }
  }

  /// Starts the embedded console without propagating failures.
  ///
  /// A failed bind (for example `EACCES` on port 80 without root) is already
  /// normalized by the service, but an unexpected throw here must not reach
  /// the zone handler and abort the app, so it is logged and swallowed.
  Future<void> _startDebugHttpSafely() async {
    try {
      await _startDebugHttp();
    } catch (error) {
      _logger.error(
        'debug_http.bootstrap_failed',
        'No se pudo arrancar el servidor de depuración; la app continúa.',
        data: <String, Object?>{'error': '$error'},
      );
    }
  }

  /// Starts the control API without propagating failures.
  Future<void> _startControlServerSafely() async {
    try {
      await _startControlServer();
    } catch (error) {
      _logger.error(
        'control_api.bootstrap_failed',
        'No se pudo arrancar la control API; la app continúa.',
        data: <String, Object?>{'error': '$error'},
      );
    }
  }

  Future<void> _defaultStartControlServer() async {
    // En la Pi el daemon headless ya expone 127.0.0.1:8765. Evitar un segundo
    // bind mantiene el journal limpio y deja el puerto en manos del servicio.
    final daemon = IoCManager.get<IRemoteAccessDaemon>();
    if (await daemon.isActive()) return;
    final server = IoCManager.get<IControlServer>();
    final output = await server.start();
    if (output is StartControlServerFailed) {
      _logger.error(
        'control_api.start_failed',
        'No se pudo abrir el puerto de la control API; la app continúa.',
        data: <String, Object?>{'error': output.error.code},
      );
    }
  }

  /// Starts the WiFi API without propagating failures.
  Future<void> _startRemoteApiSafely() async {
    try {
      await _startRemoteApi();
    } catch (error) {
      _logger.error(
        'control_api.remote_start_failed',
        'No se pudo arrancar la API por WiFi; la app continúa.',
        data: <String, Object?>{'error': '$error'},
      );
    }
  }

  /// Applies the persisted remote configuration when it is enabled.
  ///
  /// Disabled installations only read the settings, so the boot does not bind
  /// another socket unless the operator turned the API on in Settings.
  Future<void> _defaultStartRemoteApi() async {
    final runtime = IoCManager.get<IRemoteAccessRuntime>();
    final read = await runtime.status(const RemoteApiStatusInput());
    switch (read) {
      case RemoteApiStatusSuccess(:final status):
        if (!status.config.enabled) return;
        // El daemon headless (o un listener ya activo) sirve la API: no hay
        // que reiniciarlo en cada arranque de la app.
        if (status.running) return;
        final applied = await runtime.apply(
          ApplyRemoteAccessInput(status.config),
        );
        if (applied case RemoteApiStatusFailed(:final error)) {
          _logRemoteStartFailure(error.code);
        }
      case RemoteApiStatusFailed(:final error):
        _logRemoteStartFailure(error.code);
    }
  }

  void _logRemoteStartFailure(String code) {
    _logger.error(
      'control_api.remote_start_failed',
      'No se pudo arrancar la API por WiFi; la app continúa.',
      data: <String, Object?>{'error': code},
    );
  }

  Future<void> _defaultStartDebugHttp() async {
    if (!_settings.debugHttpEnabled) {
      _logger.info(
        'debug_http.disabled',
        'Consola de depuración desactivada en Ajustes.',
      );
      return;
    }
    final service = IoCManager.get<IDebugHttpService>();
    await service.start(StartDebugHttpInput(port: _settings.debugHttpPort));
  }
}
