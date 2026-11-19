/// Entrada de `IBundleService.read`.
final class ReadBundleInput {
  const ReadBundleInput({required this.path, this.passphrase, this.extractDir});

  /// Ruta del `.ddshare` a leer.
  final String path;

  /// Contraseña del envelope. Obligatoria (no vacía) si el paquete está
  /// cifrado; se ignora en un paquete plano.
  final String? passphrase;

  /// Directorio donde se extrae el contenido. Si es `null` o vacío se usa
  /// `workPath/<bundleId>` del directorio de trabajo del intercambio.
  final String? extractDir;
}
