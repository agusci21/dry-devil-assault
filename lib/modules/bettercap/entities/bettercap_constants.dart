/// Límites y valores por defecto del módulo Bettercap.
///
/// Todos son constantes puras: no dependen de Flutter ni de la plataforma. Los
/// topes de memoria están pensados para la Pi Zero 2 W (512 MB).
abstract final class BettercapConstants {
  /// Máximo de objetivos seleccionables en un plan.
  static const int maxTargets = 16;

  /// Máximo de hosts conservados en memoria.
  static const int maxHosts = 512;

  /// Capacidad del buffer FIFO de eventos.
  static const int eventsCapacity = 500;

  /// Eventos visibles por ventana de render.
  static const int eventsVisibleWindow = 120;

  /// Caracteres máximos de un evento en la línea de la vista cruda.
  static const int eventRawMax = 2048;

  /// Caracteres máximos conservados del JSON de un evento (y su detalle).
  static const int eventDetailMax = 4096;

  /// Máximo de tags distintos contabilizados; el resto cae en [othersTag].
  static const int maxTags = 32;

  /// Etiqueta usada para agrupar los tags que exceden [maxTags].
  static const String othersTag = 'otros';

  /// Máximo de entradas de `meta` mostradas/parseadas por host.
  static const int maxMeta = 8;

  /// Máximo de ejecuciones conservadas en el historial.
  static const int historyLimit = 50;

  /// Segundos que dura un descubrimiento de hosts.
  static const int discoverySeconds = 15;

  /// Duración por defecto de un plan, en minutos. `0` = sin límite.
  static const int defaultPlanMinutes = 0;

  /// Duración mínima de un plan, en minutos. `0` = sin límite.
  static const int minPlanMinutes = 0;

  /// Duraciones ofrecidas por el selector táctil, en minutos.
  static const List<int> planDurationPresets = [
    0,
    1,
    2,
    5,
    10,
    20,
    30,
    45,
    60,
    120,
    180,
    240,
    360,
    480,
    720,
  ];

  /// Versión mínima soportada del binario `bettercap`.
  static const String minVersion = '2.30.0';

  /// Sufijo que marca un texto recortado para render.
  static const String truncatedSuffix = '…[truncado]';

  /// Tope del archivo de exportación JSONL (5 MiB).
  static const int exportMaxBytes = 5 * 1024 * 1024;

  /// Tope de la respuesta de un comando conservada en memoria.
  static const int commandResponseMax = 4096;

  /// Líneas de proceso conservadas por stream.
  static const int processLines = 50;

  /// Claves conservadas para deduplicar el polling de respaldo del WS.
  static const int eventsDedupWindow = 200;

  /// Intervalo de batching de eventos hacia la UI.
  static const Duration eventBatchInterval = Duration(milliseconds: 250);

  /// Intervalo del polling de respaldo cuando el WebSocket falla.
  static const Duration eventsPollInterval = Duration(seconds: 2);

  /// Cadencia mínima de la ayuda Nmap en segundo plano.
  static const Duration nmapAssistInterval = Duration(seconds: 60);

  /// Intervalo de sondeo de readiness del motor.
  static const Duration readinessInterval = Duration(milliseconds: 250);

  /// Espera tras `pkill -INT` antes de rendirse con un huérfano.
  static const Duration orphanWait = Duration(seconds: 3);

  /// Pulsación sostenida para acciones destructivas (`Mantener para iniciar`).
  static const Duration holdToStart = Duration(milliseconds: 1500);
}
