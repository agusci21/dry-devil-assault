import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/delete_run_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/read_runs_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';

/// Implementación de [IBettercapHistoryRepository] sobre [IBettercapStore].
///
/// Los documentos corruptos se ignoran (se cuentan y se loguean). El historial
/// se mantiene acotado a [BettercapConstants.historyLimit] en cada guardado.
final class BettercapHistoryRepository implements IBettercapHistoryRepository {
  BettercapHistoryRepository({
    required IBettercapStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final IBettercapStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<List<BettercapRun>>> read(ReadBettercapRunsQuery query) async {
    try {
      final documents = await _store.readRuns();
      final runs = _parse(
        documents,
        event: 'bettercap.history_corrupt_ignored',
      );
      runs.sort((a, b) => b.startedAt.compareTo(a.startedAt));

      final limit = _clampLimit(query.limit);
      return Success(List<BettercapRun>.unmodifiable(runs.take(limit)));
    } catch (error) {
      return _failure(
        'bettercap.history_load_failed',
        const GenericError(),
        details: '$error',
      );
    }
  }

  @override
  Future<Result<void>> save(SaveBettercapRunQuery query) async {
    try {
      await _store.writeRun(query.run.toJson());
      await _purge();
      _logger.info(
        'bettercap.history_saved',
        'Ejecución guardada en el historial.',
        data: <String, Object?>{'id': query.run.id},
      );
      return const Success<void>(null);
    } catch (error) {
      return _failure(
        'bettercap.history_save_failed',
        const GenericError(),
        details: '$error',
      );
    }
  }

  @override
  Future<Result<void>> delete(DeleteBettercapRunQuery query) async {
    try {
      await _store.deleteRun(query.id);
      _logger.info(
        'bettercap.history_deleted',
        'Ejecución eliminada del historial.',
        data: <String, Object?>{'id': query.id},
      );
      return const Success<void>(null);
    } catch (error) {
      return _failure(
        'bettercap.history_delete_failed',
        const GenericError(),
        details: '$error',
      );
    }
  }

  /// Elimina las ejecuciones más antiguas hasta quedar en el tope.
  Future<void> _purge() async {
    final documents = await _store.readRuns();
    final runs = _parse(documents, event: 'bettercap.history_corrupt_ignored');
    if (runs.length <= BettercapConstants.historyLimit) return;

    runs.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final excess = runs.length - BettercapConstants.historyLimit;
    for (var index = 0; index < excess; index++) {
      await _store.deleteRun(runs[index].id);
    }
  }

  /// Parsea documentos tolerando corrupción y contabilizándola.
  List<BettercapRun> _parse(
    List<Map<String, dynamic>> documents, {
    required String event,
  }) {
    final runs = <BettercapRun>[];
    var corrupt = 0;
    for (final document in documents) {
      final run = BettercapRun.fromJson(document);
      if (run == null) {
        corrupt++;
        continue;
      }
      runs.add(run);
    }
    if (corrupt > 0) {
      _logger.warning(
        event,
        'Documentos de historial corruptos ignorados.',
        data: <String, Object?>{'corrupt': corrupt},
      );
    }
    return runs;
  }

  /// Acota el límite al tope del historial (el query ya valida no negativo).
  int _clampLimit(int limit) {
    return limit > BettercapConstants.historyLimit
        ? BettercapConstants.historyLimit
        : limit;
  }

  Failure<T> _failure<T>(String event, AppError error, {String? details}) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code, 'details': ?details},
    );
    return Failure<T>(error);
  }
}
