import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';

/// Resultado de reanudar un trabajo.
sealed class RestoreHashcatJobOutput {
  const RestoreHashcatJobOutput();
}

final class HashcatRestoreSuccess extends RestoreHashcatJobOutput {
  const HashcatRestoreSuccess(this.job);

  final HashcatJob job;
}

final class HashcatRestoreFailed extends RestoreHashcatJobOutput {
  const HashcatRestoreFailed(this.error);

  final AppError error;
}
