/// Pasos del asistente táctil de Hashcat.
///
/// La navegación es secuencial: [next] devuelve `null` en el último paso y
/// [previous] devuelve `null` en el primero.
enum HashcatWizardStep {
  hashSource(label: 'Hash'),
  profile(label: 'Perfil'),
  dictionary(label: 'Diccionario'),
  rules(label: 'Reglas'),
  device(label: 'Dispositivo'),
  advanced(label: 'Avanzado'),
  review(label: 'Revisar');

  const HashcatWizardStep({required this.label});

  final String label;

  /// Paso siguiente, o `null` si este es el último.
  HashcatWizardStep? get next {
    final nextIndex = index + 1;
    return nextIndex < values.length ? values[nextIndex] : null;
  }

  /// Paso anterior, o `null` si este es el primero.
  HashcatWizardStep? get previous {
    final previousIndex = index - 1;
    return previousIndex >= 0 ? values[previousIndex] : null;
  }
}
