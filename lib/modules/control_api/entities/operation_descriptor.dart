import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';

/// Acción ejecutable de un módulo del catálogo de control.
final class ControlActionDescriptor extends Equatable {
  const ControlActionDescriptor({
    required this.id,
    required this.label,
    this.arguments = const [],
  });

  /// Identificador de la acción, por ejemplo `scan`.
  final String id;

  /// Etiqueta legible para la UI.
  final String label;

  /// Argumentos aceptados, en orden de presentación.
  final List<ControlArgumentSchema> arguments;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'arguments': [for (final argument in arguments) argument.toJson()],
    };
  }

  /// Parsea una acción del protocolo.
  ///
  /// Lanza [FormatException] si falta `id` o `label`. Una lista `arguments`
  /// ausente o mal formada se interpreta como vacía; las entradas que no son
  /// objetos se descartan.
  factory ControlActionDescriptor.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final label = json['label'];
    if (id is! String || label is! String) {
      throw const FormatException('missing_action_field');
    }

    final rawArguments = json['arguments'];
    final arguments = <ControlArgumentSchema>[];
    if (rawArguments is List) {
      for (final raw in rawArguments) {
        if (raw is Map) {
          arguments.add(
            ControlArgumentSchema.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      }
    }

    return ControlActionDescriptor(id: id, label: label, arguments: arguments);
  }

  @override
  List<Object?> get props => [id, label, arguments];
}

/// Módulo del catálogo de control con sus acciones.
final class ControlModuleDescriptor extends Equatable {
  const ControlModuleDescriptor({
    required this.id,
    required this.label,
    this.actions = const [],
  });

  /// Identificador del módulo, por ejemplo `nmap`.
  final String id;

  /// Etiqueta legible para la UI.
  final String label;

  /// Acciones que expone el módulo.
  final List<ControlActionDescriptor> actions;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'actions': [for (final action in actions) action.toJson()],
    };
  }

  /// Parsea un módulo del protocolo.
  ///
  /// Lanza [FormatException] si falta `id` o `label`. Una lista `actions`
  /// ausente o mal formada se interpreta como vacía; las entradas que no son
  /// objetos se descartan.
  factory ControlModuleDescriptor.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final label = json['label'];
    if (id is! String || label is! String) {
      throw const FormatException('missing_module_field');
    }

    final rawActions = json['actions'];
    final actions = <ControlActionDescriptor>[];
    if (rawActions is List) {
      for (final raw in rawActions) {
        if (raw is Map) {
          actions.add(
            ControlActionDescriptor.fromJson(Map<String, dynamic>.from(raw)),
          );
        }
      }
    }

    return ControlModuleDescriptor(id: id, label: label, actions: actions);
  }

  @override
  List<Object?> get props => [id, label, actions];
}
