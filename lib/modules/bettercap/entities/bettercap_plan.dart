import 'package:equatable/equatable.dart';

import 'bettercap_host.dart';
import 'bettercap_parameters.dart';
import 'bettercap_technique.dart';

/// Plan congelado que se ejecuta contra el motor.
///
/// [targets] queda ordenado por IPv4 ascendente al construirse para que los
/// comandos sean deterministas. [interfaceIpv4] y [gatewayIpv4] son el contexto
/// resuelto por la validación y solo se usan para `dns.spoof.address`.
final class BettercapPlan extends Equatable {
  BettercapPlan({
    required this.id,
    required this.interfaceName,
    required List<BettercapRunTarget> targets,
    required this.techniques,
    required this.durationMinutes,
    required this.arp,
    required this.sniff,
    required this.dns,
    required this.http,
    required this.https,
    required this.exportEvents,
    required this.createdAt,
    this.interfaceIpv4,
    this.gatewayIpv4,
  }) : targets = List.unmodifiable(_sortedTargets(targets));

  final String id;
  final String interfaceName;
  final List<BettercapRunTarget> targets;
  final Set<BettercapTechnique> techniques;
  final int durationMinutes;
  final ArpSpoofOptions arp;
  final NetSniffOptions sniff;
  final DnsSpoofOptions dns;
  final ProxyOptions http;
  final ProxyOptions https;
  final bool exportEvents;
  final DateTime createdAt;

  /// IPv4 de [interfaceName], resuelta al validar el plan.
  final String? interfaceIpv4;

  /// IPv4 del gateway de [interfaceName], resuelta al validar el plan.
  final String? gatewayIpv4;

  /// Técnicas en orden declarado, sin depender del orden del [Set].
  List<BettercapTechnique> get orderedTechniques =>
      BettercapTechnique.ordered(techniques);

  /// Identificadores de módulo en orden declarado.
  List<String> get techniqueIds => [
    for (final technique in orderedTechniques) technique.id,
  ];

  /// Objetivos como `ip1,ip2,…` en el orden ya congelado.
  String get targetIps => [for (final target in targets) target.ipv4].join(',');

  /// Indica si la técnica forma parte del plan.
  bool hasTechnique(BettercapTechnique technique) =>
      techniques.contains(technique);

  /// Copia inmutable del plan.
  BettercapPlan copyWith({
    String? id,
    String? interfaceName,
    List<BettercapRunTarget>? targets,
    Set<BettercapTechnique>? techniques,
    int? durationMinutes,
    ArpSpoofOptions? arp,
    NetSniffOptions? sniff,
    DnsSpoofOptions? dns,
    ProxyOptions? http,
    ProxyOptions? https,
    bool? exportEvents,
    DateTime? createdAt,
    String? interfaceIpv4,
    String? gatewayIpv4,
  }) {
    return BettercapPlan(
      id: id ?? this.id,
      interfaceName: interfaceName ?? this.interfaceName,
      targets: targets ?? this.targets,
      techniques: techniques ?? this.techniques,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      arp: arp ?? this.arp,
      sniff: sniff ?? this.sniff,
      dns: dns ?? this.dns,
      http: http ?? this.http,
      https: https ?? this.https,
      exportEvents: exportEvents ?? this.exportEvents,
      createdAt: createdAt ?? this.createdAt,
      interfaceIpv4: interfaceIpv4 ?? this.interfaceIpv4,
      gatewayIpv4: gatewayIpv4 ?? this.gatewayIpv4,
    );
  }

  @override
  List<Object?> get props => [
    id,
    interfaceName,
    targets
        .map((target) => '${target.mac}|${target.ipv4}|${target.hostname}')
        .join(','),
    techniqueIds.join(','),
    durationMinutes,
    arp,
    sniff,
    dns,
    http,
    https,
    exportEvents,
    createdAt,
    interfaceIpv4,
    gatewayIpv4,
  ];
}

List<BettercapRunTarget> _sortedTargets(List<BettercapRunTarget> targets) {
  final copy = [...targets];
  copy.sort(_compareTargets);
  return copy;
}

int _compareTargets(BettercapRunTarget a, BettercapRunTarget b) {
  final left = _ipv4Octets(a.ipv4);
  final right = _ipv4Octets(b.ipv4);

  if (left != null && right != null) {
    for (var index = 0; index < 4; index++) {
      final result = left[index].compareTo(right[index]);
      if (result != 0) return result;
    }
  } else if (left != null) {
    return -1;
  } else if (right != null) {
    return 1;
  }
  return a.mac.compareTo(b.mac);
}

final RegExp _ipv4Pattern = RegExp(
  r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
);

List<int>? _ipv4Octets(String value) {
  final match = _ipv4Pattern.firstMatch(value.trim());
  if (match == null) return null;

  final octets = [
    for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
  ];
  if (octets.any((octet) => octet > 255)) return null;
  return octets;
}
