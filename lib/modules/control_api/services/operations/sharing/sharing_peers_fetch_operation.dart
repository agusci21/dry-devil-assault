import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/i_fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/input_output/fetch_bundle/fetch_bundle_output.dart';

/// `sharing.peers.fetch`: descarga un paquete de un equipo y, si se pide, lo
/// importa en el historial local.
///
/// La descarga, la verificación y la importación quedan en
/// `IFetchBundleUseCase`. La contraseña solo viaja como argumento y nunca se
/// refleja en el output.
final class SharingPeersFetchOperation implements IControlOperation {
  SharingPeersFetchOperation(this._useCase);

  final IFetchBundleUseCase _useCase;

  /// Marca de cancelación; se consume al inicio del próximo `execute`.
  bool _cancelled = false;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.fetch',
    label: 'Descargar paquete',
    arguments: [
      ControlArgumentSchema(
        name: 'peerId',
        label: 'Equipo',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'remoteId',
        label: 'Paquete remoto',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'importAfter',
        label: 'Importar al descargar',
        type: ControlArgumentType.boolean,
        defaultValue: true,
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
  String get action => 'peers.fetch';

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

    final peerIdResult = context.arguments.string('peerId');
    if (peerIdResult is Failure<String>) return Failure(peerIdResult.error);
    final remoteIdResult = context.arguments.string('remoteId');
    if (remoteIdResult is Failure<String>) {
      return Failure(remoteIdResult.error);
    }
    final importAfter = context.arguments.boolean(
      'importAfter',
      fallback: true,
    );
    if (importAfter is Failure<bool>) return Failure(importAfter.error);
    final passphrase = _optionalString(context.arguments, 'passphrase');
    if (passphrase is Failure<String?>) return Failure(passphrase.error);

    final output = await _useCase.execute(
      FetchBundleInput(
        peerId: (peerIdResult as Success<String>).value,
        remoteId: (remoteIdResult as Success<String>).value,
        importAfter: (importAfter as Success<bool>).value,
        passphrase: (passphrase as Success<String?>).value,
      ),
    );
    // La cancelación durante el IO solo se consume para la próxima ejecución.
    _cancelled = false;

    return switch (output) {
      FetchBundleSuccess(:final downloadedPath, :final imported) => Success({
        'downloadedPath': downloadedPath,
        if (imported != null)
          'imported': {
            'bundleId': imported.bundleId,
            'captures': imported.captures,
            'jobs': imported.jobs,
            'keys': imported.keys,
            'conflicts': imported.conflicts,
            'skipped': imported.skipped,
          },
      }),
      FetchBundleFailed(:final error) => Failure(error),
    };
  }
}

/// Lee un argumento opcional sin convertirlo en obligatorio; ausente es `null`.
Result<String?> _optionalString(ControlArguments arguments, String name) {
  if (!arguments.contains(name)) return const Success(null);
  final result = arguments.string(name);
  return switch (result) {
    Success(:final value) => Success(value),
    Failure(:final error) => Failure(error),
  };
}
