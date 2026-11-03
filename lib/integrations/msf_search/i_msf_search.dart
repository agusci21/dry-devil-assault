import 'package:equatable/equatable.dart';

/// Módulo de Metasploit que declara cobertura para una CVE.
final class MsfModuleMatch extends Equatable {
  const MsfModuleMatch({required this.modulePath, this.label, this.rank});

  /// Ruta completa del módulo (`exploit/...`, `auxiliary/...`, `post/...`, …).
  final String modulePath;

  /// Descripción corta tomada de la tabla de `search`.
  final String? label;

  /// Ranking reportado por Metasploit (`excellent`, `great`, `normal`, …).
  final String? rank;

  @override
  List<Object?> get props => [modulePath, label, rank];
}

/// Búsqueda dinámica de módulos de Metasploit por CVE.
abstract interface class IMsfSearch {
  /// Ejecuta `msfconsole -q -x "search cve:<cve>; exit -y"` y parsea la tabla.
  ///
  /// La CVE se valida antes de usarse y se pasa como parte de un único argumento,
  /// sin shell. Si `msfconsole` falta, falla o supera [timeout], devuelve una
  /// lista vacía; nunca lanza ni deja el proceso colgado.
  Future<List<MsfModuleMatch>> searchCve(
    String cve, {
    Duration timeout = const Duration(seconds: 90),
  });
}
