// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/query/trusted_device_queries.dart';

/// Contrato de persistencia de los dispositivos de confianza.
///
/// Solo guarda, borra y lee los pares que el operador aceptó explícitamente:
/// no conecta, no descubre y no verifica firmas.
abstract interface class ITrustedDevicesRepository {
  Future<Result<List<TrustedDevice>>> findAll(FindAllTrustedDevicesQuery query);

  Future<Result<TrustedDevice?>> findByDeviceId(FindTrustedDeviceQuery query);

  Future<Result<bool>> save(SaveTrustedDeviceCommand command);

  Future<Result<bool>> delete(DeleteTrustedDeviceCommand command);
}
