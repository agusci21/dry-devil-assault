import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Input for `IFieldControlService.runAction`.
final class RunFieldActionInput {
  const RunFieldActionInput({
    required this.service,
    required this.action,
    this.seconds,
  });

  final FieldService service;

  final String action;

  final int? seconds;
}
