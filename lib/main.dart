import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/infrastructure/app_bootstrap.dart';
import 'package:dry_devil/integrations/logging/global_error_reporter.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';
import 'package:dry_devil/integrations/logging/logging_bloc_observer.dart';
import 'package:dry_devil/integrations/logging/logging_bootstrap.dart';
import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';
import 'package:dry_devil/integrations/storage/hive_settings_store.dart';
import 'package:dry_devil/integrations/storage/i_settings_store.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Application entry point.
///
/// [startDebugHttp] is only disabled by tests: booting the console binds a real
/// port, and the widget test must not touch the network. The Linux runner
/// always calls `main()` and therefore starts it.
Future<void> main({
  bool startDebugHttp = true,
  ISettingsStore settingsStore = const HiveSettingsStore(),
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  await HiveBootstrap.initForApp();
  AppSettings settings = AppSettings.defaults;
  Object? settingsError;
  try {
    settings = AppSettings.fromMap(await settingsStore.read());
  } catch (error) {
    settingsError = error;
  }

  // Shared by the logger fan-out and the debug HTTP console (same buffer).
  final memorySink = InMemoryLogSink();
  final logger = await LoggingBootstrap.init(
    directory: settings.logDirectory,
    minLevel: settings.logLevel,
    memorySink: memorySink,
  );
  if (settingsError != null) {
    logger.warning(
      'settings.load_failed',
      'No se pudieron leer los ajustes guardados; se usan los predeterminados.',
      data: <String, Object?>{'error': '$settingsError'},
    );
  }
  GlobalErrorReporter(logger: logger).install();
  Bloc.observer = LoggingBlocObserver(logger: logger);
  await AppBootstrap(
    logger: logger,
    logFeed: memorySink,
    settings: settings,
    settingsStore: settingsStore,
    // Hive already initialised here: avoid a second init inside the bootstrap.
    initializeStorage: () async {},
    startDebugHttp: startDebugHttp ? null : () async {},
  ).run();
}
