import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';

/// Result of reading a field service status.
sealed class ReadFieldStatusOutput {
  const ReadFieldStatusOutput();
}

final class ReadFieldStatusSuccess extends ReadFieldStatusOutput {
  const ReadFieldStatusSuccess(this.status);

  final FieldServiceStatus status;
}

final class ReadFieldStatusFailed extends ReadFieldStatusOutput {
  const ReadFieldStatusFailed(this.error);

  final AppError error;
}
