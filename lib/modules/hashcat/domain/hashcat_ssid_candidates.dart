/// Generador determinista de candidatos a partir de los SSID objetivo.
///
/// El resultado alimenta el diccionario `candidates.txt` cuando el operador
/// elige **SSID del objetivo**. No usa I/O ni aleatoriedad.
abstract final class HashcatSsidCandidates {
  /// Sufijos numéricos y simbólicos habituales en claves WPA.
  static const List<String> suffixes = [
    '1',
    '12',
    '123',
    '1234',
    '!',
    '!!',
    '123!',
    '2024',
    '2025',
    '2026',
    '2024!',
  ];

  static const int firstYear = 1990;
  static const int lastYear = 2030;

  /// Lista de candidatos únicos, en el orden de generación.
  static List<String> generate(
    Iterable<String> ssids, {
    int maxCandidates = 2000,
  }) {
    final result = <String>[];
    final seen = <String>{};
    if (maxCandidates <= 0) return result;

    void add(String value) {
      if (result.length >= maxCandidates) return;
      final candidate = value.trim();
      if (candidate.isEmpty) return;
      if (seen.add(candidate)) result.add(candidate);
    }

    for (final raw in ssids) {
      final ssid = _sanitize(raw);
      if (ssid.isEmpty) continue;

      final bases = <String>{
        ssid,
        ssid.toLowerCase(),
        ssid.toUpperCase(),
        _capitalize(ssid),
      };
      if (ssid.contains('-') || ssid.contains('_') || ssid.contains(' ')) {
        final underscore = ssid.replaceAll(RegExp(r'[- ]+'), '_');
        final dash = ssid.replaceAll(RegExp(r'[ _]+'), '-');
        bases.add(underscore);
        bases.add(dash);
        bases.add(underscore.toLowerCase());
        bases.add(dash.toLowerCase());
      }

      for (final base in bases) {
        add(base);
        for (final suffix in suffixes) {
          add('$base$suffix');
        }
      }
      for (final base in [ssid, _capitalize(ssid)]) {
        for (var year = firstYear; year <= lastYear; year++) {
          add('$base$year');
        }
      }
    }
    return result;
  }

  static String _sanitize(String raw) =>
      raw.replaceAll(RegExp(r'[\r\n]+'), '').trim();

  static String _capitalize(String value) =>
      '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';
}
