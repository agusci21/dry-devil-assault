import 'dart:async';

import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';

/// Default broadcast [IOperationUiBus].
final class OperationUiBus implements IOperationUiBus {
  OperationUiBus()
    : _controller = StreamController<OperationUiEvent>.broadcast();

  final StreamController<OperationUiEvent> _controller;

  @override
  Stream<OperationUiEvent> get events => _controller.stream;

  @override
  void publish(OperationUiEvent event) => _controller.add(event);
}
