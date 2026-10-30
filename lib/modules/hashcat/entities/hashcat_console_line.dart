import 'package:equatable/equatable.dart';

/// Una línea del log en vivo de un trabajo de hashcat.
///
/// [isError] distingue stdout de stderr para que la UI pueda pintarlas con
/// estilos distintos sin inspeccionar el texto.
final class HashcatConsoleLine extends Equatable {
  const HashcatConsoleLine({required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  List<Object?> get props => [text, isError];
}
