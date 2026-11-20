// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';

/// `ITrustedDevicesRepository` sobre [ITrustedDevicesStore].
///
/// Los documentos corruptos se ignoran y se cuentan: un par inválido no rompe
/// la libreta. Nunca escribe la clave pública ni nonces en los logs.
final class TrustedDevicesRepository implements ITrustedDevicesRepository {
  TrustedDevicesRepository({
    required ITrustedDevicesStore store,
    IAppLogger? logger,
  }) : _store = store,
       _logger = logger ?? const NoopAppLogger();

  final ITrustedDevicesStore _store;
  final IAppLogger _logger;

  @override
  Future<Result<List<TrustedDevice>>> findAll(
    FindAllTrustedDevicesQuery query,
  ) async {
    try {
      final documents = await _store.readAll();
      final devices = <TrustedDevice>[];
      var corrupt = 0;
      for (final document in documents) {
        final device = TrustedDevice.fromMap(document);
        if (device == null) {
          corrupt++;
          continue;
        }
        devices.add(device);
      }
      if (corrupt > 0) {
        _logger.warning(
          'trusted_devices.devices_corrupt_ignored',
          'Documentos de dispositivos de confianza corruptos ignorados.',
          data: <String, Object?>{'corrupt': corrupt},
        );
      }
      devices.sort(_compareDevices);
      return Success(devices);
    } catch (error) {
      return _failure(
        'trusted_devices.devices_load_failed',
        CouldNotExecute('trusted_devices_load_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<TrustedDevice?>> findByDeviceId(
    FindTrustedDeviceQuery query,
  ) async {
    try {
      final document = await _store.read(query.deviceId);
      if (document == null) return const Success<TrustedDevice?>(null);
      final device = TrustedDevice.fromMap(document);
      if (device == null) {
        _logger.warning(
          'trusted_devices.device_invalid',
          'Documento de dispositivo de confianza inválido.',
          data: <String, Object?>{'deviceId': query.deviceId},
        );
        return const Failure<TrustedDevice?>(
          InvalidOperation('trusted_device_invalid'),
        );
      }
      return Success<TrustedDevice?>(device);
    } catch (error) {
      return _failure(
        'trusted_devices.device_find_failed',
        CouldNotExecute('trusted_devices_find_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> save(SaveTrustedDeviceCommand command) async {
    try {
      final device = command.device;
      await _store.write(device.deviceId, device.toMap());
      _logger.info(
        'trusted_devices.device_saved',
        'Dispositivo de confianza guardado.',
        data: <String, Object?>{
          'deviceId': device.deviceId,
          'label': device.label,
          'transport': device.transport.name,
          'endpoints': device.endpoints.length,
        },
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'trusted_devices.device_save_failed',
        CouldNotExecute('trusted_devices_save_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> delete(DeleteTrustedDeviceCommand command) async {
    try {
      await _store.delete(command.deviceId);
      _logger.info(
        'trusted_devices.device_deleted',
        'Dispositivo de confianza eliminado.',
        data: <String, Object?>{'deviceId': command.deviceId},
      );
      return const Success(true);
    } catch (error) {
      return _failure(
        'trusted_devices.device_delete_failed',
        CouldNotExecute('trusted_devices_delete_failed', details: '$error'),
      );
    }
  }

  /// Los vistos más recientemente primero; empate por etiqueta y luego id.
  int _compareDevices(TrustedDevice a, TrustedDevice b) {
    final bySeen = b.lastSeenAt.compareTo(a.lastSeenAt);
    if (bySeen != 0) return bySeen;
    final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    return byLabel != 0 ? byLabel : a.deviceId.compareTo(b.deviceId);
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
