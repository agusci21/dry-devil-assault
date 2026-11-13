import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

/// Result of stopping a DoS run.
sealed class StopDosAttackOutput {
  const StopDosAttackOutput();
}

final class StopDosAttackSuccess extends StopDosAttackOutput {
  const StopDosAttackSuccess(this.outcome, this.exitCode);

  final DosOutcome outcome;
  final int? exitCode;
}

final class StopDosAttackFailed extends StopDosAttackOutput {
  const StopDosAttackFailed(this.error);

  final AppError error;
}
