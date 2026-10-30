import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';

/// Entrada de [IHashcatService.startJob].
final class StartHashcatJobInput {
  const StartHashcatJobInput({required this.config});

  final HashcatRunConfig config;
}
