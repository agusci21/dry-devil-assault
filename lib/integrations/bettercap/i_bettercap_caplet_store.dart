/// Caplet temporal de una sesión del motor Bettercap.
///
/// Solo expone la ruta y una función de borrado: el contenido (que incluye las
/// credenciales de la API) nunca se conserva ni se registra en logs.
final class BettercapCaplet {
  const BettercapCaplet({required this.path, required this.delete});

  /// Ruta absoluta del caplet escrito en disco.
  final String path;

  /// Borra el caplet y su directorio; es idempotente y best-effort.
  final Future<void> Function() delete;

  @override
  String toString() => 'BettercapCaplet($path)';
}

/// Escribe el caplet temporal con el que arranca el motor.
///
/// El nombre del spec es [ICapletStore]; se mantiene también el alias
/// [IBettercapCapletStore] para que la integración sea autoexplicativa.
abstract interface class ICapletStore {
  /// Crea un directorio temporal privado y escribe [content] en `engine.cap`.
  Future<BettercapCaplet> write(String content);
}

/// Alias de [ICapletStore] usado por este módulo de integración.
typedef IBettercapCapletStore = ICapletStore;
