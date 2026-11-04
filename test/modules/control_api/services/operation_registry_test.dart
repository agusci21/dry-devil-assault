import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';

final class _FakeOperation implements IControlOperation {
  _FakeOperation(this.module, this.action, this.descriptor);

  @override
  final String module;

  @override
  final String action;

  @override
  final ControlActionDescriptor descriptor;

  bool cancelled = false;

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async => const Success({});

  @override
  void cancel() => cancelled = true;
}

ControlActionDescriptor _action(String id) {
  return ControlActionDescriptor(id: id, label: id);
}

void main() {
  group('OperationRegistry', () {
    final scan = _FakeOperation('nmap', 'scan', _action('scan'));
    final ping = _FakeOperation('system', 'ping', _action('ping'));
    final info = _FakeOperation('system', 'info', _action('info'));
    final custom = _FakeOperation('zeta', 'custom', _action('custom'));

    test('groups modules and sorts modules and actions', () {
      final registry = OperationRegistry([scan, ping, info, custom]);

      final catalog = registry.catalog();

      expect(catalog.map((module) => module.id), ['nmap', 'system', 'zeta']);
      expect(catalog.map((module) => module.label), [
        'Nmap',
        'Sistema',
        'zeta',
      ]);
      expect(catalog[0].actions.map((action) => action.id), ['scan']);
      expect(catalog[1].actions.map((action) => action.id), ['info', 'ping']);
    });

    test('find returns the matching operation', () {
      final registry = OperationRegistry([scan, ping]);

      expect(registry.find('nmap', 'scan'), same(scan));
      expect(registry.find('system', 'ping'), same(ping));
    });

    test('find returns null for an unknown module or action', () {
      final registry = OperationRegistry([scan, ping]);

      expect(registry.find('nmap', 'ping'), isNull);
      expect(registry.find('unknown', 'scan'), isNull);
    });

    test('operations expose cancellation', () {
      scan.cancel();

      expect(scan.cancelled, isTrue);
    });
  });
}
