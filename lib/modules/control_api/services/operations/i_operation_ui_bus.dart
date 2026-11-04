import 'package:equatable/equatable.dart';

/// Lifecycle phase of an operation surfaced to the kiosk UI.
enum OperationUiPhase { started, output, finished }

/// Event published on the UI bus for operations requested with `impactUi`.
final class OperationUiEvent extends Equatable {
  const OperationUiEvent({
    required this.module,
    required this.action,
    required this.phase,
    this.data,
  });

  final String module;
  final String action;
  final OperationUiPhase phase;

  /// Output chunk, progress message or result summary, depending on [phase].
  final String? data;

  @override
  List<Object?> get props => [module, action, phase, data];
}

/// Broadcast bus consumed by the kiosk UI to mirror remote operations.
abstract interface class IOperationUiBus {
  /// Hot stream of operation events.
  Stream<OperationUiEvent> get events;

  /// Publishes [event]; a no-op when nobody is listening.
  void publish(OperationUiEvent event);
}
