// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/i_apply_trust_provisioning_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/input_output/apply_trust_provisioning_output.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_adapter.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_peer_lister.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_devices_engine/trusted_devices_engine.dart';

/// Servidor HTTP del protocolo de confianza.
///
/// Expone las rutas públicas que mueven los sobres firmados (`request`,
/// `confirm`, `ping`, `unpair`) y las rutas de administración que operan el
/// mismo [TrustedDevicesEngine] que usan la UI, la control API y la TUI. No
/// contiene lógica de dominio: valida JSON, delega en el engine y traduce los
/// [AppError] a status HTTP. Sin Flutter y sin Hive.
final class TrustHttpServer {
  TrustHttpServer({
    required TrustedDevicesEngine engine,
    required TrustAdminTokenStore adminTokens,
    ITrustProvisioningService? provisioning,
    IApplyTrustProvisioningUseCase? provisioningApplier,
    int port = 8768,
    String bindAddress = '0.0.0.0',
    IAppLogger logger = const NoopAppLogger(),
    bool Function()? bluetoothBridgeRunning,
    IBtPeerLister? bluetoothPeers,
    IBtAdapter? bluetoothAdapter,
    Future<bool> Function()? ensureBluetoothBridge,
  }) : _engine = engine,
       _adminTokens = adminTokens,
       _provisioning = provisioning,
       _provisioningApplier = provisioningApplier,
       _port = port,
       _bindAddress = bindAddress,
       _logger = logger,
       _bluetoothBridgeRunning = bluetoothBridgeRunning,
       _bluetoothPeers = bluetoothPeers ?? const BtPeerLister(),
       _bluetoothAdapter = bluetoothAdapter,
       _ensureBluetoothBridge = ensureBluetoothBridge;

  /// Tope del cuerpo de una petición: 64 KiB.
  static const int maxBodyBytes = 64 * 1024;

  static const int _healthVersion = 1;

  static const String _tooLargeCode = 'trust_request_too_large';
  static const String _unauthorizedCode = 'trust_unauthorized';
  static const String _invalidRequestCode = 'trust_request_invalid';
  static const String _routeNotFoundCode = 'trust_route_not_found';
  static const String _bindFailedCode = 'trust_server_bind_failed';
  static const String _serverErrorCode = 'trust_server_error';
  static const String _provisioningUnavailableCode =
      'trust_provisioning_unavailable';
  static const String _transportHeader = 'x-dry-devil-transport';

  /// Códigos de pareo que se responden como conflicto (409).
  static const Set<String> _conflictCodes = <String>{
    'pairing_rejected',
    'pairing_cancelled',
    'pairing_expired',
    'pairing_duplicate',
    'pairing_too_many_pending',
    'pairing_rate_limited',
    'pairing_already_confirmed',
  };

  final TrustedDevicesEngine _engine;
  final TrustAdminTokenStore _adminTokens;
  final ITrustProvisioningService? _provisioning;
  final IApplyTrustProvisioningUseCase? _provisioningApplier;
  final int _port;
  final String _bindAddress;
  final IAppLogger _logger;
  final bool Function()? _bluetoothBridgeRunning;
  final IBtPeerLister _bluetoothPeers;
  final IBtAdapter? _bluetoothAdapter;
  final Future<bool> Function()? _ensureBluetoothBridge;

  DateTime? _lastBluetoothBridgeAttempt;

  static const Duration _bluetoothBridgeRetryInterval = Duration(seconds: 20);

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  String? _token;

  /// MAC de Bluetooth ya resuelta y cuándo se resolvió.
  ///
  /// Solo se cachea el éxito: un fallo se reintenta en la próxima llamada.
  String? _bluetoothAddress;
  DateTime? _bluetoothAddressResolvedAt;

  /// Estado del adaptador Bluetooth cacheado por unos segundos.
  ///
  /// La UI consulta `/trust/transport` cada segundo; `bluetoothctl`/`btmgmt`
  /// no deben ejecutarse en cada sondeo.
  BtAdapterState? _bluetoothAdapterState;
  DateTime? _bluetoothAdapterResolvedAt;

  static const Duration _bluetoothAdapterTtl = Duration(seconds: 5);

  /// `true` mientras el socket está escuchando.
  bool get isRunning => _server != null;

  /// Puerto real cuando está arriba; el configurado en caso contrario.
  int get port => _server?.port ?? _port;

