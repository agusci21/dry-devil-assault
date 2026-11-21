// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Credenciales WiFi que viajan cifradas dentro de una respuesta de
/// aprovisionamiento.
///
/// [psk] es el único secreto de esta entidad: nunca se escribe en logs, no se
/// incluye en [toString] y solo se serializa para cifrarlo con AES-GCM.
final class TrustProvisioningWifi extends Equatable {
  TrustProvisioningWifi({
    required this.ssid,
    required this.security,
    required this.psk,
    this.hidden = false,
  }) : assert(ssid.trim().isNotEmpty, 'ssid must not be empty'),
       assert(security.trim().isNotEmpty, 'security must not be empty');

  /// Nombre de la red.
  final String ssid;

  /// Seguridad declarada por el punto de acceso (por ejemplo `WPA2`).
  final String security;

  /// Clave precompartida de la red; nunca se expone en textos ni logs.
  final String psk;

  /// La red no difunde su SSID.
  final bool hidden;

  /// Serializa la red. El resultado contiene [psk] en claro: el llamador debe
  /// cifrarlo antes de persistirlo o enviarlo.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'ssid': ssid,
    'security': security,
    'psk': psk,
    'hidden': hidden,
  };

  /// Parsea y valida una red. Devuelve `null` sin lanzar si algún campo falta
  /// o es inválido.
  static TrustProvisioningWifi? fromMap(Map<String, dynamic> map) {
    final ssid = _readCredential(map['ssid']);
    final security = _readCredential(map['security']);
    final rawPsk = map['psk'];
    if (ssid == null || security == null || rawPsk is! String) return null;
    final psk = rawPsk;

    final rawHidden = map['hidden'];
    if (rawHidden != null && rawHidden is! bool) return null;

    return TrustProvisioningWifi(
      ssid: ssid,
      security: security,
      psk: psk,
      hidden: rawHidden as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [ssid, security, psk, hidden];

  @override
  String toString() =>
      'TrustProvisioningWifi(ssid: $ssid, security: $security, '
      'hidden: $hidden)';
}

/// Difusión Bluetooth que el equipo debe conocer para alcanzar al peer.
final class TrustProvisioningBluetooth extends Equatable {
  TrustProvisioningBluetooth({
    required String mac,
    required this.channel,
    this.bridge = false,
    List<TrustedEndpoint> endpoints = const <TrustedEndpoint>[],
  }) : mac = mac.trim().toUpperCase(),
       endpoints = List<TrustedEndpoint>.unmodifiable(endpoints),
       assert(channel >= minChannel && channel <= maxChannel),
       assert(
         _macPattern.hasMatch(mac.trim().toUpperCase()),
         'mac must be a colon-separated six-byte address',
       );

  static const int minChannel = 1;
  static const int maxChannel = 30;

  static final RegExp _macPattern = RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$');

  /// MAC del peer, normalizada a mayúsculas.
  final String mac;

  /// Canal RFCOMM en el rango 1..30.
  final int channel;

  /// El peer expone el puente HTTP sobre Bluetooth.
  final bool bridge;

  /// Endpoints por los que el peer es alcanzable; puede estar vacío.
  final List<TrustedEndpoint> endpoints;

  /// Valida [value] y lo normaliza a mayúsculas; `null` si no es una MAC.
  static String? normalizeMac(String value) {
    final normalized = value.trim().toUpperCase();
    return _macPattern.hasMatch(normalized) ? normalized : null;
  }

  /// Serializa la difusión; no contiene secretos.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'mac': mac,
    'channel': channel,
    'bridge': bridge,
    'endpoints': <Map<String, Object?>>[
      for (final endpoint in endpoints) endpoint.toMap(),
    ],
  };

  /// Parsea y valida una difusión. Devuelve `null` sin lanzar ante una MAC,
  /// canal o endpoint inválido.
  static TrustProvisioningBluetooth? fromMap(Map<String, dynamic> map) {
    final rawMac = map['mac'];
    if (rawMac is! String) return null;
    final mac = normalizeMac(rawMac);
    if (mac == null) return null;

    final rawChannel = map['channel'];
    if (rawChannel is! int ||
        rawChannel < minChannel ||
        rawChannel > maxChannel) {
      return null;
    }

    final rawBridge = map['bridge'];
    if (rawBridge != null && rawBridge is! bool) return null;

    final rawEndpoints = map['endpoints'];
    final endpoints = <TrustedEndpoint>[];
    if (rawEndpoints != null) {
      if (rawEndpoints is! List) return null;
      for (final item in rawEndpoints) {
        if (item is! Map) return null;
        final endpoint = TrustedEndpoint.fromMap(<String, Object?>{
          for (final entry in item.entries) '${entry.key}': entry.value,
        }).valueOrNull;
        if (endpoint == null) return null;
        endpoints.add(endpoint);
      }
    }

    return TrustProvisioningBluetooth(
      mac: mac,
      channel: rawChannel,
      bridge: rawBridge as bool? ?? false,
      endpoints: endpoints,
    );
  }

  @override
  List<Object?> get props => [mac, channel, bridge, endpoints];

  @override
  String toString() =>
      'TrustProvisioningBluetooth(mac: $mac, channel: $channel, '
      'bridge: $bridge, endpoints: ${endpoints.length})';
}

