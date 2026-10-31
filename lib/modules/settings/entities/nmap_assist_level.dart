/// How much Nmap assistance the Bettercap module may use.
///
/// The level is persisted as an [int] so newer values can be added without
/// breaking older documents. Unknown or missing values fall back to
/// [defaultLevel] instead of failing the boot.
enum NmapAssistLevel {
  off(
    value: 0,
    label: 'Sin ayuda Nmap',
    description: 'Solo descubrimiento nativo de Bettercap.',
  ),
  pingSweep(
    value: 1,
    label: 'Nivel 1 · Ping sweep',
    description: 'Ping sweep + DNS inverso. Requisito: nmap. Coste: bajo.',
  ),
  deepNames(
    value: 2,
    label: 'Nivel 2 · NetBIOS/mDNS',
    description:
        'NetBIOS/mDNS por host sin nombre. Requisito: nmap. '
        'Coste: alto; máx. 16 hosts.',
  );

  const NmapAssistLevel({
    required this.value,
    required this.label,
    required this.description,
  });

  /// Level used when nothing has been persisted yet.
  static const NmapAssistLevel defaultLevel = NmapAssistLevel.pingSweep;

  /// Persisted numeric value.
  final int value;

  /// Short label shown in the settings UI.
  final String label;

  /// Longer explanation shown in the settings UI.
  final String description;

  /// Resolves the level whose [value] matches [value].
  ///
  /// Returns [defaultLevel] for `null` or out-of-range values.
  static NmapAssistLevel fromValue(int? value) {
    for (final level in NmapAssistLevel.values) {
      if (level.value == value) return level;
    }
    return defaultLevel;
  }
}
