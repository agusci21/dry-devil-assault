import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';

/// External binary wrapped by a technique.
enum DosToolId {
  hping3,
  nping,
  slowhttptest,
  siege,
  yersinia,
  arping,
  macof,
  mdk4,
  aireplayNg,
}

extension DosToolIdInfo on DosToolId {
  /// Human-readable tool name.
  String get label => switch (this) {
    DosToolId.hping3 => 'hping3',
    DosToolId.nping => 'Nping',
    DosToolId.slowhttptest => 'Slowhttptest',
    DosToolId.siege => 'Siege',
    DosToolId.yersinia => 'Yersinia',
    DosToolId.arping => 'Arping',
    DosToolId.macof => 'Macof',
    DosToolId.mdk4 => 'mdk4',
    DosToolId.aireplayNg => 'aireplay-ng',
  };

  /// Executable name looked up by the capabilities probe.
  String get binary => switch (this) {
    DosToolId.hping3 => 'hping3',
    DosToolId.nping => 'nping',
    DosToolId.slowhttptest => 'slowhttptest',
    DosToolId.siege => 'siege',
    DosToolId.yersinia => 'yersinia',
    DosToolId.arping => 'arping',
    DosToolId.macof => 'macof',
    DosToolId.mdk4 => 'mdk4',
    DosToolId.aireplayNg => 'aireplay-ng',
  };
}

/// Declarative definition of one DoS technique.
///
/// The catalog is the single source of truth: adding a technique means adding a
/// spec and teaching the family builder about its id, never editing screens.
final class DosTechniqueSpec extends Equatable {
  const DosTechniqueSpec({
    required this.id,
    required this.family,
    required this.label,
    required this.summary,
    required this.binary,
    required this.aptPackage,
    required this.toolId,
    required this.risk,
    required this.requirements,
    required this.params,
    required this.riskNote,
    this.requiresTarget = true,
  });

  final String id;
  final DosFamily family;
  final String label;
  final String summary;
  final String binary;
  final String aptPackage;
  final DosToolId toolId;
  final DosRisk risk;
  final List<DosRequirement> requirements;
  final List<DosParamSpec> params;
  final String riskNote;

  /// Whether the run needs a host/IP target.
  ///
  /// The target is the connection host for transport (ARP/TCP), application
  /// (HTTP/slow) and amplification techniques, which all require it. Local
  /// techniques that operate directly on the segment or the local stack (DHCP
  /// starvation, MAC/CAM flood) do not use it, so SDUI, the control API and the
  /// history can treat them as target-less.
  final bool requiresTarget;

  bool requires(DosRequirement requirement) =>
      requirements.contains(requirement);

  DosParamSpec? param(String name) {
    for (final spec in params) {
      if (spec.name == name) return spec;
    }
    return null;
  }

  @override
  List<Object?> get props => [
    id,
    family,
    label,
    summary,
    binary,
    aptPackage,
    toolId,
    risk,
    requirements,
    params,
    riskNote,
    requiresTarget,
  ];
}
