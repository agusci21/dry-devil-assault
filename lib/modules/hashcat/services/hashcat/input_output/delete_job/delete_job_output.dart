import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de borrar un trabajo.
sealed class DeleteHashcatJobOutput {
  const DeleteHashcatJobOutput();
}

final class HashcatDeleteSuccess extends DeleteHashcatJobOutput {
  const HashcatDeleteSuccess();
}

final class HashcatDeleteFailed extends DeleteHashcatJobOutput {
  const HashcatDeleteFailed(this.error);

  final AppError error;
}
