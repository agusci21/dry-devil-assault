import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';

/// Entrada de la validación pura de un plan.
///
/// [hosts] son los objetivos efectivos (todos los accionables cuando
/// [implicitTargets] está activo, o la selección explícita), [interfaces] las
/// disponibles y [busyPorts] los puertos ya ocupados. El servicio no abre
/// sockets: la UI aporta el estado del entorno.
final class ValidateBettercapPlanInput {
  const ValidateBettercapPlanInput({
    required this.draft,
    required this.hosts,
    this.implicitTargets = false,
    this.interfaces = const [],
    this.busyPorts = const {},
    this.gatewayAvailable = true,
    this.engineReady = true,
    this.gatewayIpv4,
  });

  /// Borrador editable que se congela si la validación pasa.
  final BettercapPlanDraft draft;

  /// Objetivos efectivos del plan.
  final List<BettercapHost> hosts;

  /// Los objetivos son todos los accionables, no una selección explícita.
  final bool implicitTargets;

  /// Interfaces de red vivas para resolver la elegida.
  final List<BettercapInterface> interfaces;

  /// Puertos TCP ya ocupados en el equipo.
  final Set<int> busyPorts;

  /// El gateway de la interfaz está disponible.
  final bool gatewayAvailable;

  /// El motor está listo para ejecutar un plan.
  final bool engineReady;

  /// IPv4 del gateway, necesaria para `dns.spoof.address` en modo gateway.
  final String? gatewayIpv4;
}
