// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/control_api/services/control_trust/input_output/control_trust_models.dart';

/// Gate de confianza del servidor de control.
///
/// Verifica que un cliente que se conecta sea un `TrustedDevice` aceptado por el
/// operador y firma el ACK del handshake con la identidad local. No conoce
/// transportes: TCP, HTTP/WS y Bluetooth lo consumen con el mismo contrato.
abstract interface class IControlTrustGate {
  /// 32 bytes aleatorios para un challenge nuevo.
  List<int> newChallenge();

  /// Verifica la firma del cliente contra un dispositivo de confianza.
  Future<AuthenticateControlOutput> authenticate(
    AuthenticateControlInput input,
  );

  /// Firma el ACK del handshake con la identidad local.
  Future<SignControlHelloOutput> signHello(SignControlHelloInput input);
}
