import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';

/// Input to start one DoS run.
final class StartDosAttackInput {
  const StartDosAttackInput({required this.config, required this.confirmed});

  final DosRunConfig config;

  /// Explicit authorization acknowledgement. The service refuses a run when it
  /// is missing, no matter how the caller reached it (UI, SDUI or API).
  final bool confirmed;
}
