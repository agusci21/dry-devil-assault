import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/i_list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/input_output/list_cracked_networks/list_cracked_networks_output.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/i_sharing_results_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/query/sharing_result_queries.dart';

/// `IListCrackedNetworksUseCase` implementation.
final class ListCrackedNetworksUseCase implements IListCrackedNetworksUseCase {
  ListCrackedNetworksUseCase({required ISharingResultsRepository repository})
    : _repository = repository;

  final ISharingResultsRepository _repository;

  @override
  Future<ListCrackedNetworksOutput> execute(
    ListCrackedNetworksInput input,
  ) async {
    final result = await _repository.findAll(
      FindAllResultsQuery(limit: input.limit),
    );
    if (result is Failure<List<CrackedNetwork>>) {
      return ListCrackedNetworksFailed(result.error);
    }
    return ListCrackedNetworksSuccess(
      (result as Success<List<CrackedNetwork>>).value,
    );
  }
}
