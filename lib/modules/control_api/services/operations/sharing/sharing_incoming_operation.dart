import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/i_list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/input_output/list_incoming_bundles/list_incoming_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// `sharing.incoming`: `.ddshare` pendientes en la bandeja de entrada.
///
/// Devuelve solo el resumen de filesystem; los paquetes no se abren ni se
/// descifran al listar.
final class SharingIncomingOperation implements IControlOperation {
  const SharingIncomingOperation(this._useCase);

  final IListIncomingBundlesUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'incoming',
    label: 'Bandeja de entrada',
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'incoming';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Un listado no tiene efectos ni se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final output = await _useCase.execute(const ListIncomingBundlesInput());
    return switch (output) {
      ListIncomingBundlesSuccess(:final files) => Success({
        'files': [
          for (final file in files)
            {
              'name': file.name,
              'path': file.path,
              'sizeBytes': file.sizeBytes,
              'modifiedAt': sharingDateString(file.modifiedAt),
            },
        ],
      }),
      ListIncomingBundlesFailed(:final error) => Failure(error),
    };
  }
}
