/// Técnicas de auditoría que puede activar un plan Bettercap.
///
/// El [id] es el nombre del módulo de Bettercap y se usa tal cual en los
/// comandos (`arp.spoof`, `net.sniff`, …). [label] y [description] son textos
/// de UI en español.
enum BettercapTechnique {
  arpSpoof(
    'arp.spoof',
    'ARP spoof',
    'Envenena ARP para situarse entre los objetivos y su gateway.',
  ),
  arpBan(
    'arp.ban',
    'ARP ban',
    'Corta la conectividad de los objetivos: quedan aislados de su gateway.',
  ),
  netSniff(
    'net.sniff',
    'Sniff',
    'Captura y analiza el tráfico que atraviesa la interfaz.',
  ),
  dnsSpoof(
    'dns.spoof',
    'DNS spoof',
    'Responde consultas DNS de los dominios permitidos.',
  ),
  httpProxy(
    'http.proxy',
    'Proxy HTTP',
    'Intercepta y redirige el tráfico HTTP.',
  ),
  httpsProxy(
    'https.proxy',
    'Proxy HTTPS',
    'Intercepta el tráfico HTTPS con SSL stripping opcional.',
  );

  const BettercapTechnique(this.id, this.label, this.description);

  /// Nombre del módulo Bettercap (`arp.spoof`).
  final String id;

  /// Etiqueta corta para la tarjeta de selección.
  final String label;

  /// Explicación de una línea para la tarjeta.
  final String description;

  /// Nombre estable usado en JSON/Hive (`arpSpoof`).
  String get wireName => name;

  /// Indica que la técnica interfiere con la conectividad de los objetivos.
  bool get isDangerous =>
      this == BettercapTechnique.arpSpoof || this == BettercapTechnique.arpBan;

  /// Indica que la técnica necesita un gateway para operar.
  bool get requiresGateway =>
      this == BettercapTechnique.arpSpoof || this == BettercapTechnique.arpBan;

  /// Busca una técnica por [id] de módulo o por nombre de enum.
  ///
  /// Tolera mayúsculas y espacios; devuelve `null` si no se reconoce.
  static BettercapTechnique? fromId(String? id) {
    final value = id?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    for (final technique in values) {
      if (technique.id == value || technique.name.toLowerCase() == value) {
        return technique;
      }
    }
    return null;
  }

  /// Parsea una colección heterogénea, descartando valores desconocidos.
  static Set<BettercapTechnique> parseAll(Iterable<Object?>? raw) {
    if (raw == null) return const {};
    final result = <BettercapTechnique>{};
    for (final value in raw) {
      final technique = fromId(value?.toString());
      if (technique != null) result.add(technique);
    }
    return result;
  }

  /// Técnicas ordenadas por el orden declarado (determinista para los tests).
  static List<BettercapTechnique> ordered(
    Iterable<BettercapTechnique> techniques,
  ) {
    final selected = techniques.toSet();
    return [
      for (final technique in values)
        if (selected.contains(technique)) technique,
    ];
  }

  /// Identificadores de módulo en orden declarado.
  static List<String> idsOf(Iterable<BettercapTechnique> techniques) {
    return [for (final technique in ordered(techniques)) technique.id];
  }
}
