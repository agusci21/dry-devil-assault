import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';

/// Parser del potfile/outfile de hashcat (`hash:contraseña`).
///
/// Ignora líneas vacías y comentarios, conserva los `:` que forman parte de la
/// contraseña y deduplica por hash (la última aparición gana).
abstract final class HashcatPotfileParser {
  static List<HashcatFinding> parse(String content) {
    final byHash = <String, HashcatFinding>{};
    for (final rawLine in content.split('\n')) {
      final line = rawLine.endsWith('\r')
          ? rawLine.substring(0, rawLine.length - 1)
          : rawLine;
      if (line.isEmpty || line.startsWith('#')) continue;
      final separator = line.indexOf(':');
      if (separator < 0) {
        byHash[line] = HashcatFinding(hash: line, password: '');
        continue;
      }
      final hash = line.substring(0, separator).trim();
      if (hash.isEmpty) continue;
      byHash[hash] = HashcatFinding(
        hash: hash,
        password: line.substring(separator + 1),
      );
    }
    return byHash.values.toList();
  }
}
