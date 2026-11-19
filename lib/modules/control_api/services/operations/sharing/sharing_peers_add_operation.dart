import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/i_add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';

/// `sharing.peers.add`: valida un enlace de pareo o datos manuales y guarda el
/// equipo en la libreta.
///
/// La validación y la escritura quedan en `IAddPeerUseCase`; la operación solo
/// traduce argumentos y resultado. El token es un secreto: no aparece en el
/// output ni en el descriptor.
final class SharingPeersAddOperation implements IControlOperation {
  const SharingPeersAddOperation(this._useCase);

  final IAddPeerUseCase _useCase;

  static const _descriptor = ControlActionDescriptor(
    id: 'peers.add',
    label: 'Agregar equipo',
    arguments: [
      ControlArgumentSchema(
        name: 'pairingUri',
        label: 'Enlace de pareo',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'label',
        label: 'Etiqueta',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'host',
        label: 'Host o IP',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'port',
        label: 'Puerto',
        type: ControlArgumentType.integer,
        min: 1,
        max: 65535,
      ),
      ControlArgumentSchema(
        name: 'token',
        label: 'Token de acceso',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'tls',
        label: 'Usar TLS',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'transport',
        label: 'Transporte',
        type: ControlArgumentType.enumeration,
        choices: ['http', 'bluetooth'],
        defaultValue: 'http',
      ),
    ],
  );

  @override
  String get module => 'sharing';

  @override
  String get action => 'peers.add';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Guardar la libreta no se puede cancelar.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final pairingUri = _optionalString(context.arguments, 'pairingUri');
    if (pairingUri is Failure<String?>) return Failure(pairingUri.error);
    final label = _optionalString(context.arguments, 'label');
    if (label is Failure<String?>) return Failure(label.error);
    final host = _optionalString(context.arguments, 'host');
    if (host is Failure<String?>) return Failure(host.error);
    final token = _optionalString(context.arguments, 'token');
    if (token is Failure<String?>) return Failure(token.error);
    final port = _optionalPort(context.arguments);
    if (port is Failure<int?>) return Failure(port.error);

    final tls = context.arguments.boolean('tls');
    if (tls is Failure<bool>) return Failure(tls.error);

    final transportResult = context.arguments.string(
      'transport',
      fallback: 'http',
    );
    if (transportResult is Failure<String>) {
      return Failure(transportResult.error);
    }
    final transport = _transport((transportResult as Success<String>).value);
    if (transport == null) {
      return const Failure(InvalidOperation('invalid_argument:transport'));
    }

    final output = await _useCase.execute(
      AddPeerInput(
        pairingUri: (pairingUri as Success<String?>).value,
        label: (label as Success<String?>).value,
        host: (host as Success<String?>).value,
        port: (port as Success<int?>).value,
        token: (token as Success<String?>).value,
        tls: (tls as Success<bool>).value,
        transport: transport,
      ),
    );
    return switch (output) {
      AddPeerSuccess(:final peer) => Success({
        'peer': {
          'id': peer.id,
          'deviceLabel': peer.deviceLabel,
          'address': peer.address,
          'port': peer.port,
          'transport': peer.transport.name,
          'tls': peer.tls,
          'pairedAt': sharingDateString(peer.pairedAt),
        },
      }),
      AddPeerFailed(:final error) => Failure(error),
    };
  }

  SharingTransport? _transport(String raw) {
    final value = raw.trim().toLowerCase();
    for (final transport in SharingTransport.values) {
      if (transport.name == value) return transport;
    }
    return null;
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

/// Lee el puerto opcional respetando `1..65535`; ausente es `null`.
Result<int?> _optionalPort(ControlArguments arguments) {
  if (!arguments.contains('port')) return const Success(null);
  final result = arguments.integer('port', min: 1, max: 65535);
  return switch (result) {
    Success(:final value) => Success(value),
    Failure(:final error) => Failure(error),
  };
}
