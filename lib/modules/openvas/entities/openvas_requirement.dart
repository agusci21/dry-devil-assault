import 'package:equatable/equatable.dart';

/// Severidad de un requisito previo de OpenVAS.
///
/// [block] no impide lanzar la acción: la UI lo muestra como advertencia
/// fuerte (por ejemplo, Docker no instalado), pero la decisión final queda en
/// el operador.
enum OpenVasRequirementLevel { ok, warn, block }

/// Resultado de comprobar un requisito del entorno para OpenVAS.
final class OpenVasRequirement extends Equatable {
  const OpenVasRequirement({
    required this.id,
    required this.label,
    required this.level,
    required this.detail,
  });

  /// Identificador estable (inglés, snake_case): `docker`, `compose`, `arch`,
  /// `ram`, `disk`, `port`.
  final String id;

  /// Etiqueta para la UI (español).
  final String label;

  final OpenVasRequirementLevel level;

  /// Explicación para el operador (español).
  final String detail;

  @override
  List<Object?> get props => [id, label, level, detail];
}
