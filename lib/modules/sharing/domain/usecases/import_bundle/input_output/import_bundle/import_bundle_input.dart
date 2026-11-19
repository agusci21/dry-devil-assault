/// Entrada de `ImportBundle`: el `.ddshare` a importar y su contraseña.
///
/// La lectura, validación y extracción quedan en `IBundleService`; el caso de
/// uso decide qué se materializa en el historial local.
final class ImportBundleInput {
  const ImportBundleInput({required this.path, this.passphrase});

  /// Ruta del paquete `.ddshare`.
  final String path;

  /// Contraseña del envelope; obligatoria (no vacía) si el paquete está
  /// cifrado y se ignora si es plano.
  final String? passphrase;
}
