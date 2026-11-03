import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';

/// Endpoint del bridge OpenVAS que el operador eligió conservar.
///
/// Solo guarda lo necesario para reconstruir [baseUrl]: el bridge no usa
/// autenticación, así que no se persiste ningún secreto.
final class OpenVasEndpoint extends Equatable {
  const OpenVasEndpoint({
    required this.host,
    this.port = defaultPort,
    this.mode = GvmServerMode.lan,
  });

  /// Endpoint del bridge local accesible por loopback.
  const OpenVasEndpoint.local({this.port = defaultPort})
    : host = loopbackHost,
      mode = GvmServerMode.local;

  /// Puerto fijo publicado por el compose de OpenVAS.
  static const int defaultPort = 9391;

  /// Host loopback usado por el bridge local.
  static const String loopbackHost = '127.0.0.1';

  /// Host o IPv4 del bridge.
  final String host;

  /// Puerto HTTP del bridge.
  final int port;

  /// Cómo se descubrió o eligió el servidor.
  final GvmServerMode mode;

  /// URL base del bridge, por ejemplo `http://192.168.1.10:9391`.
  String get baseUrl => 'http://$host:$port';

  Map<String, Object?> toMap() {
    return {'host': host, 'port': port, 'mode': mode.name};
  }

  /// Parsea un endpoint persistido de forma tolerante.
  ///
  /// Nunca lanza: devuelve `null` cuando el documento no es un mapa, el host
  /// falta o no es un texto no vacío, o el puerto no es un entero en
  /// `1..65535`. Un puerto ausente usa [defaultPort] y un modo ausente o
  /// desconocido cae en [GvmServerMode.lan].
  static OpenVasEndpoint? fromMap(Object? raw) {
    if (raw is! Map) return null;

    final map = <String, Object?>{
      for (final entry in raw.entries) '${entry.key}': entry.value,
    };

    final rawHost = map['host'];
    if (rawHost is! String) return null;
    final host = rawHost.trim();
    if (host.isEmpty) return null;

    final rawPort = map['port'];
    final int port;
    if (rawPort == null) {
      port = defaultPort;
    } else if (rawPort is int && rawPort >= 1 && rawPort <= 65535) {
      port = rawPort;
    } else {
      return null;
    }

    final rawMode = map['mode'];
    return OpenVasEndpoint(
      host: host,
      port: port,
      mode: _modeFromName(rawMode is String ? rawMode : null),
    );
  }

  /// Resuelve el modo por [GvmServerMode.name]; desconocido cae en `lan`.
  static GvmServerMode _modeFromName(String? name) {
    for (final mode in GvmServerMode.values) {
      if (mode.name == name) return mode;
    }
    return GvmServerMode.lan;
  }

  @override
  List<Object?> get props => [host, port, mode];
}
