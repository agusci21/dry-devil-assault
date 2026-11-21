// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:collection';

import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Dirección por la que se puede alcanzar a un dispositivo de confianza.
///
/// Para HTTP, [host] es una IP/hostname y [port] el puerto TCP obligatorio.
/// Para Bluetooth, [host] es la MAC del adaptador y [port] debe ser `null`.
/// [priority] y [lastOkAt] son pistas de selección: nunca contienen secretos.
final class TrustedEndpoint extends Equatable {
  const TrustedEndpoint({
    required this.transport,
    required this.host,
    this.port,
    this.priority,
    this.lastOkAt,
  });

  /// Código estable para cualquier endpoint malformado.
  static const String invalidCode = 'trusted_endpoint_invalid';

  /// Puerto TCP documentado del servidor de confianza.
  ///
  /// Se usa para desempatar endpoints HTTP cuando el dispositivo no guardó
  /// `address`/`port`: el endpoint con este puerto es el más probable.
  static const int defaultTrustPort = 8768;

  final PairingTransport transport;

  /// IP/hostname para HTTP o MAC para Bluetooth.
  final String host;

  /// Puerto TCP; solo HTTP y en el rango 1..65535.
  final int? port;

  /// Menor valor, mayor preferencia de conexión.
  final int? priority;

  /// Última vez que el endpoint respondió correctamente.
  final DateTime? lastOkAt;

  /// Devuelve una copia con [lastOkAt] actualizado tras una respuesta válida.
  TrustedEndpoint markOk(DateTime at) => TrustedEndpoint(
    transport: transport,
    host: host,
    port: port,
    priority: priority,
    lastOkAt: at,
  );

  /// Serializa el endpoint a un mapa canónico (claves ordenadas, sin nulos).
  Map<String, Object?> toMap() {
    final map = SplayTreeMap<String, Object?>()
      ..['transport'] = transport.wireName
      ..['host'] = host;
    if (port != null) map['port'] = port;
    if (priority != null) map['priority'] = priority;
    if (lastOkAt != null) {
      map['last_ok_at'] = lastOkAt!.toUtc().toIso8601String();
    }
    return map;
  }

  /// Parsea y valida un endpoint. Devuelve [invalidCode] ante cualquier dato
  /// inconsistente, sin lanzar.
  static Result<TrustedEndpoint> fromMap(Map<String, Object?> map) {
    final transportName = map['transport'];
    if (transportName is! String) return _invalid();
    final transport = PairingTransport.tryParse(transportName);
    if (transport == null) return _invalid();

    final host = map['host'];
    if (host is! String || host.isEmpty) return _invalid();

    final rawPort = map['port'];
    int? port;
    if (rawPort != null) {
      if (rawPort is! int) return _invalid();
      port = rawPort;
    }

    switch (transport) {
      case PairingTransport.http:
        if (port == null || port < 1 || port > 65535) return _invalid();
      case PairingTransport.bt:
        if (port != null) return _invalid();
    }

    final rawPriority = map['priority'];
    if (rawPriority != null && rawPriority is! int) return _invalid();

    final rawLastOkAt = map['last_ok_at'];
    DateTime? lastOkAt;
    if (rawLastOkAt != null) {
      if (rawLastOkAt is! String) return _invalid();
      lastOkAt = DateTime.tryParse(rawLastOkAt);
      if (lastOkAt == null) return _invalid();
    }

    return Success(
      TrustedEndpoint(
        transport: transport,
        host: host,
        port: port,
        priority: rawPriority as int?,
        lastOkAt: lastOkAt,
      ),
    );
  }

  static Result<TrustedEndpoint> _invalid() =>
      const Failure(InvalidOperation(invalidCode));

  @override
  List<Object?> get props => [transport, host, port, priority, lastOkAt];

  @override
  String toString() =>
      'TrustedEndpoint(transport: ${transport.wireName}, host: $host, '
      'port: ${port ?? '-'})';
}
