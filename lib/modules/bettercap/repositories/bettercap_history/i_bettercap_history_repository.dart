import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/delete_run_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/read_runs_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';

/// Contrato de persistencia del historial de ejecuciones de Bettercap.
///
/// Serializa [BettercapRun] sobre `IBettercapStore`; nunca conoce Hive.
abstract interface class IBettercapHistoryRepository {
  /// Devuelve las ejecuciones válidas, de la más reciente a la más antigua.
  Future<Result<List<BettercapRun>>> read(ReadBettercapRunsQuery query);

  /// Inserta o reemplaza una ejecución por id y purga el exceso a 50.
  Future<Result<void>> save(SaveBettercapRunQuery query);

  /// Borra una ejecución por id.
  Future<Result<void>> delete(DeleteBettercapRunQuery query);
}
