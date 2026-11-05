import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/field_control/entities/field_service.dart';

/// Estado inmutable de una función de campo.
///
/// Refleja el JSON que emite `<script> status --json`:
/// `{"installed":bool,"enabled":bool,"active":bool,"detail":string,...}`.
final class FieldServiceStatus extends Equatable {
  const FieldServiceStatus(
    this.service, {
    this.installed = false,
    this.enabled = false,
    this.active = false,
    this.detail = '',
    this.remainingSeconds = 0,
  });

  /// Función de campo a la que pertenece este estado.
  final FieldService service;

  /// El script y sus dependencias están instalados.
  final bool installed;

  /// La función está habilitada (por ejemplo, discoverable + agente).
  final bool enabled;

  /// La función está operativa en este momento.
  final bool active;

  /// Detalle legible emitido por el script.
  final String detail;

  /// Segundos restantes de una ventana temporizada (pareo).
  final int remainingSeconds;

  @override
  List<Object?> get props => [
    service,
    installed,
    enabled,
    active,
    detail,
    remainingSeconds,
  ];
}
