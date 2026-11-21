// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

/// Códigos estables de error del aprovisionamiento cifrado.
///
/// Viajan en la API, el catálogo y la UI; no cambian sin actualizar a los
/// clientes. Ninguno describe secretos.
abstract final class TrustProvisioningErrorCodes {
  /// Sobre, parámetros o datos internamente inconsistentes.
  static const String invalid = 'trust_provisioning_invalid';

  /// El pedido o la ventana del saliente ya venció.
  static const String expired = 'trust_provisioning_expired';

  /// No hay pedido saliente ni entrante con ese `provisioningId`.
  static const String notFound = 'trust_provisioning_not_found';

  /// El nonce del solicitante ya fue consumido en el mismo dispositivo.
  static const String replay = 'trust_provisioning_replay';

  /// No se puede aprovisionar ningún servicio (pedido o datos vacíos).
  static const String empty = 'trust_provisioning_empty';

  /// AES-GCM no autenticó el sobre con la clave derivada.
  static const String decryptFailed = 'trust_provisioning_decrypt_failed';

  /// La firma Ed25519 del sobre no es válida.
  static const String signatureInvalid = 'trust_provisioning_signature_invalid';

  /// Los datos incluyen un servicio que el solicitante no pidió.
  static const String unknownKind = 'trust_provisioning_unknown_kind';

  /// El peer todavía no decidió; la UI puede reintentar la consulta.
  static const String pending = 'trust_provisioning_pending';

  /// El peer rechazó el aprovisionamiento.
  static const String rejected = 'trust_provisioning_rejected';

  /// El dispositivo no expone ningún endpoint para el transporte pedido.
  static const String noEndpoint = 'trust_provisioning_no_endpoint';

  /// El par no está en la libreta de confianza.
  static const String deviceNotFound = 'trusted_device_not_found';

  /// El dispositivo existe pero no tiene un endpoint utilizable.
  static const String endpointMissing = 'trusted_endpoint_missing';
}

/// Aprovisionamiento cifrado de WiFi y Bluetooth entre equipos de confianza.
///
/// El solicitante firma un pedido con su identidad Ed25519 y una clave X25519
/// efímera; el respondedor entrega los datos cifrados con AES-256-GCM usando
/// una clave derivada por HKDF. Ningún método lanza por flujo normal: los
/// fallos se devuelven como [Failure] con [AppError].
abstract interface class ITrustProvisioningService {
  /// Crea y envía un pedido a [deviceId].
  ///
  /// [kinds] no puede estar vacío ni repetido. [transport] fuerza el
  /// transporte; si es `null` se prefiere el último usado y luego el endpoint
  /// directo. Si el envío falla, el borrador saliente se descarta para no
  /// retener claves efímeras; un nuevo intento debe pedir otro
  /// `provisioningId`.
  Future<Result<ProvisioningRequestView>> requestProvisioning({
    required String deviceId,
    required List<ProvisioningKind> kinds,
    PairingTransport? transport,
  });

  /// Registra un pedido entrante firmado.
  ///
  /// Verifica firma, vencimiento y replay; es idempotente por `provisioningId`
  /// (un reintento idéntico devuelve la misma vista y no duplica la entrada).
  Future<Result<ProvisioningPendingView>> receiveRequest({
    required TrustProvisioningRequestPayload request,
    required PairingTransport transport,
  });

  /// Pedidos entrantes sin respuesta y todavía vigentes, más recientes primero.
  Future<Result<List<ProvisioningPendingView>>> pendingRequests();

  /// Aprueba un pedido entrante y cifra [data] para el solicitante.
  ///
  /// Si ya existía una respuesta para el mismo `provisioningId`, la devuelve
  /// sin volver a cifrar.
  Future<Result<ProvisioningResponseView>> confirmRequest({
    required String provisioningId,
    required TrustProvisioningData data,
  });

  /// Rechaza un pedido entrante sin cifrar datos.
  ///
  /// Idempotente: repetir el rechazo devuelve la misma respuesta.
  Future<Result<ProvisioningResponseView>> rejectRequest(String provisioningId);

  /// Consulta el peer y, si ya respondió, descifra y valida los datos.
  Future<Result<ProvisioningStatusView>> provisioningStatus(
    String provisioningId,
  );

  /// Sobre firmado de un pedido entrante, para el servidor de confianza.
  ///
  /// Devuelve `Success(null)` mientras está pendiente o si el id es
  /// desconocido. No expone el pedido original ni el material efímero.
  Future<Result<TrustProvisioningResponsePayload?>> responseFor(
    String provisioningId,
  );

  /// Libera un pedido saliente ya aplicado localmente.
  ///
  /// Se llama solo después de que WiFi/BT quedaron aplicados; si la aplicación
  /// falla, el estado listo se conserva para poder reintentar.
  Future<Result<void>> acknowledge(String provisioningId);
}
