import 'package:equatable/equatable.dart';

/// Regla de hashcat empaquetada como asset de la aplicación.
///
/// El `fileName` es relativo a `assets/hashcat/rules/`; el repositorio lo
/// resuelve con el bundle de assets antes de pasarlo a hashcat.
final class HashcatRule extends Equatable {
  const HashcatRule({
    required this.id,
    required this.fileName,
    required this.label,
    required this.description,
  });

  final String id;
  final String fileName;
  final String label;
  final String description;

  @override
  List<Object?> get props => [id, fileName, label, description];
}

/// Catálogo estático de las reglas incluidas en la app.
abstract final class HashcatRuleCatalog {
  static const HashcatRule basic = HashcatRule(
    id: 'basic',
    fileName: 'dd_basic.rule',
    label: 'Básicas',
    description: 'Sufijos, prefijos, mayúsculas y sustituciones frecuentes.',
  );

  static const HashcatRule years = HashcatRule(
    id: 'years',
    fileName: 'dd_years.rule',
    label: 'Años',
    description: 'Añade los años 1990-2030 al final de cada candidato.',
  );

  static const HashcatRule ssidSuffix = HashcatRule(
    id: 'ssidSuffix',
    fileName: 'dd_ssid_suffix.rule',
    label: 'Sufijos de SSID',
    description: 'Variantes típicas construidas a partir del SSID objetivo.',
  );

  static const HashcatRule leet = HashcatRule(
    id: 'leet',
    fileName: 'dd_leet.rule',
    label: 'Leet',
    description: 'Sustituciones leet habituales (a→@, e→3, i→1, o→0).',
  );

  static const HashcatRule combo = HashcatRule(
    id: 'combo',
    fileName: 'dd_combo.rule',
    label: 'Combinaciones',
    description: 'Capitalización con año y símbolo en una sola variante.',
  );

  static const List<HashcatRule> all = [
    basic,
    years,
    ssidSuffix,
    leet,
    combo,
  ];

  /// Devuelve la regla con [id] o `null` si no pertenece al catálogo.
  static HashcatRule? byId(String id) {
    for (final rule in all) {
      if (rule.id == id) return rule;
    }
    return null;
  }

  /// Regla segura cuando una selección persistida ya no existe.
  static const HashcatRule fallback = basic;
}
