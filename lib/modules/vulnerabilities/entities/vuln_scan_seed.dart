// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';

/// Contexto mínimo que llega desde el descubrimiento de hosts (Nmap).
///
/// Deliberadamente no contiene el [NmapHost] completo: el estado de
/// Vulnerabilidades solo conserva lo necesario para precargar el plan y
/// mantener el consumo de memoria bajo en la Pi Zero 2 W.
final class VulnScanSeed extends Equatable {
  const VulnScanSeed({
    required this.address,
    required this.openTcpPorts,
    required this.webPorts,
    required this.probeHttps,
    this.hostname,
    this.findings = const [],
    this.source = 'Nmap',
  });

  /// IPv4 que espera [VulnTarget].
  final String address;
  final String? hostname;
  final List<int> openTcpPorts;
  final List<int> webPorts;
  final bool probeHttps;

  /// Hallazgos NSE que Nmap ya había interpretado para este host.
  final List<VulnFinding> findings;
  final String source;

  VulnTarget? get target => VulnTarget.tryParse(address);

  bool get hasOpenPorts => openTcpPorts.isNotEmpty;
  bool get hasWebPorts => webPorts.isNotEmpty;

  String get scanPortsText => openTcpPorts.join(',');
  String get webPortsText => webPorts.join(',');

  String get originLabel {
    final name = hostname?.trim();
    return name == null || name.isEmpty ? source : '$source · $name';
  }

  @override
  List<Object?> get props => [
    address,
    hostname,
    openTcpPorts,
    webPorts,
    probeHttps,
    findings,
    source,
  ];
}
