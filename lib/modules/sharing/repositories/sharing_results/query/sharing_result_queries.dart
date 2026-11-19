import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';

/// Fusiona un lote de resultados por `hashKey`.
final class MergeResultsCommand {
  const MergeResultsCommand({required this.results});

  final List<CrackedNetwork> results;
}

/// Lee los resultados más recientes, opcionalmente acotados por [limit].
final class FindAllResultsQuery {
  const FindAllResultsQuery({this.limit});

  final int? limit;
}

/// Lee solo los resultados cuyos `hashKey` están en [hashKeys].
final class FindResultsByHashKeysQuery {
  const FindResultsByHashKeysQuery({required this.hashKeys});

  final Set<String> hashKeys;
}

/// Contadores de una fusión de resultados.
///
/// `saved` son inserciones, `replaced` son reemplazos por un `crackedAt` más
/// reciente, `conflicts` son empates exactos conservando el existente y
/// `skipped` son entradas inválidas o más antiguas que el existente.
final class MergeResultsSummary {
  const MergeResultsSummary({
    this.saved = 0,
    this.replaced = 0,
    this.conflicts = 0,
    this.skipped = 0,
  });

  static const MergeResultsSummary empty = MergeResultsSummary();

  final int saved;
  final int replaced;
  final int conflicts;
  final int skipped;

  int get total => saved + replaced + conflicts + skipped;

  bool get isEmpty => total == 0;
}
