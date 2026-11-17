import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/command_builder/dos_argv_support.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';

/// `dos.start`: starts one DoS run from the control API.
///
/// Transport (L4) and application (L7) techniques are reachable in this phase;
/// the service rejects the families without a backend with a normalized error.
final class DosStartOperation implements IControlOperation {
  DosStartOperation(this._service, this._catalog);

  final IDosService _service;
  final DosTechniqueCatalog _catalog;

  bool _cancelled = false;
  int _generation = 0;

  static const _optionalArguments = <String>{
    'port',
    'path',
    'concurrency',
    'interval',
    'tls',
    'rate',
    'duration',
    'dataSize',
    'ttl',
    'sourcePort',
    'window',
    'tos',
    'dataLength',
    'flood',
    'randSource',
    'portSweep',
    'fragment',
    'tcpFlag',
    'sourceIp',
    'interface',
    'count',
    'bssid',
    'client',
  };

  static const _descriptor = ControlActionDescriptor(
    id: 'start',
    label: 'Iniciar prueba DoS',
    arguments: [
      ControlArgumentSchema(
        name: 'technique',
        label: 'Técnica',
        type: ControlArgumentType.string,
        required: true,
      ),
      ControlArgumentSchema(
        name: 'target',
        label: 'Objetivo (IP o host; DHCP/MAC flood e inalámbrico no lo usan)',
        type: ControlArgumentType.string,
        defaultValue: '',
      ),
      ControlArgumentSchema(
        name: 'interface',
        label: 'Interfaz de red',
        type: ControlArgumentType.string,
      ),
      ControlArgumentSchema(
        name: 'bssid',
        label: 'BSSID del AP (MAC aa:bb:cc:dd:ee:ff)',
        type: ControlArgumentType.mac,
      ),
      ControlArgumentSchema(
        name: 'client',
        label: 'MAC del cliente a expulsar (vacío = todos)',
        type: ControlArgumentType.mac,
      ),
      ControlArgumentSchema(
        name: 'port',
        label: 'Puerto',
        type: ControlArgumentType.integer,
        min: 1,
        max: 65535,
      ),
      ControlArgumentSchema(
        name: 'path',
        label: 'Ruta HTTP',
        type: ControlArgumentType.string,
        defaultValue: '/',
      ),
      ControlArgumentSchema(
        name: 'rate',
        label: 'Tasa (pps o conn/s)',
        type: ControlArgumentType.integer,
        min: 1,
        max: 1000000,
      ),
      ControlArgumentSchema(
        name: 'count',
        label: 'Cantidad',
        type: ControlArgumentType.integer,
        min: 1,
        max: 1000000,
      ),
      ControlArgumentSchema(
        name: 'concurrency',
        label: 'Concurrencia',
        type: ControlArgumentType.integer,
        min: 1,
        max: 1000,
      ),
      ControlArgumentSchema(
        name: 'interval',
        label: 'Intervalo (s)',
        type: ControlArgumentType.integer,
        min: 1,
        max: 300,
      ),
      ControlArgumentSchema(
        name: 'tls',
        label: 'Usar HTTPS',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'duration',
        label: 'Duración (s)',
        type: ControlArgumentType.integer,
        min: 1,
        max: 86400,
      ),
      ControlArgumentSchema(
        name: 'dataSize',
        label: 'Datos por paquete',
        type: ControlArgumentType.integer,
        min: 0,
        max: 65495,
      ),
      ControlArgumentSchema(
        name: 'ttl',
        label: 'TTL',
        type: ControlArgumentType.integer,
        min: 0,
        max: 255,
      ),
      ControlArgumentSchema(
        name: 'sourcePort',
        label: 'Puerto origen',
        type: ControlArgumentType.integer,
        min: 0,
        max: 65535,
      ),
      ControlArgumentSchema(
        name: 'window',
        label: 'Ventana TCP',
        type: ControlArgumentType.integer,
        min: 0,
        max: 65535,
      ),
      ControlArgumentSchema(
        name: 'tos',
        label: 'TOS',
        type: ControlArgumentType.integer,
        min: 0,
        max: 255,
      ),
      ControlArgumentSchema(
        name: 'dataLength',
        label: 'Payload nping',
        type: ControlArgumentType.integer,
        min: 0,
        max: 65507,
      ),
      ControlArgumentSchema(
        name: 'flood',
        label: 'Sin pausa',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'randSource',
        label: 'Origen aleatorio',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'portSweep',
        label: 'Puerto rotativo',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'fragment',
        label: 'Fragmentar',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'tcpFlag',
        label: 'Bandera TCP',
        type: ControlArgumentType.enumeration,
        choices: ['syn', 'ack', 'fin', 'rst', 'push', 'urg', 'xmas', 'ymas'],
      ),
      ControlArgumentSchema(
        name: 'sourceIp',
        label: 'IP de origen',
        type: ControlArgumentType.string,
        defaultValue: '',
      ),
      ControlArgumentSchema(
        name: 'confirmed',
        label: 'Confirmar ejecución',
        type: ControlArgumentType.boolean,
        required: true,
        defaultValue: false,
      ),
    ],
  );

