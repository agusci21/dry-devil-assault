/// Persistencia de ejecuciones y últimos ajustes del módulo Bettercap.
///
/// La interfaz solo mueve documentos JSON-like; el repositorio del historial es
/// quien serializa las entidades de dominio.
abstract interface class IBettercapStore {
  /// Guarda una ejecución bajo `run_<id>`.
  Future<void> writeRun(Map<String, dynamic> run);

  /// Devuelve las ejecuciones guardadas (ignora documentos corruptos).
  Future<List<Map<String, dynamic>>> readRuns();

  /// Borra una ejecución por id (`abc`) o por clave completa (`run_abc`).
  Future<void> deleteRun(String id);

  /// Guarda el último plan saneado bajo `config`.
  Future<void> writeSettings(Map<String, dynamic> settings);

  /// Devuelve la configuración guardada o `null` si no existe o está corrupta.
  Future<Map<String, dynamic>?> readSettings();
}
