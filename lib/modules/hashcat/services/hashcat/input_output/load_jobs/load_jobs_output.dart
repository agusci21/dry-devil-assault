import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';

/// Resultado de cargar el historial de trabajos.
sealed class LoadHashcatJobsOutput {
  const LoadHashcatJobsOutput();
}

final class HashcatJobsSuccess extends LoadHashcatJobsOutput {
  const HashcatJobsSuccess(this.jobs);

  final List<HashcatJob> jobs;
}

final class HashcatJobsFailed extends LoadHashcatJobsOutput {
  const HashcatJobsFailed(this.error);

  final AppError error;
}
