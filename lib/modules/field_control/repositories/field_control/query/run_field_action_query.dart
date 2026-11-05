import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Query to run an action (`on`, `off`, `prepare`, `poweroff`, …) on a script.
final class RunFieldActionQuery {
  const RunFieldActionQuery({
    required this.service,
    required this.action,
    this.seconds,
  });

  /// Script to run.
  final FieldService service;

  /// Action forwarded as the first argument.
  final String action;

  /// Optional window in seconds (`--seconds=N`, used by pairing).
  final int? seconds;
}
