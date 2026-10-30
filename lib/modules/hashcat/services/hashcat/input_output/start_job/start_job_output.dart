import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';

/// Resultado de lanzar un trabajo.
sealed class StartHashcatJobOutput {
  const StartHashcatJobOutput();
}

final class HashcatStartSuccess extends StartHashcatJobOutput {
  const HashcatStartSuccess(this.job);

  final HashcatJob job;
}

final class HashcatStartFailed extends StartHashcatJobOutput {
  const HashcatStartFailed(this.error);

  final AppError error;
}
