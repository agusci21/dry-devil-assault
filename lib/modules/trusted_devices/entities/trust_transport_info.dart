// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Estado del transporte local del servidor de confianza.
///
/// [httpPort] es el puerto real donde escucha el servidor, [bluetoothAddress]
/// la MAC del adaptador local (o `null` si no hay), [bluetoothChannel] el canal
/// RFCOMM publicado y [bluetoothBridge] indica si el puente está vivo.
///
/// [bluetoothPowered], [bluetoothConnectable] y [bluetoothBlocked] describen el
/// adaptador en sí. Un bridge vivo con el adaptador apagado o sin page scan no
/// puede aceptar conexiones: [bluetoothAvailable] exige las dos cosas.
final class TrustTransportInfo extends Equatable {
  const TrustTransportInfo({
    required this.httpPort,
    required this.bluetoothAddress,
    required this.bluetoothChannel,
    required this.bluetoothBridge,
    this.bluetoothPowered = true,
    this.bluetoothConnectable = true,
    this.bluetoothBlocked = false,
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

  /// Adaptador encendido según BlueZ.
  final bool bluetoothPowered;

  /// Adaptador acepta conexiones entrantes (page scan / connectable).
  final bool bluetoothConnectable;

  /// `rfkill` bloquea Bluetooth en este equipo.
  final bool bluetoothBlocked;

  /// `true` cuando el canal Bluetooth puede usarse en ambos sentidos.
  bool get bluetoothAvailable =>
      (bluetoothAddress?.isNotEmpty ?? false) &&
      bluetoothBridge &&
      bluetoothPowered &&
      bluetoothConnectable &&
      !bluetoothBlocked;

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

    final rawPowered = map['bluetooth_powered'];
    if (rawPowered != null && rawPowered is! bool) return null;

    final rawConnectable = map['bluetooth_connectable'];
    if (rawConnectable != null && rawConnectable is! bool) return null;

    final rawBlocked = map['bluetooth_blocked'];
    if (rawBlocked != null && rawBlocked is! bool) return null;

    return TrustTransportInfo(
      httpPort: rawPort,
      bluetoothAddress: address,
      bluetoothChannel: rawChannel,
      bluetoothBridge: rawBridge,
      bluetoothPowered: rawPowered as bool? ?? true,
      bluetoothConnectable: rawConnectable as bool? ?? true,
      bluetoothBlocked: rawBlocked as bool? ?? false,
    );
  }

  /// Serializa el estado del transporte para la control API/SDUI.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'http_port': httpPort,
    'bluetooth_address': bluetoothAddress,
    'bluetooth_channel': bluetoothChannel,
    'bluetooth_bridge': bluetoothBridge,
    'bluetooth_powered': bluetoothPowered,
    'bluetooth_connectable': bluetoothConnectable,
    'bluetooth_blocked': bluetoothBlocked,
  };

  @override
  List<Object?> get props => [
    httpPort,
    bluetoothAddress,
    bluetoothChannel,
    bluetoothBridge,
    bluetoothPowered,
    bluetoothConnectable,
    bluetoothBlocked,
  ];
}
