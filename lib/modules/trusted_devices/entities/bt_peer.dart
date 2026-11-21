// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Dispositivo Bluetooth visible para el sistema operativo.
///
/// Es una descripción de solo lectura de lo que reporta BlueZ: la dirección
/// canónica en mayúsculas, el nombre visible (puede faltar) y los indicadores
/// de emparejamiento, conexión y confianza. No incluye estado de la app ni
/// reglas de pareo.
final class BtPeer extends Equatable {
  const BtPeer({
    required this.address,
    this.name = '',
    this.paired = false,
    this.connected = false,
    this.trusted = false,
  });

  static final RegExp _macPattern = RegExp(
    r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$',
  );

  /// MAC en mayúsculas, sin espacios.
  final String address;

  /// Nombre reportado por BlueZ; vacío si el dispositivo no lo publica.
  final String name;

  final bool paired;
  final bool connected;
  final bool trusted;

  /// Nombre para mostrar; cae a la MAC cuando BlueZ no reporta uno.
  String get displayName => name.isEmpty ? address : name;

  /// Parsea un peer de la API local; `null` si la dirección no es una MAC.
  ///
  /// Es tolerante con los campos opcionales: un nombre ausente o de otro tipo
  /// queda vacío y los indicadores ausentes quedan en `false`.
  static BtPeer? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;

    final rawAddress = map['address'];
    if (rawAddress is! String) return null;
    final address = rawAddress.trim().toUpperCase();
    if (!_macPattern.hasMatch(address)) return null;

    final rawName = map['name'];
    return BtPeer(
      address: address,
      name: rawName is String ? rawName.trim() : '',
      paired: _flag(map['paired']),
      connected: _flag(map['connected']),
      trusted: _flag(map['trusted']),
    );
  }

  BtPeer copyWith({
    String? address,
    String? name,
    bool? paired,
    bool? connected,
    bool? trusted,
  }) {
    return BtPeer(
      address: address ?? this.address,
      name: name ?? this.name,
      paired: paired ?? this.paired,
      connected: connected ?? this.connected,
      trusted: trusted ?? this.trusted,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'address': address,
    'name': name,
    'paired': paired,
    'connected': connected,
    'trusted': trusted,
  };

  static bool _flag(Object? raw) => raw == true;

  @override
  List<Object?> get props => [address, name, paired, connected, trusted];
}