  @override
  String get module => 'dos';

  @override
  String get action => 'start';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Stops the active run if the control server cancels the request.
  @override
  void cancel() {
    _cancelled = true;
    unawaited(_service.stop(const StopDosAttackInput(sessionId: null)));
  }

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final confirmedResult = context.arguments.boolean('confirmed');
    if (confirmedResult is Failure<bool>) {
      return Failure(confirmedResult.error);
    }
    final confirmed = (confirmedResult as Success<bool>).value;
    if (!confirmed) {
      return const Failure(InvalidOperation('dos_confirmation_required'));
    }

    _cancelled = false;
    final generation = ++_generation;

    final techniqueResult = context.arguments.string('technique');
    if (techniqueResult is Failure<String>) {
      return Failure(techniqueResult.error);
    }
    final techniqueId = (techniqueResult as Success<String>).value.trim();
    final spec = _catalog.byId(techniqueId);
    if (spec == null) {
      return const Failure(InvalidOperation('dos_unknown_technique'));
    }

    for (final name in _optionalArguments) {
      if (context.arguments.contains(name) && spec.param(name) == null) {
        return Failure(InvalidOperation('invalid_argument:$name'));
      }
    }

    final targetResult = context.arguments.string('target', fallback: '');
    if (targetResult is Failure<String>) return Failure(targetResult.error);
    final target = (targetResult as Success<String>).value.trim();
    // Wireless techniques take the AP/client MACs as parameters instead of a
    // host target, matching the local panel.
    final requiresTarget =
        spec.requiresTarget && spec.family != DosFamily.wireless;
    if (requiresTarget && target.isEmpty) {
      return const Failure(InvalidOperation('invalid_argument:target'));
    }

    final paramsResult = _resolveParams(context.arguments, spec);
    if (paramsResult is Failure<Map<String, Object?>>) {
      return Failure(paramsResult.error);
    }
    final params = (paramsResult as Success<Map<String, Object?>>).value;

    if (_cancelled || generation != _generation) {
      return const Failure(InvalidOperation('dos_cancelled'));
    }

    try {
      final output = await _service.start(
        StartDosAttackInput(
          config: DosRunConfig(
            techniqueId: spec.id,
            target: target,
            params: params,
          ),
          confirmed: confirmed,
        ),
      );
      if (_cancelled || generation != _generation) {
        if (output case StartDosAttackSuccess(:final session)) {
          await _service.stop(StopDosAttackInput(sessionId: session.id));
        }
        return const Failure(InvalidOperation('dos_cancelled'));
      }
      return switch (output) {
        StartDosAttackSuccess(:final session) => Success({
          'sessionId': session.id,
          'pid': session.pid,
          'startedAt': session.startedAt.toUtc().toIso8601String(),
          'techniqueId': session.techniqueId,
          'target': session.config.target,
        }),
        StartDosAttackFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(CouldNotExecute('dos_start_failed', details: '$error'));
    }
  }

  /// Resolves every catalog parameter, falling back to the spec default so the
  /// client only sends what it wants to override.
  Result<Map<String, Object?>> _resolveParams(
    ControlArguments arguments,
    DosTechniqueSpec spec,
  ) {
    final params = <String, Object?>{};
    for (final param in spec.params) {
      switch (param.type) {
        case DosParamType.integer:
        case DosParamType.port:
          final fallback = param.defaultValue is int
              ? param.defaultValue as int
              : null;
          final result = arguments.integer(
            param.name,
            fallback: fallback,
            min: param.min,
            max: param.max,
          );
          if (result is Failure<int>) return Failure(result.error);
          params[param.name] = (result as Success<int>).value;
        case DosParamType.boolean:
          final result = arguments.boolean(
            param.name,
            fallback: param.defaultValue == true,
          );
          if (result is Failure<bool>) return Failure(result.error);
          params[param.name] = (result as Success<bool>).value;
        case DosParamType.mac:
          final result = arguments.string(
            param.name,
            fallback: param.defaultValue?.toString() ?? '',
          );
          if (result is Failure<String>) return Failure(result.error);
          final value = (result as Success<String>).value.trim();
          // An empty optional MAC means "unset"; a required one is invalid.
          if (value.isEmpty
              ? param.required
              : !DosArgvSupport.isUsableMac(value)) {
            return Failure<Map<String, Object?>>(
              InvalidOperation('dos_invalid_${param.name}'),
            );
          }
          params[param.name] = value;
        case DosParamType.choice:
        case DosParamType.ip:
        case DosParamType.interface:
        case DosParamType.payload:
          final result = arguments.string(
            param.name,
            fallback: param.defaultValue?.toString() ?? '',
          );
          if (result is Failure<String>) return Failure(result.error);
          params[param.name] = (result as Success<String>).value;
      }
    }
    return Success(params);
  }
}
