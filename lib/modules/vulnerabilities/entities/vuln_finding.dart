import 'package:equatable/equatable.dart';

/// Severidad normalizada de un hallazgo, ordenable de mayor a menor.
enum VulnSeverity {
  critical(rank: 0, label: 'Crítica'),
  high(rank: 1, label: 'Alta'),
  medium(rank: 2, label: 'Media'),
  low(rank: 3, label: 'Baja'),
  none(rank: 4, label: 'Informativa'),
  unknown(rank: 5, label: 'Sin clasificar');

  const VulnSeverity({required this.rank, required this.label});

  /// Menor valor = más grave; sirve para ordenar listas.
  final int rank;
  final String label;
}

/// Hallazgo de vulnerabilidad detectado en un host o en uno de sus puertos.
final class VulnFinding extends Equatable {
  const VulnFinding({
    required this.host,
    this.port,
    this.protocol,
    required this.scriptId,
    required this.title,
    required this.severity,
    this.cves = const [],
    this.details = '',
  });

  final String host;
  final int? port;
  final String? protocol;
  final String scriptId;
  final String title;
  final VulnSeverity severity;
  final List<String> cves;
  final String details;

  /// Identidad estable para deduplicar y persistir: `host|port|scriptId|title`.
  String get key => '$host|${port ?? ''}|$scriptId|$title';

  @override
  List<Object?> get props => [
    host,
    port,
    protocol,
    scriptId,
    title,
    severity,
    cves,
    details,
  ];
}
