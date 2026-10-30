/// Comprueba si un restore nativo de hashcat puede reanudarse.
abstract final class HashcatRestoreParser {
  /// Cabecera que escribe hashcat en el archivo `.restore`.
  static const String header = r'#$#';

  /// Devuelve `false` para contenido nulo, vacío o que no parezca un restore.
  static bool isResumable(String? content) {
    if (content == null) return false;
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    if (!trimmed.startsWith(header)) return false;
    return trimmed.toLowerCase().contains('session');
  }
}
