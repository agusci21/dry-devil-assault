import 'package:equatable/equatable.dart';

/// Disponibilidad detectada de una herramienta de auditoría de router.
final class RouterToolAvailability extends Equatable {
  const RouterToolAvailability({
    required this.installed,
    this.executablePath,
    this.detail,
  });

  /// La herramienta (o todos sus ejecutables) está presente.
  final bool installed;

  /// Ruta del primer ejecutable encontrado.
  final String? executablePath;

  /// Detalle legible sobre la detección.
  final String? detail;

  @override
  List<Object?> get props => [installed, executablePath, detail];
}
