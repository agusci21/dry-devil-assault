import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Query to read the current state of a field service script.
final class ReadFieldStatusQuery {
  const ReadFieldStatusQuery(this.service);

  /// Script whose `status --json` output is read.
  final FieldService service;
}
