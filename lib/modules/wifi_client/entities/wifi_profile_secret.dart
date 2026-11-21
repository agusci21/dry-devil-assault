import 'package:equatable/equatable.dart';

/// Credenciales de un perfil WiFi guardado por NetworkManager.
///
/// [psk] es un secreto: no se incluye en [toString], no se persiste en Dry
/// Devil y solo debe viajar cifrado dentro de un aprovisionamiento de
/// confianza. Para redes abiertas [psk] queda vacío.
final class WifiProfileSecret extends Equatable {
  const WifiProfileSecret({
    required this.connectionName,
    required this.ssid,
    required this.security,
    required this.psk,
    this.hidden = false,
  });

  /// Nombre del perfil en NetworkManager (`nmcli connection show`).
  final String connectionName;

  /// SSID real de la red.
  final String ssid;

  /// Seguridad declarada por el perfil (`wpa-psk`, `none`, …).
  final String security;

  /// Clave precompartida; vacía para redes abiertas.
  final String psk;

  /// La red no difunde su SSID.
  final bool hidden;

  /// `true` cuando el perfil no tiene clave.
  bool get isOpen => psk.isEmpty;

  /// `true` cuando hace falta una clave para conectarse.
  bool get needsPassphrase => !isOpen;

  @override
  List<Object?> get props => [connectionName, ssid, security, psk, hidden];

  @override
  String toString() =>
      'WifiProfileSecret(connection: $connectionName, ssid: $ssid, '
      'security: $security, hidden: $hidden)';
}
