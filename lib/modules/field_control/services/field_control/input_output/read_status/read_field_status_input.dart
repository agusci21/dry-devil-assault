import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Input for `IFieldControlService.readStatus`.
final class ReadFieldStatusInput {
  const ReadFieldStatusInput(this.service);

  final FieldService service;
}
