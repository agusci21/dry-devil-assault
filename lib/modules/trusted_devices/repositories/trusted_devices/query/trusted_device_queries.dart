// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Lee todos los dispositivos de confianza. El repositorio fija el orden.
final class FindAllTrustedDevicesQuery {
  const FindAllTrustedDevicesQuery();
}

/// Busca un dispositivo por su identidad de par (`deviceId`).
final class FindTrustedDeviceQuery {
  const FindTrustedDeviceQuery({required this.deviceId});

  final String deviceId;
}

/// Inserta o reemplaza un dispositivo por `TrustedDevice.deviceId`.
final class SaveTrustedDeviceCommand {
  const SaveTrustedDeviceCommand({required this.device});

  final TrustedDevice device;
}

/// Borra un dispositivo por su identidad de par (`deviceId`).
final class DeleteTrustedDeviceCommand {
  const DeleteTrustedDeviceCommand({required this.deviceId});

  final String deviceId;
}
