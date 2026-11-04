import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';

/// Runtime services an operation needs while it executes.
final class ControlOperationContext {
  const ControlOperationContext({
    required this.arguments,
    required this.impactUi,
    required this.emitOutput,
    required this.emitProgress,
  });

  /// Validated access to the client-provided arguments.
  final ControlArguments arguments;

  /// Whether the request asked the kiosk UI to react to the operation.
  final bool impactUi;

  /// Emits a chunk of live output tagged with its `stream`.
  final void Function(String stream, String data) emitOutput;

  /// Emits a progress update.
  final void Function(int percent, String? message) emitProgress;
}

/// One action exposed by the control API catalog.
abstract interface class IControlOperation {
  /// Module id, for example `nmap`.
  String get module;

  /// Action id within the module, for example `scan`.
  String get action;

  /// Catalog metadata published to clients.
  ControlActionDescriptor get descriptor;

  /// Runs the operation, normalizing failures as `AppError` values.
  Future<Result<Map<String, dynamic>>> execute(ControlOperationContext context);

  /// Requests cancellation of the active run, if any. Operations that cannot
  /// be cancelled implement it as a no-op.
  void cancel();
}
