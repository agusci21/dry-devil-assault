import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/i_list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';

/// `IListBundlesUseCase` implementation.
final class ListBundlesUseCase implements IListBundlesUseCase {
  ListBundlesUseCase({required ISharingBundlesRepository repository})
    : _repository = repository;

  final ISharingBundlesRepository _repository;

  @override
  Future<ListBundlesOutput> execute(ListBundlesInput input) async {
    final result = await _repository.findAll(
      FindAllBundlesQuery(direction: input.direction),
    );
    if (result is Failure<List<SharingBundle>>) {
      return ListBundlesFailed(result.error);
    }
    return ListBundlesSuccess((result as Success<List<SharingBundle>>).value);
  }
}
