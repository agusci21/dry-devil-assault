// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payload_codec.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry_io.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_ping_payloads.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_unpair_payload.dart';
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
    int port = 8768,
    String bindAddress = '0.0.0.0',
    IAppLogger logger = const NoopAppLogger(),
  }) : _engine = engine,
       _adminTokens = adminTokens,
       _port = port,
       _bindAddress = bindAddress,
       _logger = logger;

  /// Tope del cuerpo de una petición: 64 KiB.
  static const int maxBodyBytes = 64 * 1024;

  static const int _healthVersion = 1;

  static const String _tooLargeCode = 'trust_request_too_large';
  static const String _unauthorizedCode = 'trust_unauthorized';
  static const String _invalidRequestCode = 'trust_request_invalid';
  static const String _routeNotFoundCode = 'trust_route_not_found';
  static const String _bindFailedCode = 'trust_server_bind_failed';
  static const String _serverErrorCode = 'trust_server_error';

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
  final int _port;
  final String _bindAddress;
  final IAppLogger _logger;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  String? _token;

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

      if (!_isAdminPath(method, path)) {
        await _sendError(request.response, const NotFound(_routeNotFoundCode));
        return;
      }
      if (!_isAdmin(request)) {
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
  Future<List<TrustedEndpoint>> _responderEndpoints(HttpRequest request) async {
    final endpoints = <TrustedEndpoint>[];

    final hostHeader = request.headers.value(HttpHeaders.hostHeader);
    if (hostHeader != null) {
      final uri = Uri.tryParse('http://$hostHeader');
      if (uri != null && uri.host.isNotEmpty) {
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

  /// IPv4 locales no link-local, con el puerto real del servidor.
  Future<List<TrustedEndpoint>> _localEndpoints() async {
    final server = _server;
    if (server == null) return const <TrustedEndpoint>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      final endpoints = <TrustedEndpoint>[];
      var priority = 0;
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (address.address.startsWith('169.254.')) continue;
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
    return header == 'Bearer $token';
  }

  static bool _isAdminPath(String method, String path) {
    if (method == 'GET') {
      return path == '/trust/identity' ||
          path == '/trust/devices' ||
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
