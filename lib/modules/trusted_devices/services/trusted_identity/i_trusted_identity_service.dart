// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/ensure_identity/ensure_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/sign_identity/sign_identity_output.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_input.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/input_output/verify_identity/verify_identity_output.dart';

/// Identidad Ed25519 local y operaciones de firma/verificación.
///
/// Carga la identidad una sola vez y la mantiene en memoria; el material
/// privado no sale en ningún output. Ninguna variante lanza excepciones.
abstract interface class ITrustedIdentityService {
  /// Carga o crea la identidad local y devuelve su parte pública.
  Future<EnsureIdentityOutput> ensureIdentity(EnsureIdentityInput input);

  /// Firma [SignIdentityInput.message] con la identidad local.
  Future<SignIdentityOutput> sign(SignIdentityInput input);

  /// Verifica una firma contra una clave pública.
  Future<VerifyIdentityOutput> verify(VerifyIdentityInput input);
}
