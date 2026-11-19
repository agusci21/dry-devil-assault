import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/i_list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';

/// `IListIncomingBundlesUseCase` implementation.
///
/// Cruza el listado de filesystem con el historial registrado y descarta los
/// paquetes ya importados (mismo `path` o mismo nombre de archivo). No abre ni
/// valida los `.ddshare`: eso pertenece a la previsualización/importación.
final class ListIncomingBundlesUseCase implements IListIncomingBundlesUseCase {
  ListIncomingBundlesUseCase({
    required ISharingFiles files,
    required ISharingBundlesRepository repository,
  }) : _files = files,
       _repository = repository;

  final ISharingFiles _files;
  final ISharingBundlesRepository _repository;

  @override
  Future<ListIncomingBundlesOutput> execute(
    ListIncomingBundlesInput input,
  ) async {
    final List<SharingFileInfo> incoming;
    try {
      incoming = await _files.listIncoming();
    } catch (error) {
      return ListIncomingBundlesFailed(
        CouldNotExecute('sharing_incoming_list_failed', details: '$error'),
      );
    }

    final result = await _repository.findAll(const FindAllBundlesQuery());
    if (result is Failure<List<SharingBundle>>) {
      return ListIncomingBundlesFailed(result.error);
    }

    final registeredPaths = <String>{};
    final registeredNames = <String>{};
    for (final bundle in (result as Success<List<SharingBundle>>).value) {
      final path = bundle.path;
      if (path == null || path.isEmpty) continue;
      registeredPaths.add(path);
      registeredNames.add(_fileName(path));
    }

    final pending =
        incoming
            .where(
              (file) =>
                  _isBundleName(file.name) &&
                  !registeredPaths.contains(file.path) &&
                  !registeredNames.contains(file.name),
            )
            .toList()
          ..sort(_newestFirst);

    return ListIncomingBundlesSuccess(
      files: pending
          .map(
            (file) => IncomingBundleFile(
              name: file.name,
              path: file.path,
              sizeBytes: file.size,
              modifiedAt: file.modifiedAt,
            ),
          )
          .toList(growable: false),
    );
  }

  static const _extension = '.ddshare';

  static bool _isBundleName(String name) =>
      name.toLowerCase().endsWith(_extension);

  static String _fileName(String path) => path.split(RegExp(r'[/\\]')).last;

  static int _newestFirst(SharingFileInfo a, SharingFileInfo b) {
    final byDate = b.modifiedAt.compareTo(a.modifiedAt);
    return byDate != 0 ? byDate : a.name.compareTo(b.name);
  }
}
