// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Estado del transporte local del servidor de confianza.
///
/// [httpPort] es el puerto real donde escucha el servidor, [bluetoothAddress]
/// la MAC del adaptador local (o `null` si no hay), [bluetoothChannel] el canal
/// RFCOMM publicado y [bluetoothBridge] indica si el puente está vivo.
final class TrustTransportInfo extends Equatable {
  const TrustTransportInfo({
    required this.httpPort,
    required this.bluetoothAddress,
    required this.bluetoothChannel,
    required this.bluetoothBridge,
  });

  /// Canal RFCOMM reservado por el protocolo de confianza.
  static const int defaultBluetoothChannel = 2;

  static final RegExp _macPattern = RegExp(
    r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$',
  );

  final int httpPort;
  final String? bluetoothAddress;
  final int bluetoothChannel;
  final bool bluetoothBridge;

  /// `true` cuando hay MAC local publicada y el puente está corriendo.
  bool get bluetoothAvailable =>
      (bluetoothAddress?.isNotEmpty ?? false) && bluetoothBridge;

  /// Parsea la respuesta `GET /trust/transport`; `null` si es inconsistente.
  static TrustTransportInfo? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;

    final rawPort = map['http_port'];
    if (rawPort is! int || rawPort < 1 || rawPort > 65535) return null;

    String? address;
    final rawAddress = map['bluetooth_address'];
    if (rawAddress != null) {
      if (rawAddress is! String) return null;
      final trimmed = rawAddress.trim();
      if (!_macPattern.hasMatch(trimmed)) return null;
      address = trimmed;
    }

    final rawChannel = map['bluetooth_channel'];
    if (rawChannel is! int || rawChannel < 1 || rawChannel > 30) {
      return null;
    }

    final rawBridge = map['bluetooth_bridge'];
    if (rawBridge is! bool) return null;

    return TrustTransportInfo(
      httpPort: rawPort,
      bluetoothAddress: address,
      bluetoothChannel: rawChannel,
      bluetoothBridge: rawBridge,
    );
  }

  /// Serializa el estado del transporte para la control API/SDUI.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'http_port': httpPort,
    'bluetooth_address': bluetoothAddress,
    'bluetooth_channel': bluetoothChannel,
    'bluetooth_bridge': bluetoothBridge,
  };

  @override
  List<Object?> get props => [
    httpPort,
    bluetoothAddress,
    bluetoothChannel,
    bluetoothBridge,
  ];
}
