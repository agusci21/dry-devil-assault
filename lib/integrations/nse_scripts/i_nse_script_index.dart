import 'package:equatable/equatable.dart';

/// Coincidencia de un script NSE con una CVE consultada.
///
/// [scriptId] es el nombre del archivo sin la extensión `.nse` (el identificador
/// que acepta `nmap --script`); [path] es la ruta absoluta del script.
final class NseScriptMatch extends Equatable {
  const NseScriptMatch({
    required this.scriptId,
    required this.path,
    this.description,
  });

  final String scriptId;
  final String path;
  final String? description;

  @override
  List<Object?> get props => [scriptId, path, description];
}

/// Índice local de scripts NSE para descubrir cobertura de una CVE.
abstract interface class INseScriptIndex {
  /// Devuelve los scripts de `/usr/share/nmap/scripts` que mencionan [cve].
  ///
  /// Busca la CVE sin distinguir mayúsculas tanto en el contenido como en el
  /// nombre normalizado del archivo (`cve2017-5638` / `cve20175638`). Un
  /// directorio ausente o ilegible produce una lista vacía, nunca una excepción.
  Future<List<NseScriptMatch>> searchCve(String cve);
}
