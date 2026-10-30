import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Límite de recursos de hashcat: reglas empaquetadas y diccionarios.
abstract interface class IHashcatResources {
  /// Nombre del diccionario incluido que se copia a `<resources>/wordlists/`.
  static const String bundledWordlistFileName = 'dd_common.txt';

  /// Copia las reglas empaquetadas a `<resources>/rules/<file>` y devuelve sus
  /// rutas absolutas en el mismo orden que [fileNames].
  ///
  /// Si un asset no existe se lanza `FlutterError`; el repositorio lo mapea a
  /// un `AppError`. Un archivo ya sincronizado con el mismo contenido no se
  /// reescribe para ahorrar escrituras en la tarjeta SD.
  Future<List<String>> syncRules(List<String> fileNames);

  /// Diccionarios `.txt` encontrados en las rutas del sistema y en
  /// [customDirectory]. Los directorios inexistentes se ignoran.
  Future<List<HashcatWordlist>> listWordlists({String? customDirectory});

  /// Escribe un candidato por línea en el diccionario del trabajo y devuelve
  /// su ruta absoluta.
  Future<String> writeSsidWordlist(String jobId, List<String> candidates);
}
