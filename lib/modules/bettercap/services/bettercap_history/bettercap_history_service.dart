import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/i_bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/read_runs_query.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/query/save_run_query.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/i_bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/save_run/save_run_output.dart';

/// Implementación de [IBettercapHistoryService].
final class BettercapHistoryService implements IBettercapHistoryService {
  BettercapHistoryService({required IBettercapHistoryRepository repository})
    : _repository = repository;

  final IBettercapHistoryRepository _repository;

  @override
  Future<ListBettercapRunsOutput> listRuns(ListBettercapRunsInput input) async {
    final result = await _repository.read(
      ReadBettercapRunsQuery(limit: input.limit),
    );
    return result.fold(
      onSuccess: ListBettercapRunsSuccess.new,
      onFailure: ListBettercapRunsFailed.new,
    );
  }

  @override
  Future<SaveBettercapRunOutput> saveRun(SaveBettercapRunInput input) async {
    final result = await _repository.save(SaveBettercapRunQuery(input.run));
    return result.fold(
      onSuccess: (_) => const SaveBettercapRunSuccess(),
      onFailure: SaveBettercapRunFailed.new,
    );
  }
}
