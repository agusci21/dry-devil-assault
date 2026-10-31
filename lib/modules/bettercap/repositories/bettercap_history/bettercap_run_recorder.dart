import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';

/// Registra cada ejecución una sola vez por `id`.
///
/// `stopPlan` y `stopEngine` pueden coincidir en notificar el final; este
/// envoltorio deduplica por [BettercapRun.id] para no duplicar el historial. Si
/// la persistencia falla, el id se libera para permitir un reintento posterior.
final class BettercapRunRecorder implements IBettercapRunRecorder {
  BettercapRunRecorder({
    required IBettercapHistoryRepository repository,
    IAppLogger? logger,
  }) : _repository = repository,
       _logger = logger ?? const NoopAppLogger();

  final IBettercapHistoryRepository _repository;
  final IAppLogger _logger;
  final Set<String> _persisted = <String>{};

  @override
  Future<Result<void>> record(BettercapRun run) async {
    if (!_persisted.add(run.id)) {
      _logger.debug(
        'bettercap.run_record_skipped',
        'Ejecución ya registrada; se omite el duplicado.',
        data: <String, Object?>{'id': run.id},
      );
      return const Success<void>(null);
    }

    final result = await _repository.save(SaveBettercapRunQuery(run));
    if (result.isFailure) {
      _persisted.remove(run.id);
      _logger.warning(
        'bettercap.run_record_failed',
        'No se pudo guardar la ejecución; se permite reintentar.',
        data: <String, Object?>{'id': run.id, 'code': result.errorOrNull?.code},
      );
    }
    return result;
  }
}
