import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/i_list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/input_output/list_bundles/list_bundles_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// `sharing.bundles`: historial de `.ddshare` exportados e importados.
final class SharingBundlesOperation implements IControlOperation {
  const SharingBundlesOperation(this._useCase);

  final IListBundlesUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'bundles',
    label: 'Historial de paquetes',
    arguments: [
      ControlArgumentSchema(
        name: 'direction',
        label: 'Dirección',
        type: ControlArgumentType.enumeration,
        choices: ['export', 'import'],
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'bundles';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Un listado no tiene efectos ni se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    SharingBundleDirection? direction;
    if (context.arguments.contains('direction')) {
      final directionResult = context.arguments.string('direction');
      if (directionResult is Failure<String>) {
        return Failure(directionResult.error);
      }
      direction = _direction((directionResult as Success<String>).value);
      if (direction == null) {
        return const Failure(InvalidOperation('invalid_argument:direction'));
      }
    }

    final output = await _useCase.execute(
      ListBundlesInput(direction: direction),
    );
    return switch (output) {
      ListBundlesSuccess(:final bundles) => Success({
        'bundles': [for (final bundle in bundles) bundle.toMap()],
      }),
      ListBundlesFailed(:final error) => Failure(error),
    };
  }

  SharingBundleDirection? _direction(String raw) {
    final value = raw.trim().toLowerCase();
    for (final direction in SharingBundleDirection.values) {
      if (direction.name == value) return direction;
    }
    return null;
  }
}