/// Datos que el respondedor entrega cifrados al completar el aprovisionamiento.
///
/// Al menos uno de [wifi] y [bluetooth] debe estar presente; [kinds] se deriva
/// de esos campos. [toMap] usa las claves wire `wifi` y `bt`, las mismas que
/// acepta [TrustProvisioningRequestPayload].
final class TrustProvisioningData extends Equatable {
  const TrustProvisioningData({this.wifi, this.bluetooth})
    : assert(
        wifi != null || bluetooth != null,
        'at least one provisioning payload is required',
      );

  /// Red WiFi, si se aprovisiona.
  final TrustProvisioningWifi? wifi;

  /// Difusión Bluetooth, si se aprovisiona.
  final TrustProvisioningBluetooth? bluetooth;

  /// Tipos presentes, en el orden canónico WiFi → Bluetooth.
  List<ProvisioningKind> get kinds => <ProvisioningKind>[
    if (wifi != null) ProvisioningKind.wifi,
    if (bluetooth != null) ProvisioningKind.bluetooth,
  ];

  /// Serializa los datos con las claves wire `wifi`/`bt`.
  ///
  /// El resultado contiene el PSK en claro: debe cifrarse antes de salir del
  /// proceso.
  Map<String, dynamic> toMap() => <String, dynamic>{
    if (wifi != null) 'wifi': wifi!.toMap(),
    if (bluetooth != null) 'bt': bluetooth!.toMap(),
  };

  /// Parsea y valida los datos de forma estricta.
  ///
  /// Devuelve `null` si el mapa está vacío, tiene claves desconocidas, contiene
  /// un bloque con tipo incorrecto o no incluye al menos un servicio válido.
  static TrustProvisioningData? fromMap(Map<String, dynamic> map) {
    for (final key in map.keys) {
      if (key != 'wifi' && key != 'bt') return null;
    }

    TrustProvisioningWifi? wifi;
    final rawWifi = map['wifi'];
    if (rawWifi != null) {
      if (rawWifi is! Map) return null;
      wifi = TrustProvisioningWifi.fromMap(<String, dynamic>{
        for (final entry in rawWifi.entries) '${entry.key}': entry.value,
      });
      if (wifi == null) return null;
    }

    TrustProvisioningBluetooth? bluetooth;
    final rawBluetooth = map['bt'];
    if (rawBluetooth != null) {
      if (rawBluetooth is! Map) return null;
      bluetooth = TrustProvisioningBluetooth.fromMap(<String, dynamic>{
        for (final entry in rawBluetooth.entries) '${entry.key}': entry.value,
      });
      if (bluetooth == null) return null;
    }

    if (wifi == null && bluetooth == null) return null;
    return TrustProvisioningData(wifi: wifi, bluetooth: bluetooth);
  }

  @override
  List<Object?> get props => [wifi, bluetooth];

  @override
  String toString() =>
      'TrustProvisioningData(kinds: '
      '${kinds.map((kind) => kind.wireName).join(',')})';
}

/// Devuelve el texto original si no está vacío; no recorta espacios porque un
/// SSID o un PSK pueden contenerlos y deben conservarse byte a byte.
String? _readCredential(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  return raw.trim().isEmpty ? null : raw;
}
