import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Input for building the Nmap command preview.
final class BuildNmapCommandInput {
  const BuildNmapCommandInput({required this.config, required this.useSudo});

  final NmapScanConfig config;
  final bool useSudo;
}
