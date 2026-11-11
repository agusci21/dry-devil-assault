// SPDX-License-Identifier: AGPL-3.0-or-later

/// Perfil de detección que rellena el plan de vulnerabilidades.
///
/// El perfil es una ayuda, no una jaula: después de aplicarlo el operador puede
/// agregar, quitar o reordenar herramientas como en un plan manual.
enum VulnScanProfile {
  quick(
    label: 'Rápido',
    description: 'Nuclei y Nmap sobre los puertos ya conocidos.',
  ),
  web(label: 'Web', description: 'Sondeo web, Nuclei, Nikto y Wapiti.'),
  deep(
    label: 'Profundo',
    description:
        'Sondeo web, Nuclei con todas las severidades, Nikto, Wapiti y '
        'Nmap vuln+vulners sobre los puertos abiertos.',
  ),
  openVas(
    label: 'OpenVAS',
    description: 'Escaneo remoto completo, si OpenVAS está configurado.',
  );

  const VulnScanProfile({required this.label, required this.description});

  final String label;
  final String description;
}
