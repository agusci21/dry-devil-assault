/// Perfiles de esfuerzo que el asistente ofrece para un trabajo de hashcat.
///
/// El perfil fija el `-w` (workload) y si se usa `-O` (kernel optimizado),
/// además de las reglas empaquetadas. No fija `-n`/`-u`: son específicos del
/// backend y no son fiables con selección manual de dispositivo.
enum HashcatEffortProfile {
  light(
    id: 'light',
    label: 'Ligero',
    description:
        'Bajo consumo y temperatura; cobertura básica. Ideal para equipos '
        'lentos o pruebas rápidas.',
    workloadProfile: 1,
    optimizedKernel: true,
    ruleIds: ['basic'],
  ),
  balanced(
    id: 'balanced',
    label: 'Equilibrado',
    description:
        'Consumo moderado y la misma cobertura básica; la opción recomendada '
        'para la mayoría de capturas.',
    workloadProfile: 2,
    optimizedKernel: true,
    ruleIds: ['basic'],
  ),
  intense(
    id: 'intense',
    label: 'Intenso',
    description: 'Añade los años al diccionario; más candidatos.',
    workloadProfile: 3,
    optimizedKernel: false,
    ruleIds: ['basic', 'years'],
  ),
  maximum(
    id: 'maximum',
    label: 'Máximo',
    description:
        'Combinaciones de capitalización, año y símbolo; cobertura '
        'máxima a costa de velocidad.',
    workloadProfile: 4,
    optimizedKernel: false,
    ruleIds: ['combo'],
  );

  const HashcatEffortProfile({
    required this.id,
    required this.label,
    required this.description,
    required this.workloadProfile,
    required this.optimizedKernel,
    required this.ruleIds,
  });

  final String id;
  final String label;
  final String description;

  /// Valor del flag `-w` (1-4).
  final int workloadProfile;

  /// Activa el flag `-O` (kernel optimizado).
  final bool optimizedKernel;

  /// Ids de reglas de `HashcatRuleCatalog` que se pasan con `-r`.
  final List<String> ruleIds;

  /// Intervalo de refresco de estado durante la ejecución.
  int get statusTimerSeconds => 2;

  /// Resuelve un perfil persistido de forma tolerante.
  ///
  /// Acepta mayúsculas y espacios sobrantes; cualquier valor vacío o
  /// desconocido cae en [HashcatEffortProfile.balanced].
  static HashcatEffortProfile fromId(String? id) {
    final normalized = id?.trim().toLowerCase() ?? '';
    for (final profile in values) {
      if (profile.id == normalized) return profile;
    }
    return balanced;
  }
}
