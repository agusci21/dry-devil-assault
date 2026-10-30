import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';

/// Vista de estado de un trabajo: líneas nuevas del log y último snapshot.
///
/// El repositorio devuelve esta vista tanto para el run activo como para los
/// trabajos persistidos (en ese caso [lines] viene vacío).
final class HashcatLiveStatus extends Equatable {
  const HashcatLiveStatus({
    required this.jobId,
    required this.status,
    required this.lines,
    required this.fromLine,
    required this.nextLine,
    required this.truncated,
    this.snapshot,
    this.findings = const [],
    this.exitCode,
    this.paused = false,
  });

  final String jobId;
  final HashcatJobStatus status;

  /// Líneas nuevas desde [fromLine]; vacío para trabajos históricos.
  final List<HashcatConsoleLine> lines;

  /// Índice de la primera línea incluida en [lines].
  final int fromLine;

  /// Índice de la próxima línea que se emitirá; sirve de cursor para el poll.
  final int nextLine;

  /// `true` si el ring buffer descartó líneas anteriores a [fromLine].
  final bool truncated;

  final HashcatStatusSnapshot? snapshot;
  final List<HashcatFinding> findings;
  final int? exitCode;
  final bool paused;

  /// Progreso acotado a `0..1`; `0` mientras no haya snapshot.
  double get fraction => snapshot?.fraction ?? 0;

  @override
  List<Object?> get props => [
    jobId,
    status,
    lines,
    fromLine,
    nextLine,
    truncated,
    snapshot,
    findings,
    exitCode,
    paused,
  ];
}
