import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/app_logger.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';
import 'package:dry_devil/integrations/logging/file_log_sink.dart';
import 'package:dry_devil/integrations/logging/stderr_log_sink.dart';
import 'package:dry_devil/integrations/logging/tee_log_sink.dart';

/// Resolves a directory where the persistent log can be written.
typedef LogDirectoryResolver = Future<Directory> Function();

/// Creates a file-backed sink for a candidate directory.
typedef FileLogSinkFactory = Future<ILogSink> Function(String directory);

/// Builds the production logger used by `main()`.
///
/// The configuration comes from Ajustes (persisted in Hive), never from the
/// process environment: [minLevel] is the level chosen by the operator and
/// [directory] is the optional custom log directory.
///
/// Candidate order (duplicates are skipped):
/// 1. [directory] when it is non-empty after trimming.
/// 2. [AppConstants.defaultLogDirectory] (`/var/log/dry_devil`).
/// 3. The platform application-support directory, when available.
/// 4. The system temporary directory (last-resort CI/test fallback).
///
/// The app always mirrors entries to stderr so `journalctl` keeps working even
/// when none of the directories is writable. An optional [memorySink] (the
/// debug console feed) can be added to the same fan-out.
abstract final class LoggingBootstrap {
  static const String defaultDirectory = AppConstants.defaultLogDirectory;
  static const String logFileName = 'dry_devil.log';

  /// When [memorySink] is provided it joins the [TeeLogSink] after the file
  /// and stderr sinks. Order only affects I/O sequencing: every sink receives
  /// the same entries, already filtered by `AppLogger.minLevel`, so the memory
  /// backlog holds exactly what is persisted and mirrored to stderr.
  static Future<IAppLogger> init({
    String? directory,
    AppLogLevel minLevel = AppLogLevel.info,
    LogDirectoryResolver? appSupportDirectory,
    FileLogSinkFactory? fileSinkFactory,
    ILogSink? stderrSink,
    ILogSink? memorySink,
    DateTime Function()? clock,
    int? processId,
  }) async {
    final now = clock ?? DateTime.now;
    final customDirectory = directory?.trim();
    final isCustom = customDirectory != null && customDirectory.isNotEmpty;
    final candidates = await _candidateDirectories(
      isCustom ? customDirectory : null,
      appSupportDirectory,
    );
    final createSink = fileSinkFactory ?? _defaultSinkFactory;

    ILogSink? fileSink;
    String? usedDirectory;
    Object? lastError;
    for (final candidate in candidates) {
      try {
        fileSink = await createSink(candidate);
        usedDirectory = candidate;
        break;
      } catch (error) {
        lastError = error;
      }
    }

    final logger = AppLogger(
      sink: TeeLogSink([?fileSink, stderrSink ?? StderrLogSink(), ?memorySink]),
      minLevel: minLevel,
      clock: now,
      context: <String, Object?>{
        'pid': processId ?? pid,
        'session': _sessionId(now()),
      },
    );

    if (fileSink == null) {
      logger.warning(
        'logging.file_unavailable',
        'No se pudo abrir el log persistente; solo se usará stderr/journald.',
        data: <String, Object?>{
          'error': '$lastError',
          'requested': directory,
          'candidates': candidates,
        },
      );
    } else {
      logger.info(
        'logging.ready',
        'Log persistente activo.',
        data: <String, Object?>{
          'path': '$usedDirectory/$logFileName',
          'level': minLevel.name,
          'custom': isCustom,
        },
      );
    }
    return logger;
  }

  static Future<List<String>> _candidateDirectories(
    String? customDirectory,
    LogDirectoryResolver? appSupportDirectory,
  ) async {
    final candidates = <String>[];
    void add(String path) {
      if (!candidates.contains(path)) candidates.add(path);
    }

    if (customDirectory != null) add(customDirectory);
    add(AppConstants.defaultLogDirectory);
    try {
      final base =
          await (appSupportDirectory ?? getApplicationSupportDirectory)();
      add('${base.path}/dry_devil/logs');
    } catch (_) {
      // path_provider is unavailable in widget tests and on some kiosk images.
    }
    add('${Directory.systemTemp.path}/dry_devil/logs');
    return candidates;
  }

  static Future<ILogSink> _defaultSinkFactory(String directory) {
    return FileLogSink.open(path: '$directory/$logFileName');
  }

  static String _sessionId(DateTime now) =>
      now.toUtc().microsecondsSinceEpoch.toRadixString(16);
}