  /// Crea el token de administración (si falta) y abre el listener.
  ///
  /// Idempotente: si ya está arriba devuelve el puerto real sin revalidar el
  /// token ni volver a escuchar.
  Future<Result<int>> start() async {
    final running = _server;
    if (running != null) return Success(running.port);

    final ensured = await _adminTokens.ensure();
    final String token;
    switch (ensured) {
      case Failure<String>(:final error):
        return Failure<int>(error);
      case Success<String>(:final value):
        token = value;
    }

    try {
      final server = await HttpServer.bind(_bindAddress, _port);
      final subscription = server.listen(
        _handle,
        onError: (Object error) => _logger.error(
          'trust_server.listen_error',
          'Error en el listener HTTP de confianza.',
          data: <String, Object?>{'error': '$error'},
        ),
      );
      _server = server;
      _token = token;
      _subscription = subscription;
      return Success(server.port);
    } on SocketException catch (error) {
      _reset();
      _logger.error(
        'trust_server.bind_failed',
        'No se pudo abrir el servidor HTTP de confianza.',
        data: <String, Object?>{'bind': _bindAddress, 'port': _port},
      );
      return Failure<int>(CouldNotExecute(_bindFailedCode, details: '$error'));
    } on Object catch (error) {
      _reset();
      _logger.error(
        'trust_server.start_failed',
        'Fallo inesperado al arrancar el servidor de confianza.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure<int>(CouldNotExecute(_bindFailedCode, details: '$error'));
    }
  }

  void _reset() {
    _subscription = null;
    _server = null;
    _token = null;
  }

  /// Cierra el listener y cancela la suscripción. Idempotente.
  Future<void> stop() async {
    final subscription = _subscription;
    final server = _server;
    _subscription = null;
    _server = null;
    _token = null;
    if (subscription != null) await subscription.cancel();
    if (server != null) await server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final method = request.method;
      final path = request.uri.path;

      if (method == 'GET' && path == '/trust/health') {
        await _sendJson(request.response, HttpStatus.ok, <String, Object?>{
          'ok': true,
          'service': 'trust',
          'version': _healthVersion,
        });
        return;
      }
      if (method == 'POST' && path == '/trust/pairing/request') {
        await _handlePairingRequest(request);
        return;
      }
      if (method == 'POST' && path == '/trust/pairing/confirm') {
        await _handlePairingConfirm(request);
        return;
      }
      if (method == 'POST' && path == '/trust/ping') {
        await _handleReceivePing(request);
        return;
      }
      if (method == 'POST' && path == '/trust/unpair') {
        await _handleReceiveUnpair(request);
        return;
      }
      if (method == 'POST' && path == '/trust/provisioning/request') {
        await _handleProvisioningRequest(request);
        return;
      }
      if (method == 'POST' && path == '/trust/provisioning/remote-status') {
        await _handleProvisioningRemoteStatus(request);
        return;
      }

      if (!_isAdminPath(method, path)) {
        await _sendError(request.response, const NotFound(_routeNotFoundCode));
        return;
      }
      if (!_isLoopback(request) || !_isAdmin(request)) {
        await _sendError(
          request.response,
          const InvalidOperation(_unauthorizedCode),
        );
        return;
      }
      await _handleAdmin(request);
    } on Object catch (error, stack) {
      _logger.error(
        'trust_server.request_failed',
        'Fallo inesperado en una petición de confianza.',
        data: <String, Object?>{'error': '$error', 'stack': '$stack'},
      );
      await _failQuietly(
        request.response,
        const CouldNotExecute(_serverErrorCode),
      );
    }
  }

  Future<void> _handlePairingRequest(HttpRequest request) async {
    final response = request.response;
    final raw = await _readBytes(request);
    if (raw is Failure<List<int>>) {
      await _sendError(response, raw.error);
      return;
    }
    final body = (raw as Success<List<int>>).value;

    final decoded = PairingPayloadCodec.decodeRequest(body);
    if (decoded is Failure<PairingRequestPayload>) {
      await _sendError(response, decoded.error);
      return;
    }

    final output = await _engine.receiveRequest(
      ReceivePairingRequestInput(
        payload: (decoded as Success<PairingRequestPayload>).value,
        rawBytes: body,
        responderEndpoints: await _responderEndpoints(request),
      ),
    );
    switch (output) {
      case ReceivePairingRequestFailed(:final error):
        await _sendError(response, error);
      case ReceivePairingRequestSuccess(:final accept):
        await _sendBytes(
          response,
          HttpStatus.ok,
          PairingPayloadCodec.encodeAccept(accept),
        );
    }
  }

