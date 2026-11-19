import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';

/// `sharing.import`: materializa un `.ddshare` como historial local.
///
/// La lectura, el descifrado y la validación del paquete quedan en
/// `IImportBundleUseCase`. La contraseña solo viaja como argumento.
final class SharingImportOperation implements IControlOperation {
  SharingImportOperation(this._useCase);

  final IImportBundleUseCase _useCase;

  /// Marca de cancelación; se consume al inicio del próximo `execute`.
  bool _cancelled = false;

  static const _descriptor = ControlActionDescriptor(
    id: 'import',
    label: 'Importar paquete',
    arguments: [
      ControlArgumentSchema(
        name: 'path',
        label: 'Ruta del paquete',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'passphrase',
        label: 'Contraseña',
        type: ControlArgumentType.string,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'import';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Marca la intención de cancelar; el IO en curso no se interrumpe.
  @override
  void cancel() {
    _cancelled = true;
  }

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    if (_cancelled) {
      _cancelled = false;
      return const Failure(InvalidOperation('cancelled'));
    }

    final pathResult = context.arguments.string('path');
    if (pathResult is Failure<String>) return Failure(pathResult.error);
    final path = (pathResult as Success<String>).value;

    String? passphrase;
    if (context.arguments.contains('passphrase')) {
      final passphraseResult = context.arguments.string('passphrase');
      if (passphraseResult is Failure<String>) {
        return Failure(passphraseResult.error);
      }
      passphrase = (passphraseResult as Success<String>).value;
    }

    final output = await _useCase.execute(
      ImportBundleInput(path: path, passphrase: passphrase),
    );
    // La cancelación durante el IO solo se consume para la próxima ejecución.
    _cancelled = false;

    return switch (output) {
      ImportBundleSuccess(
        :final bundleId,
        :final captures,
        :final jobs,
        :final keys,
        :final conflicts,
        :final skipped,
      ) =>
        Success({
          'bundleId': bundleId,
          'captures': captures,
          'jobs': jobs,
          'keys': keys,
          'conflicts': conflicts,
          'skipped': skipped,
        }),
      ImportBundleFailed(:final error) => Failure(error),
    };
  }
}
