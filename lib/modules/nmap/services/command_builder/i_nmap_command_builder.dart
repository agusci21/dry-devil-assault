import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';

/// Builds a validated Nmap invocation from the structured configuration.
abstract class INmapCommandBuilder {
  BuildNmapCommandOutput build(BuildNmapCommandInput input);
}