  Future<void> _handlePairingConfirm(HttpRequest request) async {
    final response = request.response;
    final raw = await _readBytes(request);
    if (raw is Failure<List<int>>) {
      await _sendError(response, raw.error);
      return;
    }

    final decoded = PairingPayloadCodec.decodeConfirm(
      (raw as Success<List<int>>).value,
    );
    if (decoded is Failure<PairingConfirmPayload>) {
      await _sendError(response, decoded.error);
      return;
    }

    final output = await _engine.receiveConfirm(
      ReceivePairingConfirmInput(
        payload: (decoded as Success<PairingConfirmPayload>).value,
      ),
    );
    switch (output) {
      case PairingConfirmFailed(:final error):
        await _sendError(response, error);
      case PairingConfirmSuccess(:final localConfirmPayload):
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'local_confirm': localConfirmPayload == null
              ? null
              : base64Encode(
                  PairingPayloadCodec.encodeConfirm(localConfirmPayload),
                ),
        });
    }
  }

  Future<void> _handleReceivePing(HttpRequest request) async {
    final response = request.response;
    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }

    final payload = TrustPingPayload.fromMap(
      (json as Success<Map<String, dynamic>>).value,
    );
    if (payload == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final result = await _engine.receivePing(payload);
    await result.fold(
      onSuccess: (pong) => _sendJson(response, HttpStatus.ok, pong.toMap()),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleReceiveUnpair(HttpRequest request) async {
    final response = request.response;
    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }

    final payload = TrustUnpairPayload.fromMap(
      (json as Success<Map<String, dynamic>>).value,
    );
    if (payload == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final result = await _engine.receiveUnpair(payload);
    await result.fold(
      onSuccess: (_) =>
          _sendJson(response, HttpStatus.ok, <String, Object?>{'ok': true}),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningRequest(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }
    final payload = TrustProvisioningRequestPayload.fromMap(
      (json as Success<Map<String, dynamic>>).value,
    );
    if (payload == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final result = await provisioning.receiveRequest(
      request: payload,
      transport: _provisioningTransport(request),
    );
    await result.fold(
      onSuccess: (view) => _sendJson(response, HttpStatus.accepted, {
        'provisioning_id': view.provisioningId,
        'status': 'pending',
      }),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningRemoteStatus(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }
    final provisioningId = _readNonEmpty(
      (json as Success<Map<String, dynamic>>).value['provisioning_id'],
    );
    if (provisioningId == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final result = await provisioning.responseFor(provisioningId);
    await result.fold(
      onSuccess: (payload) => _sendJson(
        response,
        HttpStatus.ok,
        payload == null
            ? <String, Object?>{'status': 'pending'}
            : <String, Object?>{'status': 'ready', 'response': payload.toMap()},
      ),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningStart(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }
    final body = (json as Success<Map<String, dynamic>>).value;
    final deviceId = _readNonEmpty(body['device_id']);
    final rawKinds = body['kinds'];
    final kinds = _readProvisioningKinds(rawKinds);
    if (deviceId == null || kinds == null || kinds.isEmpty) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    PairingTransport? transport;
    final rawTransport = body['transport'];
    if (rawTransport != null) {
      if (rawTransport is! String) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      transport = PairingTransport.tryParse(rawTransport);
      if (transport == null) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
    }

    final result = await provisioning.requestProvisioning(
      deviceId: deviceId,
      kinds: kinds,
      transport: transport,
    );
    await result.fold(
      onSuccess: (view) => _sendJson(response, HttpStatus.ok, view.toMap()),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningPoll(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final provisioningId = await _readProvisioningId(request);
    if (provisioningId == null) return;

    final result = await provisioning.provisioningStatus(provisioningId);
    await result.fold(
      onSuccess: (view) => _sendJson(response, HttpStatus.ok, view.toMap()),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningPending(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final result = await provisioning.pendingRequests();
    await result.fold(
      onSuccess: (views) => _sendJson(response, HttpStatus.ok, {
        'pending': <Object?>[for (final view in views) view.toMap()],
      }),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningConfirm(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }
    final body = (json as Success<Map<String, dynamic>>).value;
    final provisioningId = _readNonEmpty(body['provisioning_id']);
    final rawData = body['data'];
    if (provisioningId == null || rawData is! Map) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }
    final data = TrustProvisioningData.fromMap(<String, dynamic>{
      for (final entry in rawData.entries) '${entry.key}': entry.value,
    });
    if (data == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final result = await provisioning.confirmRequest(
      provisioningId: provisioningId,
      data: data,
    );
    await result.fold(
      onSuccess: (view) => _sendJson(response, HttpStatus.ok, view.toMap()),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<void> _handleProvisioningApply(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    final applier = _provisioningApplier;
    if (provisioning == null || applier == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(response, json.error);
      return;
    }
    final body = (json as Success<Map<String, dynamic>>).value;
    final provisioningId = _readNonEmpty(body['provisioning_id']);
    final deviceId = _readNonEmpty(body['device_id']);
    if (provisioningId == null || deviceId == null) {
      await _sendError(response, const InvalidOperation(_invalidRequestCode));
      return;
    }

    final status = await provisioning.provisioningStatus(provisioningId);
    if (status is Failure<ProvisioningStatusView>) {
      await _sendError(response, status.error);
      return;
    }
    final view = (status as Success<ProvisioningStatusView>).value;
    switch (view.state) {
      case ProvisioningState.pending:
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'provisioning_id': provisioningId,
          'state': 'pending',
          'applied_kinds': const <String>[],
          'missing_kinds': <String>[
            for (final kind in view.missingKinds) kind.wireName,
          ],
          'expires_at': view.expiresAt.toUtc().toIso8601String(),
        });
        return;
      case ProvisioningState.rejected:
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'provisioning_id': provisioningId,
          'state': 'rejected',
          'applied_kinds': const <String>[],
          'missing_kinds': <String>[
            for (final kind in view.missingKinds) kind.wireName,
          ],
          'expires_at': view.expiresAt.toUtc().toIso8601String(),
        });
        return;
      case ProvisioningState.expired:
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'provisioning_id': provisioningId,
          'state': 'expired',
          'applied_kinds': const <String>[],
          'missing_kinds': <String>[
            for (final kind in view.missingKinds) kind.wireName,
          ],
          'expires_at': view.expiresAt.toUtc().toIso8601String(),
        });
        return;
      case ProvisioningState.ready:
        final data = view.data;
        if (data == null) {
          await _sendError(
            response,
            const InvalidOperation(TrustProvisioningErrorCodes.invalid),
          );
          return;
        }
        final applied = await applier.execute(
          ApplyTrustProvisioningInput(deviceId: deviceId, data: data),
        );
        switch (applied) {
          case ApplyTrustProvisioningSuccess(
            :final appliedKinds,
            :final ssid,
            :final bluetoothAddress,
          ):
            await provisioning.acknowledge(provisioningId);
            await _sendJson(response, HttpStatus.ok, <String, Object?>{
              'provisioning_id': provisioningId,
              'state': 'applied',
              'applied_kinds': <String>[
                for (final kind in appliedKinds) kind.wireName,
              ],
              'missing_kinds': <String>[
                for (final kind in view.missingKinds) kind.wireName,
              ],
              'expires_at': view.expiresAt.toUtc().toIso8601String(),
              'ssid': ?ssid,
              'bluetooth_address': ?bluetoothAddress,
            });
          case ApplyTrustProvisioningFailed(:final error):
            // El estado listo queda retenido para que el operador reintente.
            await _sendError(response, error);
        }
        return;
    }
  }

  Future<void> _handleProvisioningReject(HttpRequest request) async {
    final response = request.response;
    final provisioning = _provisioning;
    if (provisioning == null) {
      await _sendProvisioningUnavailable(response);
      return;
    }

    final provisioningId = await _readProvisioningId(request);
    if (provisioningId == null) return;

    final result = await provisioning.rejectRequest(provisioningId);
    await result.fold(
      onSuccess: (view) => _sendJson(response, HttpStatus.ok, view.toMap()),
      onFailure: (error) => _sendError(response, error),
    );
  }

  Future<String?> _readProvisioningId(HttpRequest request) async {
    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(request.response, json.error);
      return null;
    }
    final provisioningId = _readNonEmpty(
      (json as Success<Map<String, dynamic>>).value['provisioning_id'],
    );
    if (provisioningId == null) {
      await _sendError(
        request.response,
        const InvalidOperation(_invalidRequestCode),
      );
      return null;
    }
    return provisioningId;
  }

  static List<ProvisioningKind>? _readProvisioningKinds(Object? raw) {
    if (raw is! List) return null;
    final kinds = <ProvisioningKind>[];
    for (final item in raw) {
      if (item is! String) return null;
      final kind = ProvisioningKind.tryParse(item);
      if (kind == null || kinds.contains(kind)) return null;
      kinds.add(kind);
    }
    return kinds;
  }

  PairingTransport _provisioningTransport(HttpRequest request) {
    final remote = request.connectionInfo?.remoteAddress;
    final loopback = remote?.isLoopback ?? false;
    if (loopback && request.headers.value(_transportHeader) == 'bt') {
      return PairingTransport.bt;
    }
    return PairingTransport.http;
  }

  static Future<void> _sendProvisioningUnavailable(HttpResponse response) =>
      _sendJson(response, HttpStatus.serviceUnavailable, <String, Object?>{
        'error': <String, Object?>{
          'code': _provisioningUnavailableCode,
          'message': 'Aprovisionamiento no disponible.',
        },
      });

  Future<void> _handleAdmin(HttpRequest request) async {
    final response = request.response;
    final method = request.method;
    final path = request.uri.path;

    if (method == 'GET' && path == '/trust/identity') {
      final identity = await _engine.getIdentity();
      await identity.fold(
        onSuccess: (value) => _sendJson(response, HttpStatus.ok, value.toMap()),
        onFailure: (error) => _sendError(response, error),
      );
      return;
    }

    if (method == 'GET' && path == '/trust/transport') {
      final adapter = await _bluetoothAdapterSnapshot();
      var bridge = _bluetoothBridgeRunning?.call() ?? false;
      // Recuperación en caliente: si el adaptador ya está listo y el puente
      // murió (por ejemplo, el operador encendió Bluetooth después de abrir
      // la app), se reintenta el bind sin reiniciar la aplicación.
      if (!bridge &&
          _port != 0 &&
          (adapter?.ready ?? false) &&
          (_ensureBluetoothBridge != null)) {
        final now = DateTime.now();
        final last = _lastBluetoothBridgeAttempt;
        if (last == null ||
            now.difference(last) >= _bluetoothBridgeRetryInterval) {
          _lastBluetoothBridgeAttempt = now;
          if (await _ensureBluetoothBridge.call()) {
            bridge = true;
          } else {
            bridge = _bluetoothBridgeRunning?.call() ?? false;
          }
        }
      }
      final payload = <String, Object?>{
        'ok': true,
        'http_port': port,
        'bluetooth_address': await _localBluetoothAddress(),
        'bluetooth_channel': 2,
        'bluetooth_bridge': bridge,
      };
      if (adapter != null) {
        payload['bluetooth_powered'] = adapter.powered;
        payload['bluetooth_connectable'] = adapter.connectable;
        payload['bluetooth_blocked'] = adapter.blocked;
      }
      await _sendJson(response, HttpStatus.ok, payload);
      return;
    }

    if (method == 'GET' && path == '/trust/devices') {
      final devices = await _engine.listDevices();
      await devices.fold(
        onSuccess: (value) => _sendJson(response, HttpStatus.ok, {
          'devices': <Object?>[for (final device in value) device.toMap()],
        }),
        onFailure: (error) => _sendError(response, error),
      );
      return;
    }

    if (method == 'GET' && path == '/trust/bluetooth/devices') {
      await _sendJson(response, HttpStatus.ok, <String, Object?>{
        'devices': <Object?>[
          for (final peer in await _bluetoothPeers.list()) peer.toMap(),
        ],
      });
      return;
    }

    if (method == 'POST' && path == '/trust/bluetooth/scan') {
      await _sendJson(response, HttpStatus.ok, <String, Object?>{
        'devices': <Object?>[
          for (final peer in await _bluetoothPeers.scan()) peer.toMap(),
        ],
      });
      return;
    }

    if (method == 'GET' && path == '/trust/pairing/pending') {
      switch (await _engine.pending()) {
        case PendingPairingsFailed(:final error):
          await _sendError(response, error);
        case PendingPairingsSuccess(:final sessions):
          await _sendJson(response, HttpStatus.ok, <String, Object?>{
            'sessions': <Object?>[
              for (final session in sessions) session.toMap(),
            ],
          });
      }
      return;
    }

    if (method == 'GET' && path == '/trust/pairing/status') {
      final pairingId = _queryValue(request, 'pairing_id');
      if (pairingId == null) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      await _sendPairingSession(
        response,
        await _engine.status(PairingIdInput(pairingId: pairingId)),
      );
      return;
    }

    if (method == 'POST' && path == '/trust/pairing/start') {
      final json = await _readJson(request);
      if (json is Failure<Map<String, dynamic>>) {
        await _sendError(response, json.error);
        return;
      }
      final endpoint = TrustedEndpoint.fromMap(
        (json as Success<Map<String, dynamic>>).value,
      );
      if (endpoint is Failure<TrustedEndpoint>) {
        await _sendError(response, endpoint.error);
        return;
      }
      final output = await _engine.start(
        StartPairingInput(
          endpoint: (endpoint as Success<TrustedEndpoint>).value,
          localEndpoints: await _localEndpoints(),
        ),
      );
      await _sendPairingSession(response, output);
      return;
    }

    if (method == 'POST' && path == '/trust/pairing/refresh') {
      final pairingId = await _readPairingId(request);
      if (pairingId == null) return;
      await _sendPairingSession(
        response,
        await _engine.refresh(PairingIdInput(pairingId: pairingId)),
      );
      return;
    }

    if (method == 'POST' && path == '/trust/pairing/local-confirm') {
      final json = await _readJson(request);
      if (json is Failure<Map<String, dynamic>>) {
        await _sendError(response, json.error);
        return;
      }
      final body = (json as Success<Map<String, dynamic>>).value;
      final pairingId = _readNonEmpty(body['pairing_id']);
      if (pairingId == null) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      final String? sas;
      final rawSas = body['sas'];
      if (rawSas == null) {
        sas = null;
      } else if (rawSas is String) {
        final trimmed = rawSas.trim();
        sas = trimmed.isEmpty ? null : trimmed;
      } else {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      await _sendPairingSession(
        response,
        await _engine.confirm(
          LocalConfirmPairingInput(pairingId: pairingId, sas: sas),
        ),
      );
      return;
    }

    if (method == 'POST' && path == '/trust/pairing/local-reject') {
      final pairingId = await _readPairingId(request);
      if (pairingId == null) return;
      await _sendPairingSession(
        response,
        await _engine.reject(PairingIdInput(pairingId: pairingId)),
      );
      return;
    }

    if (method == 'POST' && path == '/trust/pairing/local-cancel') {
      final pairingId = await _readPairingId(request);
      if (pairingId == null) return;
      await _sendPairingSession(
        response,
        await _engine.cancel(PairingIdInput(pairingId: pairingId)),
      );
      return;
    }

    if (method == 'DELETE') {
      final deviceId = _deviceIdFromPath(path);
      if (deviceId == null) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      final result = await _engine.unpair(deviceId);
      await result.fold(
        onSuccess: (value) => _sendJson(response, HttpStatus.ok, {
          'ok': true,
          'peer_notified': value.peerNotified,
        }),
        onFailure: (error) => _sendError(response, error),
      );
      return;
    }

    if (method == 'POST' && path == '/trust/ping/start') {
      final json = await _readJson(request);
      if (json is Failure<Map<String, dynamic>>) {
        await _sendError(response, json.error);
        return;
      }
      final body = (json as Success<Map<String, dynamic>>).value;
      final deviceId = _readNonEmpty(body['device_id']);
      if (deviceId == null) {
        await _sendError(response, const InvalidOperation(_invalidRequestCode));
        return;
      }
      PairingTransport? transport;
      final rawTransport = body['transport'];
      if (rawTransport != null) {
        if (rawTransport is! String) {
          await _sendError(
            response,
            const InvalidOperation(_invalidRequestCode),
          );
          return;
        }
        transport = PairingTransport.tryParse(rawTransport);
        if (transport == null) {
          await _sendError(
            response,
            const InvalidOperation(_invalidRequestCode),
          );
          return;
        }
      }
      final result = await _engine.ping(deviceId, transport: transport);
      await result.fold(
        onSuccess: (value) => _sendJson(response, HttpStatus.ok, {
          'ok': true,
          'ping_id': value.pingId,
          'latency_ms': value.latency.inMilliseconds,
          'device': value.device.toMap(),
        }),
        onFailure: (error) => _sendError(response, error),
      );
      return;
    }

    if (method == 'GET' && path == '/trust/events') {
      final rawSince = request.uri.queryParameters['since'];
      int? since;
      if (rawSince != null) {
        since = int.tryParse(rawSince);
        if (since == null) {
          await _sendError(
            response,
            const InvalidOperation(_invalidRequestCode),
          );
          return;
        }
      }
      final events = _engine.eventsSince(since);
      final next = events.isEmpty ? (since ?? 0) : events.last.id;
      await _sendJson(response, HttpStatus.ok, <String, Object?>{
        'events': <Object?>[for (final event in events) event.toMap()],
        'next': next,
      });
      return;
    }

    if (method == 'POST' && path == '/trust/provisioning/start') {
      await _handleProvisioningStart(request);
      return;
    }
    if (method == 'POST' && path == '/trust/provisioning/poll') {
      await _handleProvisioningPoll(request);
      return;
    }
    if (method == 'GET' && path == '/trust/provisioning/pending') {
      await _handleProvisioningPending(request);
      return;
    }
    if (method == 'POST' && path == '/trust/provisioning/confirm') {
      await _handleProvisioningConfirm(request);
      return;
    }
    if (method == 'POST' && path == '/trust/provisioning/reject') {
      await _handleProvisioningReject(request);
      return;
    }
    if (method == 'POST' && path == '/trust/provisioning/apply') {
      await _handleProvisioningApply(request);
      return;
    }

    await _sendError(response, const NotFound(_routeNotFoundCode));
  }

  Future<void> _sendPairingSession(
    HttpResponse response,
    PairingSessionOutput output,
  ) async {
    switch (output) {
      case PairingSessionFailed(:final error):
        await _sendError(response, error);
      case PairingSessionSuccess(:final view):
        await _sendJson(response, HttpStatus.ok, <String, Object?>{
          'session': view.toMap(),
        });
    }
  }

  /// Lee `pairing_id` del cuerpo JSON y responde 400 si falta.
  ///
  /// Devuelve `null` cuando ya envió la respuesta de error.
  Future<String?> _readPairingId(HttpRequest request) async {
    final json = await _readJson(request);
    if (json is Failure<Map<String, dynamic>>) {
      await _sendError(request.response, json.error);
      return null;
    }
    final pairingId = _readNonEmpty(
      (json as Success<Map<String, dynamic>>).value['pairing_id'],
    );
    if (pairingId == null) {
      await _sendError(
        request.response,
        const InvalidOperation(_invalidRequestCode),
      );
      return null;
    }
    return pairingId;
  }

  /// Endpoints propios publicados al peer: primero el `Host` de la petición y
  /// luego las IPv4 locales, sin duplicados.
  ///
  /// El `Host` se descarta si es loopback: una petición que entra por el
  /// puente Bluetooth puede traer `127.0.0.1`, que no sirve al peer.
  Future<List<TrustedEndpoint>> _responderEndpoints(HttpRequest request) async {
    final endpoints = <TrustedEndpoint>[];

    final hostHeader = request.headers.value(HttpHeaders.hostHeader);
    if (hostHeader != null) {
      final uri = Uri.tryParse('http://$hostHeader');
      if (uri != null && uri.host.isNotEmpty && !_isLoopbackHost(uri.host)) {
        endpoints.add(
          TrustedEndpoint(
            transport: PairingTransport.http,
            host: uri.host,
            port: uri.hasPort ? uri.port : 80,
            priority: 0,
          ),
        );
      }
    }

    endpoints.addAll(await _localEndpoints());
    return _dedupeEndpoints(endpoints);
  }

  /// IPv4 locales no virtuales, con el puerto real del servidor.
  ///
  /// Las interfaces con ruta default van primero para que el peer use la ruta
  /// que realmente lo alcanza. Al final se publica, si existe, la MAC local de
  /// Bluetooth: todavía no habilita el transporte, solo deja el endpoint listo.
  Future<List<TrustedEndpoint>> _localEndpoints() async {
    final server = _server;
    if (server == null) return const <TrustedEndpoint>[];

    // Sin `/proc/net/route` se cae a la lista de interfaces sin ordenar.
    final defaultInterfaces = await _defaultRouteInterfaces();
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final ordered = <NetworkInterface>[
        for (final interface in interfaces)
          if (defaultInterfaces.contains(interface.name)) interface,
        for (final interface in interfaces)
          if (!defaultInterfaces.contains(interface.name)) interface,
      ];

      final endpoints = <TrustedEndpoint>[];
      var priority = 0;
      for (final interface in ordered) {
        if (_isVirtualInterface(interface.name)) continue;
        for (final address in interface.addresses) {
          if (_isUnusableAddress(address.address)) continue;
          endpoints.add(
            TrustedEndpoint(
              transport: PairingTransport.http,
              host: address.address,
              port: server.port,
              priority: priority,
            ),
          );
          priority++;
        }
      }

      final mac = await _localBluetoothAddress();
      if (mac != null) {
        endpoints.add(
          TrustedEndpoint(
            transport: PairingTransport.bt,
            host: mac,
            priority: 0,
          ),
        );
      }
      return endpoints;
    } on Object catch (error) {
      _logger.warning(
        'trust_server.local_endpoints_failed',
        'No se pudieron enumerar las interfaces locales.',
        data: <String, Object?>{'error': '$error'},
      );
      return const <TrustedEndpoint>[];
    }
  }

  /// Nombres de interfaz con ruta default (`00000000/00000000`) en
  /// `/proc/net/route`; vacío si el archivo no está o no se puede leer.
  Future<Set<String>> _defaultRouteInterfaces() async {
    try {
      final content = await File('/proc/net/route').readAsString();
      final defaults = <String>{};
      for (final line in content.split('\n').skip(1)) {
        final fields = line.trim().split(RegExp(r'\s+'));
        if (fields.length < 8) continue;
        final interface = fields[0];
        final destination = fields[1];
        final mask = fields[7];
        if (interface.isEmpty) continue;
        if (destination == '00000000' && mask == '00000000') {
          defaults.add(interface);
        }
      }
      return defaults;
    } on Object catch (error) {
      _logger.warning(
        'trust_server.route_table_failed',
        'No se pudo leer la tabla de rutas local.',
        data: <String, Object?>{'error': '$error'},
      );
      return const <String>{};
    }
  }

  /// Estado del adaptador cacheado para no ejecutar BlueZ en cada sondeo.
  Future<BtAdapterState?> _bluetoothAdapterSnapshot() async {
    final adapter = _bluetoothAdapter;
    if (adapter == null) return null;
    final cached = _bluetoothAdapterState;
    final resolvedAt = _bluetoothAdapterResolvedAt;
    if (cached != null &&
        resolvedAt != null &&
        DateTime.now().difference(resolvedAt) < _bluetoothAdapterTtl) {
      return cached;
    }
    final state = await adapter.read();
    _bluetoothAdapterState = state;
    _bluetoothAdapterResolvedAt = DateTime.now();
    return state;
  }

  /// MAC del adaptador Bluetooth local, si existe y es válida.
  ///
  /// Este kernel no expone `/sys/class/bluetooth/hci0/address`, así que además
  /// de sysfs se consulta `hciconfig`, `bluetoothctl` y el directorio de
  /// controladores de BlueZ. Todos los caminos son best-effort y la MAC se
  /// cachea [bluetoothAddressTtl] para no repetir procesos en cada petición.
  Future<String?> _localBluetoothAddress() async {
    final cached = _bluetoothAddress;
    final resolvedAt = _bluetoothAddressResolvedAt;
    if (cached != null &&
        resolvedAt != null &&
        DateTime.now().difference(resolvedAt) < bluetoothAddressTtl) {
      return cached;
    }

    final mac = await _resolveBluetoothAddress();
    _bluetoothAddress = mac;
    _bluetoothAddressResolvedAt = mac == null ? null : DateTime.now();
    return mac;
  }

  Future<String?> _resolveBluetoothAddress() async {
    for (final path in _bluetoothAddressPaths) {
      final mac = await _readMacFile(path);
      if (mac != null) return mac;
    }

    final fromHciconfig = await _runAndParseAddress('hciconfig', const <String>[
      'hci0',
    ], const Duration(seconds: 2));
    if (fromHciconfig != null) return fromHciconfig;

    final fromBluetoothctl = await _runAndParseAddress(
      'bluetoothctl',
      const <String>['show'],
      const Duration(seconds: 3),
    );
    if (fromBluetoothctl != null) return fromBluetoothctl;

    return _firstBluetoothControllerDirectory();
  }

  Future<String?> _readMacFile(String path) async {
    try {
      final value = (await File(path).readAsString()).trim();
      return _isValidMac(value) ? value : null;
    } on Object {
      return null;
    }
  }

  /// Ejecuta un binario directo (sin shell) y parsea la MAC de su salida.
  Future<String?> _runAndParseAddress(
    String executable,
    List<String> arguments,
    Duration timeout,
  ) async {
    try {
      final result = await Process.run(
        executable,
        arguments,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
      final stdoutText = result.stdout;
      final stderrText = result.stderr;
      return parseBluetoothAddress(
        '${stdoutText is String ? stdoutText : ''}\n'
        '${stderrText is String ? stderrText : ''}',
      );
    } on Object {
      return null;
    }
  }

  /// Primer directorio de controlador en `/var/lib/bluetooth` (su nombre es la
  /// MAC). Requiere root; si no se puede leer devuelve `null`.
  Future<String?> _firstBluetoothControllerDirectory() async {
    try {
      final entries = await Directory(_bluetoothStorePath)
          .list(followLinks: false)
          .toList();
      final names = <String>[
        for (final entry in entries)
          if (entry is Directory) _basename(entry.path),
      ]..sort();
      for (final name in names) {
        if (_isValidMac(name)) return name;
      }
    } on Object {
      return null;
    }
    return null;
  }

  static String _basename(String path) {
    final index = path.lastIndexOf('/');
    return index < 0 ? path : path.substring(index + 1);
  }

  /// Extrae la primera MAC reconocible de la salida de `hciconfig` o
  /// `bluetoothctl`; `null` si no hay ninguna válida.
  static String? parseBluetoothAddress(String output) {
    for (final pattern in <RegExp>[
      _bdAddressPattern,
      _controllerAddressPattern,
      _addressFieldPattern,
    ]) {
      final address = pattern.firstMatch(output)?.group(1);
      if (address != null && _isValidMac(address)) return address;
    }
    return null;
  }

  static final RegExp _bdAddressPattern = RegExp(
    r'BD Address:[ \t]*([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})(?![0-9A-Fa-f:])',
  );

  static final RegExp _controllerAddressPattern = RegExp(
    r'Controller\s+([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})(?![0-9A-Fa-f:])',
  );

  static final RegExp _addressFieldPattern = RegExp(
    r'Address:[ \t]*([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})(?![0-9A-Fa-f:])',
  );

  static bool _isValidMac(String value) => _macPattern.hasMatch(value);

  static const List<String> _bluetoothAddressPaths = <String>[
    '/sys/class/bluetooth/hci0/address',
    '/sys/class/bluetooth/hci0/bdaddr',
  ];

  static const String _bluetoothStorePath = '/var/lib/bluetooth';

  /// Tiempo que se reutiliza una MAC resuelta antes de volver a consultarla.
  static const Duration bluetoothAddressTtl = Duration(seconds: 30);

  static final RegExp _macPattern = RegExp(
    r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}$',
  );

  static const List<String> _virtualInterfacePrefixes = <String>[
    'lo',
    'docker',
    'veth',
    'virbr',
    'br-',
    'cni',
    'flannel',
    'kube',
    'tun',
    'tap',
    'wg',
    'tailscale',
    'zt',
    'lxc',
    'lxd',
  ];

  static bool _isVirtualInterface(String name) =>
      _virtualInterfacePrefixes.any(name.startsWith);

  static bool _isUnusableAddress(String address) =>
      address.startsWith('169.254.') ||
      address.startsWith('127.') ||
      address == '0.0.0.0';

  static bool _isLoopbackHost(String host) {
    final value = host.trim().toLowerCase();
    return value == 'localhost' ||
        value == '::1' ||
        value.startsWith('127.') ||
        value.startsWith('::ffff:127.');
  }

  static List<TrustedEndpoint> _dedupeEndpoints(
    List<TrustedEndpoint> endpoints,
  ) {
    final seen = <String>{};
    final unique = <TrustedEndpoint>[];
    for (final endpoint in endpoints) {
      final key =
          '${endpoint.transport.wireName}|${endpoint.host}|${endpoint.port ?? ''}';
      if (seen.add(key)) unique.add(endpoint);
    }
    return unique;
  }

  bool _isAdmin(HttpRequest request) {
    final token = _token;
    if (token == null) return false;
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) return false;
    return _constantTimeEquals(header, 'Bearer $token');
  }

  static bool _isLoopback(HttpRequest request) {
    final address = request.connectionInfo?.remoteAddress;
    return address?.isLoopback ?? false;
  }

  /// Comparación de tokens sin cortocircuito por el primer byte distinto.
  static bool _constantTimeEquals(String left, String right) {
    final a = utf8.encode(left);
    final b = utf8.encode(right);
    final max = a.length > b.length ? a.length : b.length;
    var diff = a.length ^ b.length;
    for (var index = 0; index < max; index++) {
      final av = index < a.length ? a[index] : 0;
      final bv = index < b.length ? b[index] : 0;
      diff |= av ^ bv;
    }
    return diff == 0;
  }

  static bool _isAdminPath(String method, String path) {
    if (method == 'GET') {
      return path == '/trust/identity' ||
          path == '/trust/transport' ||
          path == '/trust/devices' ||
          path == '/trust/bluetooth/devices' ||
          path == '/trust/provisioning/pending' ||
          path == '/trust/pairing/pending' ||
          path == '/trust/pairing/status' ||
          path == '/trust/events';
    }
    if (method == 'POST') {
      return path == '/trust/pairing/start' ||
          path == '/trust/pairing/refresh' ||
          path == '/trust/pairing/local-confirm' ||
          path == '/trust/pairing/local-reject' ||
          path == '/trust/pairing/local-cancel' ||
          path == '/trust/bluetooth/scan' ||
          path == '/trust/provisioning/start' ||
          path == '/trust/provisioning/poll' ||
          path == '/trust/provisioning/confirm' ||
          path == '/trust/provisioning/reject' ||
          path == '/trust/provisioning/apply' ||
          path == '/trust/ping/start';
    }
    if (method == 'DELETE') return _deviceIdFromPath(path) != null;
    return false;
  }

  /// `/trust/devices/<device_id>` con id no vacío.
  static String? _deviceIdFromPath(String path) {
    final segments = Uri(path: path).pathSegments;
    if (segments.length != 3) return null;
    if (segments[0] != 'trust' || segments[1] != 'devices') return null;
    final id = segments[2].trim();
    return id.isEmpty ? null : id;
  }

  static String? _queryValue(HttpRequest request, String key) {
    final value = request.uri.queryParameters[key];
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _readNonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  Future<Result<List<int>>> _readBytes(HttpRequest request) async {
    if (request.contentLength > maxBodyBytes) {
      return const Failure<List<int>>(
        CouldNotExecute(_tooLargeCode, details: 'declared content-length'),
      );
    }
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in request) {
        if (builder.length + chunk.length > maxBodyBytes) {
          return const Failure<List<int>>(CouldNotExecute(_tooLargeCode));
        }
        builder.add(chunk);
      }
    } on Object catch (error) {
      return Failure<List<int>>(
        CouldNotExecute(_invalidRequestCode, details: '$error'),
      );
    }
    return Success(builder.takeBytes());
  }

  Future<Result<Map<String, dynamic>>> _readJson(HttpRequest request) async {
    final bytes = await _readBytes(request);
    if (bytes is Failure<List<int>>) {
      return Failure<Map<String, dynamic>>(bytes.error);
    }
    try {
      final decoded = jsonDecode(
        utf8.decode((bytes as Success<List<int>>).value),
      );
      if (decoded is! Map<String, dynamic>) {
        return const Failure<Map<String, dynamic>>(
          InvalidOperation(_invalidRequestCode),
        );
      }
      return Success(decoded);
    } on FormatException {
      return const Failure<Map<String, dynamic>>(
        InvalidOperation(_invalidRequestCode),
      );
    }
  }

  static Future<void> _sendJson(
    HttpResponse response,
    int status,
    Map<String, Object?> body,
  ) => _sendBytes(response, status, utf8.encode(jsonEncode(body)));

  static Future<void> _sendBytes(
    HttpResponse response,
    int status,
    List<int> bytes,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.contentLength = bytes.length;
    response.add(bytes);
    await response.close();
  }

  Future<void> _sendError(HttpResponse response, AppError error) async {
    await _sendJson(response, _statusFor(error), <String, Object?>{
      'error': <String, Object?>{'code': error.code, 'message': error.message},
    });
  }

  Future<void> _failQuietly(HttpResponse response, AppError error) async {
    try {
      await _sendError(response, error);
    } on Object {
      // La respuesta ya pudo cerrarse; el listener nunca debe caerse por eso.
    }
  }

  static int _statusFor(AppError error) {
    if (error.code == _tooLargeCode) {
      return HttpStatus.requestEntityTooLarge;
    }
    if (error.code == _unauthorizedCode) return HttpStatus.unauthorized;
    if (_conflictCodes.contains(error.code)) return HttpStatus.conflict;
    return switch (error) {
      NotFound() => HttpStatus.notFound,
      InvalidOperation() => HttpStatus.badRequest,
      CouldNotExecute() => HttpStatus.internalServerError,
      _ => HttpStatus.internalServerError,
    };
  }
}
