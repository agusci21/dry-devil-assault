import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

/// Captura de hashes que el asistente puede crackear.
///
/// Reúne la captura que dejó el módulo handshake ([id] `launch`) con las
/// capturas del historial (una por `HandshakeRecord.id`). Una captura del
/// historial sin `.hc22000` se muestra igual, pero [isAvailable] es `false` y
/// no se puede seleccionar.
final class HashcatHashSource extends Equatable {
  const HashcatHashSource({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.hashPath,
    required this.hashCount,
    required this.ssid,
    required this.networks,
    this.bssid,
    this.captureAt,
    this.channel,
  });

  /// Id del handshake, o `launch` para la captura que abrió el asistente.
  final String id;

  /// SSID, BSSID o un texto de respaldo.
  final String label;

  /// BSSID, canal y número de hashes, en una sola línea.
  final String subtitle;

  final String? hashPath;
  final int hashCount;
  final String? ssid;
  final List<HandshakeNetwork> networks;

  /// BSSID del registro de handshake, cuando la captura no trae [networks].
  final String? bssid;

  /// Momento de la captura, si el registro lo conoce.
  final DateTime? captureAt;

  /// Canal del punto de acceso objetivo, si el registro lo conoce.
  final int? channel;

  /// BSSID a mostrar: prioriza las redes capturadas y cae al del registro.
  String? get resolvedBssid {
    for (final network in networks) {
      final value = network.bssid.trim();
      if (value.isNotEmpty) return value;
    }
    final value = bssid?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  /// Solo una captura con ruta usable puede iniciar un trabajo.
  bool get isAvailable => hashPath != null && hashPath!.trim().isNotEmpty;

  @override
  List<Object?> get props => [
    id,
    label,
    subtitle,
    hashPath,
    hashCount,
    ssid,
    networks,
    bssid,
    captureAt,
    channel,
  ];
}
