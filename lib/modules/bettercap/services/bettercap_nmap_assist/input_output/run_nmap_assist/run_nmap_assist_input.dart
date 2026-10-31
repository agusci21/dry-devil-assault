/// Entrada para la ayuda Nmap de Bettercap.
final class RunNmapAssistInput {
  const RunNmapAssistInput({
    required this.level,
    required this.subnet,
    this.unnamedIps = const [],
  });

  /// Nivel de ayuda: 1 = ping sweep con DNS inverso; 2 = además NetBIOS/mDNS
  /// para los hosts que siguen sin nombre.
  final int level;

  /// Subred a descubrir (CIDR, rango o lista separada por espacios).
  final String subnet;

  /// IPs detectadas por Bettercap que no tienen nombre. Solo se usan en el
  /// nivel 2 y se filtran contra el resultado del primer escaneo.
  final List<String> unnamedIps;
}
