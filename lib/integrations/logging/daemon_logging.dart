// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/app_logger.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';
import 'package:dry_devil/integrations/logging/file_log_sink.dart';
import 'package:dry_devil/integrations/logging/stderr_log_sink.dart';
import 'package:dry_devil/integrations/logging/tee_log_sink.dart';

/// Name of the daemon log inside [AppConstants.defaultLogDirectory].
const String daemonLogFileName = 'dry_devil_control.log';

/// Builds the production logger for the headless control daemon.
///
/// Unlike `LoggingBootstrap`, this file imports neither Flutter nor
/// `path_provider`, so it can be compiled with `dart compile exe`.
///
/// The directory is resolved in this order: [directory], then
/// `DRY_DEVIL_LOG_DIR`, then [AppConstants.defaultLogDirectory]
/// (`/var/log/dry_devil`).
///
/// Every entry is mirrored to stderr so systemd keeps it in the journal even
/// when the log file cannot be written. Logging failures never escape: if the
/// directory or file is unavailable the logger degrades to stderr only.
Future<IAppLogger> initDaemonLogger({
  String? directory,
  AppLogLevel minLevel = AppLogLevel.info,
}) async {
  final target = _resolveDirectory(
    directory ?? Platform.environment['DRY_DEVIL_LOG_DIR'],
  );

  ILogSink? fileSink;
  Object? fileError;
  try {
    await Directory(target).create(recursive: true);
    fileSink = await FileLogSink.open(path: '$target/$daemonLogFileName');
  } catch (error) {
    fileError = error;
  }

  final logger = AppLogger(
    sink: TeeLogSink([?fileSink, StderrLogSink()]),
    minLevel: minLevel,
    context: <String, Object?>{'pid': pid},
  );

  if (fileSink == null) {
    logger.warning(
      'logging.file_unavailable',
      'No se pudo abrir el log del daemon; solo se usará stderr/journald.',
      data: <String, Object?>{'error': '$fileError', 'directory': target},
    );
  } else {
    logger.info(
      'logging.ready',
      'Log del daemon activo.',
      data: <String, Object?>{
        'path': '$target/$daemonLogFileName',
        'level': minLevel.name,
      },
    );
  }

  return logger;
}

String _resolveDirectory(String? directory) {
  final trimmed = directory?.trim();
  if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  return AppConstants.defaultLogDirectory;
}
