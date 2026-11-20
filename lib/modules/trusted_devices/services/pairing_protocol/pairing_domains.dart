// SPDX-License-Identifier: AGPL-3.0-or-later

/// Dominios de firma del protocolo de pareo.
///
/// Cada etapa del pareo firma el mismo [PairingTranscript] con un prefijo
/// distinto para que una firma de `request` nunca sea válida como `accept` ni
/// como `confirm` (separación de dominios). El `enum` evita strings libres:
/// solo existen los tres dominios definidos acá.
enum PairingDomain {
  request('DD-PAIR-REQUEST-v1'),
  accept('DD-PAIR-ACCEPT-v1'),
  confirm('DD-PAIR-CONFIRM-v1');

  const PairingDomain(this.wireName);

  /// Prefijo estable que viaja en los bytes firmados.
  final String wireName;
}

/// Transporte por el que se intercambió el pareo.
///
/// El transporte forma parte del transcript y del `info` de la derivación SAS,
/// así una sesión iniciada por HTTP no puede reutilizarse por Bluetooth.
enum PairingTransport {
  http('http'),
  bt('bt');

  const PairingTransport(this.wireName);

  /// Nombre estable que viaja en el transcript.
  final String wireName;

  /// Parsea [value] sin lanzar: devuelve `null` si no es un transporte
  /// conocido.
  static PairingTransport? tryParse(String value) => switch (value) {
    'http' => PairingTransport.http,
    'bt' => PairingTransport.bt,
    _ => null,
  };
}
