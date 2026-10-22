import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Preconfigured follow-up scans offered for a host discovered by nmap.
///
/// The suggestion only builds configuration; the cubit remains responsible for
/// validating it and producing the final command.
enum NmapHostSuggestion {
  services(
    label: 'Servicios y SO',
    description: 'Versiones de servicio y sistema operativo con suposición.',
    flags: ['-sV', '-O', '--osscan-guess', '-T4'],
    detectionFlags: {
      NmapDetectionFlag.serviceVersion,
      NmapDetectionFlag.osDetection,
      NmapDetectionFlag.osscanGuess,
    },
    timing: NmapTiming.aggressive,
  ),
  deep(
    label: 'Escaneo profundo',
    description: 'Todos los puertos, versiones y SO (puede tardar).',
    flags: ['-sV', '-O', '--osscan-guess', '--version-all', '-p-', '-T4'],
    portPreset: NmapPortPreset.all,
    detectionFlags: {
      NmapDetectionFlag.serviceVersion,
      NmapDetectionFlag.osDetection,
      NmapDetectionFlag.osscanGuess,
      NmapDetectionFlag.versionAll,
    },
    timing: NmapTiming.aggressive,
  ),
  vulnerabilities(
    label: 'Vulnerabilidades',
    description: 'Scripts NSE de vulnerabilidades y detección de versiones.',
    flags: ['-sV', '--script', 'vuln', '-T4'],
    detectionFlags: {NmapDetectionFlag.serviceVersion},
    scriptCategories: {NmapScriptCategory.vuln},
    timing: NmapTiming.aggressive,
  ),
  discovery(
    label: 'Descubrimiento NSE',
    description: 'Scripts seguros de descubrimiento para ampliar información.',
    flags: ['-sV', '--script', 'discovery,safe', '-T4'],
    detectionFlags: {NmapDetectionFlag.serviceVersion},
    scriptCategories: {NmapScriptCategory.discovery, NmapScriptCategory.safe},
    timing: NmapTiming.aggressive,
  ),
  udp(
    label: 'Servicios UDP',
    description: 'Principales puertos UDP con detección de versiones.',
    flags: ['-sS', '-sU', '-sV', '--top-ports', '100', '-T4'],
    technique: NmapTechnique.tcpSynUdp,
    portPreset: NmapPortPreset.topPorts,
    topPorts: '100',
    detectionFlags: {NmapDetectionFlag.serviceVersion},
    timing: NmapTiming.aggressive,
  );

  const NmapHostSuggestion({
    required this.label,
    required this.description,
    required this.flags,
    this.technique = NmapTechnique.defaultScan,
    this.portPreset = NmapPortPreset.defaultPorts,
    this.topPorts = '100',
    this.detectionFlags = const {},
    this.scriptCategories = const {},
    this.timing = NmapTiming.normal,
  });

  final String label;
  final String description;

  /// Flags shown in the preview. Kept in sync with [configFor].
  final List<String> flags;
  final NmapTechnique technique;
  final NmapPortPreset portPreset;
  final String topPorts;
  final Set<NmapDetectionFlag> detectionFlags;
  final Set<NmapScriptCategory> scriptCategories;
  final NmapTiming timing;

  /// Builds an immutable configuration focused on [target].
  NmapScanConfig configFor(String target) {
    return NmapScanConfig(
      targets: target,
      technique: technique,
      portPreset: portPreset,
      topPorts: topPorts,
      detectionFlags: detectionFlags,
      scriptCategories: scriptCategories,
      timing: timing,
    );
  }

  /// Exact command preview for the suggestion.
  String commandFor(String target) => 'nmap ${flags.join(' ')} $target';
}
