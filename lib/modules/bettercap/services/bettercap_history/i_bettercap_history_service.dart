import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_output.dart';

/// Casos de uso del historial de ejecuciones de Bettercap.
abstract interface class IBettercapHistoryService {
  /// Lista las ejecuciones guardadas, más recientes primero.
  Future<ListBettercapRunsOutput> listRuns(ListBettercapRunsInput input);

  /// Guarda una ejecución terminada.
  Future<SaveBettercapRunOutput> saveRun(SaveBettercapRunInput input);
}
