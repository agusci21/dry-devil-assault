import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';

/// Result of starting a DoS run.
sealed class StartDosAttackOutput {
  const StartDosAttackOutput();
}

final class StartDosAttackSuccess extends StartDosAttackOutput {
  const StartDosAttackSuccess(this.session);

  final DosSession session;
}

final class StartDosAttackFailed extends StartDosAttackOutput {
  const StartDosAttackFailed(this.error);

  final AppError error;
}
