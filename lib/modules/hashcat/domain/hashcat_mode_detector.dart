/// Deduce el modo `-m` de hashcat a partir de la captura.
///
/// El módulo handshake ya entrega `.hc22000`/`.22000`; una captura `.cap` o
/// `.pcapng` se acepta aquí pero debe convertirse antes de ejecutar hashcat.
abstract final class HashcatModeDetector {
  /// Modo WPA (PMKID/EAPOL) de hashcat.
  static const int wpaMode = 22000;

  static const List<String> _supportedExtensions = [
    'hc22000',
    '22000',
    'cap',
    'pcapng',
  ];

  /// Devuelve [forced] si es positivo; en caso contrario, el modo por defecto.
  static int detect(String path, {int? forced}) {
    if (forced != null && forced > 0) return forced;
    if (isSupportedExtension(path)) return wpaMode;
    return wpaMode;
  }

  /// Indica si la extensión es una captura reconocida.
  static bool isSupportedExtension(String path) {
    return _supportedExtensions.contains(_extension(path));
  }

  static String _extension(String path) {
    final separator = path.lastIndexOf(RegExp(r'[/\\]'));
    final dot = path.lastIndexOf('.');
    if (dot <= separator || dot < 0) return '';
    return path.substring(dot + 1).toLowerCase();
  }
}
