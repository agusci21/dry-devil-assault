import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';

void main() {
  const counterArgument = ControlArgumentSchema(
    name: 'count',
    label: 'Paquetes',
    type: ControlArgumentType.integer,
    defaultValue: 3,
    min: 1,
    max: 10,
  );

  const scanAction = ControlActionDescriptor(
    id: 'scan',
    label: 'Escaneo de red',
    arguments: [counterArgument],
  );

  const nmapModule = ControlModuleDescriptor(
    id: 'nmap',
    label: 'Nmap',
    actions: [scanAction],
  );

  test('action toJson includes its arguments', () {
    expect(scanAction.toJson(), {
      'id': 'scan',
      'label': 'Escaneo de red',
      'arguments': [
        {
          'name': 'count',
          'label': 'Paquetes',
          'type': 'int',
          'required': false,
          'default': 3,
          'min': 1,
          'max': 10,
        },
      ],
    });
  });

  test('action round-trips with arguments', () {
    expect(ControlActionDescriptor.fromJson(scanAction.toJson()), scanAction);
  });

  test('action defaults to an empty argument list', () {
    final action = ControlActionDescriptor.fromJson({
      'id': 'ping',
      'label': 'Prueba de enlace',
    });

    expect(action.arguments, isEmpty);
    expect(action.toJson()['arguments'], isEmpty);
  });

  test('action tolerates malformed arguments', () {
    final notAList = ControlActionDescriptor.fromJson({
      'id': 'ping',
      'label': 'Prueba de enlace',
      'arguments': 'nope',
    });
    final withJunk = ControlActionDescriptor.fromJson({
      'id': 'ping',
      'label': 'Prueba de enlace',
      'arguments': ['junk', counterArgument.toJson()],
    });

    expect(notAList.arguments, isEmpty);
    expect(withJunk.arguments, [counterArgument]);
  });

  test('action fromJson throws when id or label is missing', () {
    expect(
      () => ControlActionDescriptor.fromJson({'label': 'Sin id'}),
      throwsFormatException,
    );
    expect(
      () => ControlActionDescriptor.fromJson({'id': 'sin_label'}),
      throwsFormatException,
    );
  });

  test('module toJson includes its actions', () {
    expect(nmapModule.toJson(), {
      'id': 'nmap',
      'label': 'Nmap',
      'actions': [scanAction.toJson()],
    });
  });

  test('module round-trips with nested actions', () {
    expect(ControlModuleDescriptor.fromJson(nmapModule.toJson()), nmapModule);
  });

  test('module defaults to an empty action list', () {
    final module = ControlModuleDescriptor.fromJson({
      'id': 'system',
      'label': 'Sistema',
    });

    expect(module.actions, isEmpty);
    expect(module.toJson()['actions'], isEmpty);
  });

  test('module tolerates malformed actions', () {
    final notAList = ControlModuleDescriptor.fromJson({
      'id': 'system',
      'label': 'Sistema',
      'actions': 7,
    });
    final withJunk = ControlModuleDescriptor.fromJson({
      'id': 'system',
      'label': 'Sistema',
      'actions': [42, scanAction.toJson()],
    });

    expect(notAList.actions, isEmpty);
    expect(withJunk.actions, [scanAction]);
  });

  test('module fromJson throws when id or label is missing', () {
    expect(
      () => ControlModuleDescriptor.fromJson({'label': 'Sin id'}),
      throwsFormatException,
    );
    expect(
      () => ControlModuleDescriptor.fromJson({'id': 'sin_label'}),
      throwsFormatException,
    );
  });

  test('descriptors compare by value', () {
    final moduleCopy = ControlModuleDescriptor.fromJson(nmapModule.toJson());
    final actionCopy = ControlActionDescriptor.fromJson(scanAction.toJson());

    expect(moduleCopy, nmapModule);
    expect(moduleCopy.hashCode, nmapModule.hashCode);
    expect(moduleCopy.props, nmapModule.props);
    expect(actionCopy, scanAction);
    expect(actionCopy.hashCode, scanAction.hashCode);
    expect(actionCopy.props, scanAction.props);
    expect(
      const ControlModuleDescriptor(id: 'nmap', label: 'Nmap'),
      isNot(nmapModule),
    );
    expect(
      const ControlActionDescriptor(id: 'scan', label: 'Escaneo de red'),
      isNot(scanAction),
    );
  });
}
