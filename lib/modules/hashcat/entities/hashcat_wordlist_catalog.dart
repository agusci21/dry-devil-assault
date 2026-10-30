import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Diccionarios disponibles más los candidatos derivados del SSID objetivo.
///
/// Los candidatos no se escriben a disco hasta que el operador confirma el
/// paso de diccionario, así que viajan como datos en lugar de como archivo.
final class HashcatWordlistCatalog extends Equatable {
  const HashcatWordlistCatalog({
    required this.wordlists,
    this.ssidCandidates = const [],
  });

  final List<HashcatWordlist> wordlists;
  final List<String> ssidCandidates;

  /// Número de candidatos generados a partir de los SSID.
  int get ssidCandidateCount => ssidCandidates.length;

  @override
  List<Object?> get props => [wordlists, ssidCandidates];
}
