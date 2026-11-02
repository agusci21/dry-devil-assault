import 'package:equatable/equatable.dart';

/// Línea de log de un paso de auditoría, ya saneada de secretos.
final class RouterAuditLogLine extends Equatable {
  const RouterAuditLogLine({required this.text, this.isError = false});

  /// Texto mostrado; nunca contiene contraseñas.
  final String text;

  /// La línea proviene de un error o advertencia.
  final bool isError;

  @override
  List<Object?> get props => [text, isError];
}
