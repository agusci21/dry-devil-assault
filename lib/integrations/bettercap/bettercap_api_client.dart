import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';

/// Cliente HTTP contra la API REST de Bettercap en loopback.
///
/// Responsabilidades:
/// - fijar `Authorization: Basic …` en cada petición;
/// - aplicar timeouts por tipo de operación (conexión, GET y comando);
/// - limitar el cuerpo de respuesta para no agotar la memoria de la Pi;
/// - traducir cualquier fallo a [BettercapApiResult] sin lanzar excepciones.
final class BettercapApiClient implements IBettercapApiClient {
  BettercapApiClient({
    required int port,
    required String username,
    required String password,
    HttpClient? httpClient,
    this.connectionTimeout = const Duration(seconds: 2),
    this.getTimeout = const Duration(seconds: 5),
    this.commandTimeout = const Duration(seconds: 10),
    this.proxyTimeout = const Duration(seconds: 20),
    this.maxResponseBytes = defaultMaxResponseBytes,
  }) : _port = port,
       _authorization =
           'Basic ${base64Encode(utf8.encode('$username:$password'))}',
       _httpClient = httpClient ?? HttpClient() {
    _httpClient.connectionTimeout = connectionTimeout;
  }

  /// Tope de respuesta exigido por el spec (64 KiB).
  static const int defaultMaxResponseBytes = 64 * 1024;

  final int _port;
  final String _authorization;
  final HttpClient _httpClient;

  /// Timeout para establecer la conexión TCP.
  final Duration connectionTimeout;

  /// Timeout total de un `GET /api/session/<path>`.
  final Duration getTimeout;

  /// Timeout total de un comando normal.
  final Duration commandTimeout;

  /// Timeout de los comandos que activan un proxy (`http.proxy on`).
  final Duration proxyTimeout;

  /// Máximo de bytes aceptados en el cuerpo de una respuesta.
  final int maxResponseBytes;

  bool _closed = false;

  @override
  Future<BettercapApiResult> get(String path) {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    return _execute(
      method: 'GET',
      uri: Uri.parse(
        'http://127.0.0.1:$_port/api/session${normalized.isEmpty ? '' : '/$normalized'}',
      ),
      timeout: getTimeout,
    );
  }

  @override
  Future<BettercapApiResult> postCommand(String command) {
    return _execute(
      method: 'POST',
      uri: Uri.parse('http://127.0.0.1:$_port/api/session'),
      timeout: _isProxyCommand(command) ? proxyTimeout : commandTimeout,
      jsonBody: jsonEncode(<String, String>{'cmd': command}),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _httpClient.close(force: true);
  }

  /// Los comandos que activan un proxy pueden tardar más en responder.
  static bool _isProxyCommand(String command) {
    final normalized = command.trim().toLowerCase();
    return normalized.contains('http.proxy on') ||
        normalized.contains('https.proxy on');
  }

  Future<BettercapApiResult> _execute({
    required String method,
    required Uri uri,
    required Duration timeout,
    String? jsonBody,
  }) async {
    if (_closed) {
      return const BettercapApiError(
        BettercapApiErrorKind.connection,
        message: 'client closed',
      );
    }
    try {
      return await _send(
        method: method,
        uri: uri,
        jsonBody: jsonBody,
      ).timeout(timeout);
    } on TimeoutException {
      return BettercapApiError(
        BettercapApiErrorKind.timeout,
        message: 'request timed out after ${timeout.inMilliseconds} ms',
      );
    } on FormatException catch (error) {
      return BettercapApiError(
        BettercapApiErrorKind.malformed,
        message: error.toString(),
      );
    } on IOException catch (error) {
      // SocketException, HttpException y TlsException comparten esta rama.
      return BettercapApiError(
        BettercapApiErrorKind.connection,
        message: error.toString(),
      );
    }
  }

  Future<BettercapApiResult> _send({
    required String method,
    required Uri uri,
    String? jsonBody,
  }) async {
    final request = await _httpClient.openUrl(method, uri);
    request.headers.set(HttpHeaders.authorizationHeader, _authorization);
    if (jsonBody != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonBody);
    }
    final response = await request.close();
    return _read(response);
  }

  Future<BettercapApiResult> _read(HttpClientResponse response) async {
    final status = response.statusCode;
    final body = await _readBody(response);
    if (body == null) {
      return BettercapApiError(
        BettercapApiErrorKind.malformed,
        status: status,
        message: 'response exceeds the $maxResponseBytes-byte limit',
      );
    }
    if (status == HttpStatus.unauthorized || status == HttpStatus.forbidden) {
      return BettercapApiError(
        BettercapApiErrorKind.unauthorized,
        status: status,
        message: body.trim(),
      );
    }
    if (status == HttpStatus.badRequest) {
      return BettercapApiError(
        BettercapApiErrorKind.badRequest,
        status: status,
        message: body.trim(),
      );
    }
    if (status >= 500) {
      return BettercapApiError(
        BettercapApiErrorKind.server,
        status: status,
        message: body.trim(),
      );
    }
    if (status < 200 || status >= 300) {
      return BettercapApiError(
        BettercapApiErrorKind.badRequest,
        status: status,
        message: body.trim(),
      );
    }
    return BettercapApiOk(_decode(body));
  }

  /// Lee el cuerpo respetando [maxResponseBytes].
  ///
  /// Devuelve `null` cuando el cuerpo excede el tope; el llamador lo traduce
  /// a `malformed`. Se cancela la suscripción para no acumular el resto.
  Future<String?> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (builder.length + chunk.length > maxResponseBytes) {
        return null;
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  Object? _decode(String body) {
    if (body.trim().isEmpty) return null;
    return jsonDecode(body);
  }
}
