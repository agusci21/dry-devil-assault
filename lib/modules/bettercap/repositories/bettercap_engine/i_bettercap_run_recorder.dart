import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';

/// Persiste una ejecución terminada en el historial.
///
/// El repositorio del motor llama a [record] una sola vez por ejecución; la
/// implementación concreta (Hive) vive fuera de este paso.
abstract interface class IBettercapRunRecorder {
  /// Guarda [run]. Un fallo no revierte la parada de red.
  Future<Result<void>> record(BettercapRun run);
}
