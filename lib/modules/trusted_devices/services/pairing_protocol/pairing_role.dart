// SPDX-License-Identifier: AGPL-3.0-or-later

/// Rol de un equipo dentro de un pareo.
///
/// El iniciador propone el `pairingId`; el respondedor acepta y aporta su
/// identidad y nonce. El rol viaja en el mensaje de confirmación para que un
/// `confirm` de un lado no se confunda con el del otro.
enum PairingRole {
  initiator('initiator'),
  responder('responder');

  const PairingRole(this.wireName);

  /// Nombre estable que viaja en el sobre de confirmación.
  final String wireName;

  /// Rol que debe tener el peer en un pareo; el confirm propio nunca es válido
  /// como confirm ajeno.
  PairingRole get opposite => switch (this) {
    PairingRole.initiator => PairingRole.responder,
    PairingRole.responder => PairingRole.initiator,
  };

  /// Parsea [value] sin lanzar: devuelve `null` si no es un rol conocido.
  static PairingRole? tryParse(String value) => switch (value) {
    'initiator' => PairingRole.initiator,
    'responder' => PairingRole.responder,
    _ => null,
  };
}
