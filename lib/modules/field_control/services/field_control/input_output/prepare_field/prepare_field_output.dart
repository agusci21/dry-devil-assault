import 'package:dry_devil/core/errors/app_error.dart';

/// Result of preparing the device for field use.
sealed class PrepareFieldOutput {
  const PrepareFieldOutput();
}

final class PrepareFieldSuccess extends PrepareFieldOutput {
  const PrepareFieldSuccess();
}

final class PrepareFieldFailed extends PrepareFieldOutput {
  const PrepareFieldFailed(this.error);

  final AppError error;
}
