import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/i_send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/input_output/send_bundle/send_bundle_output.dart';

/// `sharing.peers.send`: sube un `.ddshare` ya exportado a un equipo.
///
/// La resolución del paquete y la transferencia quedan en
/// `ISendBundleUseCase`; la operación devuelve el descriptor que registró el
/// peer, sin rutas locales.
final class SharingPeersSendOperation implements IControlOperation {
  SharingPeersSendOperation(this._useCase);

  final ISendBundleUseCase _useCase;

  /// Marca de cancelación; se consume al inicio del próximo `execute`.
  bool _cancelled = false;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.send',
    label: 'Enviar paquete',
    arguments: [
      ControlArgumentSchema(
        name: 'peerId',
        label: 'Equipo',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'bundleId',
        label: 'Paquete',
        type: ControlArgumentType.string,
        required: true,
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'peers.send';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Solo recuerda la cancelación: no interrumpe el IO ya lanzado.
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
    final bundleIdResult = context.arguments.string('bundleId');
    if (bundleIdResult is Failure<String>) {
      return Failure(bundleIdResult.error);
    }

    final output = await _useCase.execute(
      SendBundleInput(
        peerId: (peerIdResult as Success<String>).value,
        bundleId: (bundleIdResult as Success<String>).value,
      ),
    );
    // La cancelación pedida durante el IO no se promete como interrupción.
    _cancelled = false;

    return switch (output) {
      SendBundleSuccess(:final artifact) => Success({
        'artifact': {
          'id': artifact.id,
          'name': artifact.name,
          'size': artifact.size,
          'sha256': artifact.sha256,
        },
      }),
      SendBundleFailed(:final error) => Failure(error),
    };
  }
}
