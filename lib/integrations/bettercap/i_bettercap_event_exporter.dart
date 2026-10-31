import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';

/// Destino de escritura de la exportación JSONL.
///
/// Es el límite de I/O del exportador y permite inyectar un sink falso en los
/// tests sin abrir archivos reales.
abstract interface class IBettercapExportSink {
  void write(List<int> bytes);

  Future<void> flush();

  Future<void> close();
}

/// Handle de una exportación ya abierta.
abstract interface class IBettercapEventExporterHandle {
  /// Ruta absoluta del archivo `.jsonl`.
  String get path;

  /// Bytes UTF-8 escritos (sin contar intentos rechazados).
  int get bytesWritten;

  /// Se alcanzó el tope y se dejaron de escribir eventos.
  bool get isTruncated;

  /// Primer error de escritura/flush, si lo hubo. No se lanza al llamador.
  AppError? get error;

  /// Añade una línea JSON cruda. No lanza: los fallos quedan en [error].
  void add(String rawJson);

  /// Fuerza el volcado del buffer.
  Future<void> flush();

  /// Cancela el flush periódico, vuelca y cierra. Idempotente.
  Future<void> close();
}

/// Exportador opt-in de eventos a `<directorio>/<runId>.jsonl`.
abstract interface class IBettercapEventExporter {
  /// Crea el directorio (`0750`) y el archivo (`0600`) y devuelve su handle.
  Future<Result<IBettercapEventExporterHandle>> open({
    required String runId,
    required String directory,
  });
}
