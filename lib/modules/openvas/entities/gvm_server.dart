import 'package:equatable/equatable.dart';

/// Origen del servidor Greenbone descubierto.
enum GvmServerMode {
  /// Bridge local accesible por loopback.
  local,

  /// Bridge publicado por otro host de la LAN.
  lan,
}

/// Estado de salud publicado por el bridge (`GET /health`).
final class GvmHealth extends Equatable {
  const GvmHealth({
    required this.status,
    required this.version,
    required this.gvmd,
    required this.feedsReady,
    required this.activeScans,
  });

  /// `ok` si el bridge y gvmd responden; `degraded` si gvmd no está.
  final String status;

  /// Versión del bridge.
  final String version;

  /// `ok`, `unreachable` o `auth_failed`.
  final String gvmd;

  /// Los feeds NVT terminaron de sincronizarse.
  final bool feedsReady;

  /// Cantidad de scans activos en gvmd.
  final int activeScans;

  @override
  List<Object?> get props => [status, version, gvmd, feedsReady, activeScans];
}

/// Instantánea del estado de un scan del bridge.
final class GvmScanSnapshot extends Equatable {
  const GvmScanSnapshot({
    required this.scanId,
    required this.status,
    required this.progress,
    this.reportId,
  });

  /// Identificador de la tarea en gvmd.
  final String scanId;

  /// `queued`, `running`, `done`, `stopped`, `interrupted` o `failed`.
  final String status;

  /// Progreso entre 0 y 100.
  final int progress;

  /// Reporte asociado, disponible cuando el scan termina.
  final String? reportId;

  static const Set<String> _finishedStatuses = <String>{
    'done',
    'stopped',
    'interrupted',
  };

  /// El scan ya terminó y su reporte puede consultarse.
  bool get isFinished => _finishedStatuses.contains(status.toLowerCase());

  /// El scan está ejecutándose en este momento.
  bool get isRunning => status.toLowerCase() == 'running';

  @override
  List<Object?> get props => [scanId, status, progress, reportId];
}

/// Servidor Greenbone accesible a través del bridge HTTP.
final class GvmServer extends Equatable {
  const GvmServer({
    required this.host,
    this.port = defaultPort,
    this.health,
    this.latencyMs,
    this.mode = GvmServerMode.local,
  });

  /// Puerto fijo publicado por el compose de OpenVAS.
  static const int defaultPort = 9391;

  /// Host o IPv4 del bridge.
  final String host;

  /// Puerto HTTP del bridge.
  final int port;

  /// Último estado de salud conocido, si se consultó.
  final GvmHealth? health;

  /// Latencia de la última consulta de salud, en milisegundos.
  final int? latencyMs;

  /// Cómo se descubrió el servidor.
  final GvmServerMode mode;

  /// URL base del bridge, por ejemplo `http://192.168.1.10:9391`.
  String get baseUrl => 'http://$host:$port';

  @override
  List<Object?> get props => [host, port, health, latencyMs, mode];
}

/// Hallazgo devuelto por el reporte del bridge.
///
/// Es un DTO de la integración: el mapeo a `VulnFinding` vive en el servicio.
final class GvmReportFinding extends Equatable {
  const GvmReportFinding({
    required this.host,
    this.port,
    this.protocol,
    required this.nvtOid,
    required this.title,
    required this.severity,
    this.cves = const <String>[],
    this.details,
    this.solution,
  });

  /// Host o IP afectada.
  final String host;

  /// Puerto afectado, si el NVT lo reporta.
  final int? port;

  /// Protocolo del puerto (`tcp`, `udp`, …).
  final String? protocol;

  /// OID del NVT que detectó el hallazgo.
  final String nvtOid;

  /// Título legible del hallazgo.
  final String title;

  /// Severidad CVSS entre 0 y 10.
  final double severity;

  /// CVEs asociados, ya normalizados a mayúsculas por el bridge.
  final List<String> cves;

  /// Detalle técnico (puede venir truncado por el bridge).
  final String? details;

  /// Solución recomendada.
  final String? solution;

  @override
  List<Object?> get props => [
    host,
    port,
    protocol,
    nvtOid,
    title,
    severity,
    cves,
    details,
    solution,
  ];
}
