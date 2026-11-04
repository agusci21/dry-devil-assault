import 'dart:async';

import 'package:flutter/material.dart';

import 'package:dry_devil/app.dart';
import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/control_api/services/control_server/i_control_server.dart';
import 'package:dry_devil/modules/control_api/services/control_server/input_output/start_control_server_output.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/i_debug_http_service.dart';
import 'package:dry_devil/modules/debug_http/services/debug_http/input_output/start_debug_http/start_debug_http_input.dart';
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
  }) : _logger = logger,
       _logFeed = logFeed,
       _settings = settings,
       _settingsStore = settingsStore,
       _initializeStorage = initializeStorage ?? HiveBootstrap.initForApp,
       _launch = launch ?? (() => runApp(const DryDevilApp())) {
    _registerDependencies =
        registerDependencies ??
        ((logger) => IoCManager.registerDependencies(
          logger: logger,
          logFeed: _logFeed,
          settingsStore: _settingsStore,
        ));
    _startDebugHttp = startDebugHttp ?? _defaultStartDebugHttp;
    _startControlServer = startControlServer ?? _defaultStartControlServer;
  }

  final IAppLogger _logger;
  final ILogFeed? _logFeed;
  final AppSettings _settings;
  final ISettingsStore? _settingsStore;
  final Future<void> Function() _initializeStorage;
  late final void Function(IAppLogger logger) _registerDependencies;
  final void Function() _launch;
  late final Future<void> Function() _startDebugHttp;
  late final Future<void> Function() _startControlServer;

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
      _registerDependencies(_logger);
      _launch();
      // The console is auxiliary: it must never delay (or break) the boot.
      unawaited(_startDebugHttpSafely());
      // The control API is auxiliary too: a bind failure keeps the kiosk up.
      unawaited(_startControlServerSafely());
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
