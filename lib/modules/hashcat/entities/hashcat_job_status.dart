/// Ciclo de vida de un trabajo de hashcat.
///
/// [isActive] marca los estados que mantienen el proceso vivo (corriendo o
/// pausado); [isTerminal] marca los que ya no se pueden reanudar.
enum HashcatJobStatus {
  queued(label: 'En cola', isActive: false, isTerminal: false),
  running(label: 'Ejecutando', isActive: true, isTerminal: false),
  paused(label: 'Pausado', isActive: true, isTerminal: false),
  pausedThermal(
    label: 'Pausado por temperatura',
    isActive: true,
    isTerminal: false,
  ),
  completed(label: 'Completado', isActive: false, isTerminal: true),
  exhausted(label: 'Agotado', isActive: false, isTerminal: true),
  stopped(label: 'Detenido', isActive: false, isTerminal: true),
  failed(label: 'Fallido', isActive: false, isTerminal: true);

  const HashcatJobStatus({
    required this.label,
    required this.isActive,
    required this.isTerminal,
  });

  final String label;
  final bool isActive;
  final bool isTerminal;

  /// Resuelve un estado persistido; lo desconocido cae en [queued].
  static HashcatJobStatus fromName(Object? raw) {
    final name = _normalize(raw?.toString());
    for (final status in values) {
      if (_normalize(status.name) == name) return status;
    }
    return queued;
  }

  static String _normalize(String? value) =>
      (value ?? '').toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
}
