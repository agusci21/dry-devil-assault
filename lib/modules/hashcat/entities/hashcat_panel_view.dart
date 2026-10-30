/// Vistas de primer nivel del panel de Hashcat.
///
/// El asistente, el catálogo de hashes y el historial de trabajos comparten el
/// mismo panel; la navegación entre ellas vive en la barra superior. La entidad
/// no conoce Flutter: solo aporta la etiqueta que consume la UI.
enum HashcatPanelView {
  wizard(label: 'Asistente'),
  hashes(label: 'Hashes'),
  jobs(label: 'Jobs');

  const HashcatPanelView({required this.label});

  final String label;
}
