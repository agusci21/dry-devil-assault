import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';

void main() {
  const fullSchema = ControlArgumentSchema(
    name: 'target',
    label: 'Objetivo (IP o CIDR)',
    type: ControlArgumentType.enumeration,
    required: true,
    defaultValue: '192.168.1.0/24',
    choices: ['192.168.1.0/24', '10.0.0.0/8'],
    min: 1,
    max: 10,
  );

  test('wireName maps every Dart type to the protocol name', () {
    expect(ControlArgumentType.string.wireName, 'string');
    expect(ControlArgumentType.integer.wireName, 'int');
    expect(ControlArgumentType.boolean.wireName, 'bool');
    expect(ControlArgumentType.enumeration.wireName, 'enum');
  });

  test('fromWireName accepts protocol names and Dart names', () {
    expect(
      ControlArgumentType.fromWireName('string'),
      ControlArgumentType.string,
    );
    expect(
      ControlArgumentType.fromWireName('int'),
      ControlArgumentType.integer,
    );
    expect(
      ControlArgumentType.fromWireName('integer'),
      ControlArgumentType.integer,
    );
    expect(
      ControlArgumentType.fromWireName('bool'),
      ControlArgumentType.boolean,
    );
    expect(
      ControlArgumentType.fromWireName('boolean'),
      ControlArgumentType.boolean,
    );
    expect(
      ControlArgumentType.fromWireName('enum'),
      ControlArgumentType.enumeration,
    );
    expect(
      ControlArgumentType.fromWireName('enumeration'),
      ControlArgumentType.enumeration,
    );
    expect(ControlArgumentType.fromWireName('nope'), isNull);
  });

  test('toJson serializes every field including optional ones', () {
    expect(fullSchema.toJson(), {
      'name': 'target',
      'label': 'Objetivo (IP o CIDR)',
      'type': 'enum',
      'required': true,
      'default': '192.168.1.0/24',
      'choices': ['192.168.1.0/24', '10.0.0.0/8'],
      'min': 1,
      'max': 10,
    });
  });

  test('round-trips every field', () {
    expect(ControlArgumentSchema.fromJson(fullSchema.toJson()), fullSchema);
  });

  test('toJson omits null and empty optional fields', () {
    const minimal = ControlArgumentSchema(
      name: 'count',
      label: 'Paquetes',
      type: ControlArgumentType.integer,
    );

    expect(minimal.toJson(), {
      'name': 'count',
      'label': 'Paquetes',
      'type': 'int',
      'required': false,
    });
    expect(ControlArgumentSchema.fromJson(minimal.toJson()), minimal);
  });

  test('fromJson defaults optional fields when absent', () {
    final schema = ControlArgumentSchema.fromJson({
      'name': 'extra',
      'label': 'Argumentos extra',
      'type': 'string',
    });

    expect(schema.required, isFalse);
    expect(schema.defaultValue, isNull);
    expect(schema.choices, isEmpty);
    expect(schema.min, isNull);
    expect(schema.max, isNull);
  });

  test('fromJson tolerates malformed optional fields', () {
    final schema = ControlArgumentSchema.fromJson({
      'name': 'count',
      'label': 'Paquetes',
      'type': 'int',
      'required': 'yes',
      'default': 3,
      'choices': ['a', 7, 'b'],
      'min': '1',
      'max': 10.5,
    });

    expect(schema.required, isFalse);
    expect(schema.defaultValue, 3);
    expect(schema.choices, ['a', 'b']);
    expect(schema.min, isNull);
    expect(schema.max, isNull);
  });

  test('fromJson ignores a non-list choices field', () {
    final schema = ControlArgumentSchema.fromJson({
      'name': 'mode',
      'label': 'Modo',
      'type': 'enum',
      'choices': 'fast',
    });

    expect(schema.choices, isEmpty);
  });

  test('fromJson throws when name, label or type is missing', () {
    expect(
      () => ControlArgumentSchema.fromJson({
        'label': 'Sin nombre',
        'type': 'string',
      }),
      throwsFormatException,
    );
    expect(
      () => ControlArgumentSchema.fromJson({
        'name': 'sin_label',
        'type': 'string',
      }),
      throwsFormatException,
    );
    expect(
      () => ControlArgumentSchema.fromJson({'name': 'sin_tipo', 'label': 'X'}),
      throwsFormatException,
    );
  });

  test('fromJson throws on unknown argument types', () {
    expect(
      () => ControlArgumentSchema.fromJson({
        'name': 'bad',
        'label': 'Bad',
        'type': 'float',
      }),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('unknown_argument_type'),
        ),
      ),
    );
  });

  test('equality includes every field', () {
    final copy = ControlArgumentSchema.fromJson(fullSchema.toJson());

    expect(copy, fullSchema);
    expect(copy.hashCode, fullSchema.hashCode);
    expect(copy.props, fullSchema.props);
    expect(
      const ControlArgumentSchema(
        name: 'target',
        label: 'Objetivo (IP o CIDR)',
        type: ControlArgumentType.enumeration,
        required: true,
      ),
      isNot(fullSchema),
    );
  });
}
