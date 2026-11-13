/// Operational risk shown before starting a DoS technique.
enum DosRisk {
  low(label: 'Bajo'),
  medium(label: 'Medio'),
  high(label: 'Alto');

  const DosRisk({required this.label});

  final String label;

  bool get isHigh => this == DosRisk.high;
}
