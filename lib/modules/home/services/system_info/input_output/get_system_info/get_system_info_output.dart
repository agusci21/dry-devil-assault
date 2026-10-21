import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';

/// Result of reading the host system snapshot.
sealed class GetSystemInfoOutput {
  const GetSystemInfoOutput();
}

final class GetSystemInfoSuccess extends GetSystemInfoOutput {
  const GetSystemInfoSuccess(this.info);

  final SystemInfo info;
}

final class GetSystemInfoFailed extends GetSystemInfoOutput {
  const GetSystemInfoFailed(this.error);

  final AppError error;
}
