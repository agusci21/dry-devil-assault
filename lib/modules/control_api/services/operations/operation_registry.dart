import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';

/// Default [IOperationRegistry] backed by an immutable operation list.
final class OperationRegistry implements IOperationRegistry {
  OperationRegistry(List<IControlOperation> operations)
    : _operations = List.unmodifiable(operations);

  final List<IControlOperation> _operations;

  static const _moduleLabels = {
    'nmap': 'Nmap',
    'system': 'Sistema',
    'field': 'Servicios del equipo',
    'dos': 'DoS',
    'sharing': 'Compartir',
    'wifi': 'Redes WiFi',
    'trusted_devices': 'Dispositivos de confianza',
  };

  @override
  List<ControlModuleDescriptor> catalog() {
    final grouped = <String, List<ControlActionDescriptor>>{};
    for (final operation in _operations) {
      grouped.putIfAbsent(operation.module, () => []).add(operation.descriptor);
    }

    final modules = grouped.keys.toList()..sort();
    return [
      for (final module in modules)
        ControlModuleDescriptor(
          id: module,
          label: _moduleLabels[module] ?? module,
          actions: grouped[module]!..sort((a, b) => a.id.compareTo(b.id)),
        ),
    ];
  }

  @override
  IControlOperation? find(String module, String action) {
    for (final operation in _operations) {
      if (operation.module == module && operation.action == action) {
        return operation;
      }
    }
    return null;
  }
}
