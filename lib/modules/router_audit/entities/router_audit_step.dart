import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';

/// Estado de ejecución de un paso de auditoría.
enum RouterAuditStepStatus {
  pending,
  running,
  accessFound,
  noAccess,
  failed,
  notInstalled,
  integrationPending,
  skipped,
}

/// Indica si el paso ya no va a cambiar.
extension RouterAuditStepStatusInfo on RouterAuditStepStatus {
  bool get isTerminal => switch (this) {
    RouterAuditStepStatus.pending || RouterAuditStepStatus.running => false,
    RouterAuditStepStatus.accessFound ||
    RouterAuditStepStatus.noAccess ||
    RouterAuditStepStatus.failed ||
    RouterAuditStepStatus.notInstalled ||
    RouterAuditStepStatus.integrationPending ||
    RouterAuditStepStatus.skipped => true,
  };
}

/// Paso de la secuencia de auditoría para una herramienta concreta.
final class RouterAuditStep extends Equatable {
  const RouterAuditStep({
    required this.tool,
    this.status = RouterAuditStepStatus.pending,
    this.logs = const [],
    this.truncated = false,
    this.result,
    this.summary,
    this.startedAt,
    this.finishedAt,
  });

  final RouterAuditTool tool;
  final RouterAuditStepStatus status;
  final List<RouterAuditLogLine> logs;

  /// El log superó el tope y se descartaron líneas viejas.
  final bool truncated;

  final RouterAuditResult? result;
  final String? summary;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  RouterAuditStep copyWith({
    RouterAuditTool? tool,
    RouterAuditStepStatus? status,
    List<RouterAuditLogLine>? logs,
    bool? truncated,
    RouterAuditResult? result,
    bool clearResult = false,
    String? summary,
    bool clearSummary = false,
    DateTime? startedAt,
    bool clearStartedAt = false,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
  }) {
    return RouterAuditStep(
      tool: tool ?? this.tool,
      status: status ?? this.status,
      logs: logs ?? this.logs,
      truncated: truncated ?? this.truncated,
      result: clearResult ? null : (result ?? this.result),
      summary: clearSummary ? null : (summary ?? this.summary),
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      finishedAt: clearFinishedAt ? null : (finishedAt ?? this.finishedAt),
    );
  }

  @override
  List<Object?> get props => [
    tool,
    status,
    logs,
    truncated,
    result,
    summary,
    startedAt,
    finishedAt,
  ];
}
