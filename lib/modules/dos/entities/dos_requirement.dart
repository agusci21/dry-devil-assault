/// Capability or configuration a technique needs before it can run.
enum DosRequirement {
  root(label: 'Root'),
  interface(label: 'Interfaz'),
  monitorMode(label: 'Modo monitor'),
  spoofing(label: 'Spoofing'),
  url(label: 'URL'),
  bssid(label: 'BSSID');

  const DosRequirement({required this.label});

  final String label;
}
