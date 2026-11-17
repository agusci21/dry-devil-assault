import 'package:equatable/equatable.dart';

/// Tipo de argumento de una acción del catálogo de control.
///
/// El nombre Dart es descriptivo (`integer`, `boolean`, `enumeration`) y
/// [wireName] es el que viaja por NDJSON (`int`, `bool`, `enum`, `mac`).
enum ControlArgumentType {
  string('string'),
  integer('int'),
  boolean('bool'),
  enumeration('enum'),
  mac('mac');

  const ControlArgumentType(this.wireName);

  /// Nombre del tipo en el protocolo v1.
  final String wireName;

  /// Resuelve un tipo aceptando tanto el [wireName] como el nombre Dart.
  ///
  /// Devuelve `null` si el valor no corresponde a ningún tipo conocido.
  static ControlArgumentType? fromWireName(String value) {
    for (final type in values) {
      if (type.wireName == value || type.name == value) return type;
    }
    return null;
  }
}

/// Esquema de un argumento que acepta una acción del catálogo.
///
/// Es el contrato que la Pi publica en `catalog` para que el cliente sepa qué
/// mandar en `execute`. [ControlArgumentSchema.fromJson] es tolerante con los
/// campos opcionales; solo rechaza los obligatorios (`name`, `label`, `type`)
/// y los tipos desconocidos.
final class ControlArgumentSchema extends Equatable {
  const ControlArgumentSchema({
    required this.name,
    required this.label,
    required this.type,
    this.required = false,
    this.defaultValue,
    this.choices = const [],
    this.min,
    this.max,
  });

  /// Nombre con el que el argumento viaja en `execute.arguments`.
  final String name;

  /// Etiqueta legible para la UI.
  final String label;

  /// Tipo del argumento.
  final ControlArgumentType type;

  /// Si el cliente debe enviarlo sí o sí.
  final bool required;

  /// Valor por defecto; `null` significa "sin default".
  final Object? defaultValue;

  /// Valores admitidos cuando [type] es [ControlArgumentType.enumeration].
  final List<String> choices;

  /// Cota inferior (solo para [ControlArgumentType.integer]).
  final int? min;

  /// Cota superior (solo para [ControlArgumentType.integer]).
  final int? max;

  /// Serializa omitiendo los campos nulos o vacíos.
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'label': label,
      'type': type.wireName,
      'required': required,
      if (defaultValue != null) 'default': defaultValue,
      if (choices.isNotEmpty) 'choices': choices,
      if (min != null) 'min': min,
      if (max != null) 'max': max,
    };
  }

  /// Parsea un esquema del protocolo.
  ///
  /// Lanza [FormatException] únicamente si falta `name`, `label` o `type`, o si
  /// el tipo no es conocido. El llamador (servicio/repositorio) convierte esa
  /// excepción en un `AppError`.
  factory ControlArgumentSchema.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final label = json['label'];
    final rawType = json['type'];
    if (name is! String || label is! String || rawType is! String) {
      throw const FormatException('missing_argument_field');
    }

    final type = ControlArgumentType.fromWireName(rawType);
    if (type == null) {
      throw FormatException('unknown_argument_type: $rawType');
    }

    final rawRequired = json['required'];
    final rawChoices = json['choices'];
    final rawMin = json['min'];
    final rawMax = json['max'];

    return ControlArgumentSchema(
      name: name,
      label: label,
      type: type,
      required: rawRequired is bool ? rawRequired : false,
      defaultValue: json['default'],
      choices: rawChoices is List
          ? [
              for (final choice in rawChoices)
                if (choice is String) choice,
            ]
          : const [],
      min: rawMin is int ? rawMin : null,
      max: rawMax is int ? rawMax : null,
    );
  }

  @override
  List<Object?> get props => [
    name,
    label,
    type,
    required,
    defaultValue,
    choices,
    min,
    max,
  ];
}
