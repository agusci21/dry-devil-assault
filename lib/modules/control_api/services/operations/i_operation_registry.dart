import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';

/// Catalog and lookup of the operations exposed by the control API.
abstract interface class IOperationRegistry {
  /// Modules with their actions, grouped and sorted for a stable catalog.
  List<ControlModuleDescriptor> catalog();

  /// Returns the operation for [module]/[action], or `null` when unknown.
  IControlOperation? find(String module, String action);
}
