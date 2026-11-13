import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';

/// How a DoS run ended.
enum DosOutcome { none, completed, failed, cancelled, interrupted }

/// Live handle of a running DoS process.
final class DosSession extends Equatable {
  const DosSession({
    required this.id,
    required this.techniqueId,
    required this.config,
    required this.startedAt,
    this.pid,
  });

  final String id;
  final String techniqueId;
  final DosRunConfig config;
  final DateTime startedAt;
  final int? pid;

  @override
  List<Object?> get props => [id, techniqueId, config, startedAt, pid];
}

/// Events emitted by the future process supervisor.
sealed class DosSessionEvent {
  const DosSessionEvent();
}

final class DosSessionStarted extends DosSessionEvent {
  const DosSessionStarted({
    required this.sessionId,
    required this.startedAt,
    this.pid,
  });

  final String sessionId;
  final DateTime startedAt;
  final int? pid;
}

final class DosSessionLog extends DosSessionEvent {
  const DosSessionLog({
    required this.text,
    this.isError = false,
    this.progress,
    this.sessionId,
  });

  final String text;
  final bool isError;

  /// Optional 0..1 progress for techniques that report it.
  final double? progress;

  /// Session that produced this line, when known.
  final String? sessionId;
}

final class DosSessionFinished extends DosSessionEvent {
  const DosSessionFinished({
    required this.outcome,
    required this.finishedAt,
    this.exitCode,
    this.errorCode,
    this.sessionId,
  });

  final DosOutcome outcome;
  final DateTime finishedAt;
  final int? exitCode;

  /// Stable failure code when the process ended abnormally.
  final String? errorCode;

  /// Session that just finished, when known.
  final String? sessionId;
}
