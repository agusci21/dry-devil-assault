import 'package:equatable/equatable.dart';

/// Sobre NDJSON del protocolo de control.
///
/// En disco/viaje el sobre es plano: `v`, `id`, `type` y el resto de las claves
/// son el [payload]. En memoria se mantienen separados para que cada handler
/// lea solo su carga útil.
final class ControlEnvelope extends Equatable {
  const ControlEnvelope({
    this.version = 1,
    required this.id,
    required this.type,
    this.payload = const {},
  });

  /// Versión del protocolo. Hoy siempre `1`.
  final int version;

  /// Identificador de correlación asignado por el cliente.
  final String id;

  /// Tipo de mensaje (`hello`, `catalog`, `execute`, …).
  final String type;

  /// Campos específicos del tipo de mensaje.
  final Map<String, dynamic> payload;

  /// Serializa aplanando el payload junto a `v`, `id` y `type`.
  Map<String, dynamic> toJson() {
    return {'v': version, 'id': id, 'type': type, ...payload};
  }

  /// Parsea un sobre plano.
  ///
  /// Lanza [FormatException] si `id` o `type` faltan o no son texto. `v`
  /// ausente o no entero cae en la versión por defecto (`1`); el resto de las
  /// claves (menos `v`, `id`, `type`) pasan a [payload].
  factory ControlEnvelope.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final type = json['type'];
    if (id is! String || type is! String) {
      throw const FormatException('missing_envelope_field');
    }

    final rawVersion = json['v'];
    final payload = <String, dynamic>{
      for (final entry in json.entries)
        if (entry.key != 'v' && entry.key != 'id' && entry.key != 'type')
          entry.key: entry.value,
    };

    return ControlEnvelope(
      version: rawVersion is int ? rawVersion : 1,
      id: id,
      type: type,
      payload: payload,
    );
  }

  @override
  List<Object?> get props => [version, id, type, payload];
}
