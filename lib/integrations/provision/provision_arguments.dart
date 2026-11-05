/// Opciones de línea de comandos de `dry_devil_provision`.
///
/// El parseo es tolerante: nunca lanza excepciones por uso inválido. Ante
/// cualquier problema deja [error] con un mensaje legible y conserva los
/// valores por defecto para que el llamador pueda decidir cómo informarlo.
final class ProvisionArguments {
  const ProvisionArguments({
    required this.dataDir,
    this.enableRemote = false,
    this.disableRemote = false,
    this.printToken = false,
    this.help = false,
    this.error,
  });

  /// Directorio de datos de Hive.
  final String dataDir;

  /// Activa la API de control remoto por WiFi.
  final bool enableRemote;

  /// Desactiva la API de control remoto por WiFi sin borrar el token.
  final bool disableRemote;

  /// Imprime el token por stdout en lugar de solo escribir el resumen.
  final bool printToken;

  /// Solicita la ayuda de uso.
  final bool help;

  /// Mensaje de error de uso; `null` cuando los argumentos son válidos.
  final String? error;

  /// Parsea [args] sin lanzar excepciones.
  ///
  /// [defaultDataDir] se usa cuando no se especifica `--data-dir`.
  factory ProvisionArguments.parse(
    List<String> args, {
    required String defaultDataDir,
  }) {
    var dataDir = defaultDataDir;
    var enableRemote = false;
    var disableRemote = false;
    var printToken = false;
    var help = false;
    String? error;

    for (var index = 0; index < args.length; index++) {
      switch (args[index]) {
        case '--data-dir':
          if (index + 1 >= args.length) {
            error ??= '--data-dir necesita una ruta';
          } else if (args[index + 1].trim().isEmpty ||
              args[index + 1].startsWith('--')) {
            error ??= '--data-dir necesita una ruta';
          } else {
            dataDir = args[++index];
          }
        case '--enable-remote':
          enableRemote = true;
        case '--disable-remote':
          disableRemote = true;
        case '--print-token':
          printToken = true;
        case '--help' || '-h':
          help = true;
        default:
          error ??= 'opción desconocida: ${args[index]}';
      }
    }

    if (enableRemote && disableRemote) {
      error ??= '--enable-remote y --disable-remote son mutuamente excluyentes';
    }

    return ProvisionArguments(
      dataDir: dataDir,
      enableRemote: enableRemote,
      disableRemote: disableRemote,
      printToken: printToken,
      help: help,
      error: error,
    );
  }
}
