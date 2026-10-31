import 'package:equatable/equatable.dart';

import 'bettercap_engine_notice.dart';
import 'bettercap_event.dart';

/// Motor Bettercap activo, sin exponer handles de proceso.
///
/// [events] y [notices] son canales vivos: NO participan de la igualdad ni del
/// `hashCode`, porque comparar streams no aporta y rompería el coste O(1) de
/// las emisiones del cubit. El resto de campos son escalares y sí se comparan.
final class BettercapEngine extends Equatable {
  const BettercapEngine({
    required this.sessionId,
    required this.interfaceName,
    required this.ipv4,
    required this.prefix,
    required this.mac,
    required this.version,
    required this.startedAt,
    required this.events,
    required this.notices,
    this.gatewayIpv4,
    this.gatewayMac,
    this.passiveRecon = false,
  });

  final String sessionId;
  final String interfaceName;
  final String ipv4;
  final String prefix;
  final String mac;
  final String? gatewayIpv4;
  final String? gatewayMac;
  final String version;
  final DateTime startedAt;

  /// Stream de eventos crudos del motor.
  final Stream<BettercapEvent> events;

  /// Stream de avisos de ciclo de vida del motor.
  final Stream<BettercapEngineNotice> notices;

  /// El motor arrancó solo con reconocimiento pasivo.
  final bool passiveRecon;

  /// Representación CIDR de la interfaz, por ejemplo `192.168.1.10/24`.
  String get cidr => '$ipv4/$prefix';

  @override
  List<Object?> get props => [
    sessionId,
    interfaceName,
    ipv4,
    prefix,
    mac,
    gatewayIpv4,
    gatewayMac,
    version,
    startedAt,
    passiveRecon,
  ];
}
