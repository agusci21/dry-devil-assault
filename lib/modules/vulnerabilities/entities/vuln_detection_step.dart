import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Estado de un paso del plan de detección.
enum VulnStepStatus {
  pending('Pendiente'),
  running('En ejecución'),
  completed('Completado'),
  failed('Falló'),
  skipped('Omitido'),
  notInstalled('No instalado');

  const VulnStepStatus(this.label);

  final String label;

  bool get isTerminal => switch (this) {
    VulnStepStatus.pending || VulnStepStatus.running => false,
    VulnStepStatus.completed ||
    VulnStepStatus.failed ||
    VulnStepStatus.skipped ||
    VulnStepStatus.notInstalled => true,
  };
}

/// Paso configurable del plan de detección.
///
/// Replica el modelo de la auditoría de router: cada herramienta conserva sus
/// logs, su estado y su resultado, y la UI puede mostrar el paso activo sin
/// perder lo que hicieron los anteriores.
final class VulnDetectionStep extends Equatable {
  const VulnDetectionStep({
    required this.tool,
    this.status = VulnStepStatus.pending,
    this.logs = const [],
    this.truncated = false,
    this.summary,
    this.result = VulnScanResult.empty,
    this.startedAt,
    this.finishedAt,
  });

  final VulnDetectionTool tool;
  final VulnStepStatus status;
  final List<String> logs;
  final bool truncated;
  final String? summary;
  final VulnScanResult result;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  VulnDetectionStep copyWith({
    VulnDetectionTool? tool,
    VulnStepStatus? status,
    List<String>? logs,
    bool? truncated,
    String? summary,
    bool clearSummary = false,
    VulnScanResult? result,
    DateTime? startedAt,
    bool clearStartedAt = false,
    DateTime? finishedAt,
    bool clearFinishedAt = false,
  }) {
    return VulnDetectionStep(
      tool: tool ?? this.tool,
      status: status ?? this.status,
      logs: logs ?? this.logs,
      truncated: truncated ?? this.truncated,
      summary: clearSummary ? null : (summary ?? this.summary),
      result: result ?? this.result,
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
    summary,
    result,
    startedAt,
    finishedAt,
  ];
}
