/// High-level family of denial-of-service techniques.
///
/// [icon] is a semantic identifier (not a Flutter `IconData`) so the entity can
/// live outside the UI layer; the design system maps it to an actual icon.
enum DosFamily {
  transport(
    label: 'Transporte (L4)',
    icon: 'swap_vert',
    summary: 'Inunda TCP, UDP o ICMP a nivel de red.',
  ),
  application(
    label: 'Aplicación (L7)',
    icon: 'language',
    summary: 'Satura servicios HTTP con peticiones o conexiones lentas.',
  ),
  resource(
    label: 'Recursos',
    icon: 'memory',
    summary: 'Agota DHCP, ARP, la tabla MAC o las conexiones del objetivo.',
  ),
  wireless(
    label: 'Inalámbrico',
    icon: 'wifi',
    summary: 'Deauth, auth y beacon flood sobre una interfaz en modo monitor.',
  ),
  amplification(
    label: 'Amplificación',
    icon: 'graphic_eq',
    summary: 'Reflection UDP con fuente spoofeada; riesgo alto.',
  );

  const DosFamily({
    required this.label,
    required this.icon,
    required this.summary,
  });

  final String label;
  final String icon;
  final String summary;
}
