// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_response.dart';

/// Cliente HTTP de bajo nivel del protocolo de confianza.
///
/// Crea un [HttpClient] por operación (sin pool compartido ni estado entre
/// llamadas), aplica [timeout] a conexión, respuesta y lectura, y traduce los
/// fallos de red/estado a [AppError] tipados. No conoce payloads ni reglas de
/// negocio: solo mueve bytes y parsea JSON.
final class TrustHttpApi {
  const TrustHttpApi({
    this.timeout = const Duration(seconds: 8),
    this.logger = const NoopAppLogger(),
  });

  /// Tope de respuesta aceptada: 1 MiB.
  static const int maxResponseBytes = 1024 * 1024;

  static const String _unreachable = 'trust_http_unreachable';
  static const String _invalidResponse = 'trust_http_invalid_response';
  static const String _unauthorized = 'trust_unauthorized';
  static const String _notFound = 'trust_http_not_found';
  static const String _tooLarge = 'trust_http_response_too_large';

  final Duration timeout;
  final IAppLogger logger;

  /// POST de bytes crudos. Devuelve el cuerpo tal cual, sin reinterpretarlo.
  Future<Result<TrustHttpResponse>> postRaw(
    Uri uri,
    List<int> body, {
    String? bearer,
  }) => _send('POST', uri, body: body, bearer: bearer);

  /// POST de un objeto JSON y parseo estricto de la respuesta.
  Future<Result<Map<String, dynamic>>> postJson(
    Uri uri,
    Map<String, dynamic> body, {
    String? bearer,
  }) async {
    final response = await postRaw(
      uri,
      utf8.encode(jsonEncode(body)),
      bearer: bearer,
    );
    return _requireJsonObject(response);
  }

  /// GET con query opcional y parseo estricto de la respuesta.
  Future<Result<Map<String, dynamic>>> getJson(
    Uri uri, {
    Map<String, String>? query,
    String? bearer,
  }) async {
    final target = query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: {...uri.queryParameters, ...query});
    final response = await _send('GET', target, bearer: bearer);
    return _requireJsonObject(response);
  }

  /// DELETE y parseo estricto de la respuesta.
  Future<Result<Map<String, dynamic>>> deleteJson(
    Uri uri, {
    String? bearer,
  }) async {
    final response = await _send('DELETE', uri, bearer: bearer);
    return _requireJsonObject(response);
  }

  Future<Result<TrustHttpResponse>> _send(
    String method,
    Uri uri, {
    List<int>? body,
    String? bearer,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      if (bearer != null && bearer.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.contentLength = body.length;
        request.add(body);
      }

      final response = await request.close().timeout(timeout);
      final read = await _readBody(response);
      if (read is Failure<List<int>>) {
        return Failure<TrustHttpResponse>(read.error);
      }
      final bytes = (read as Success<List<int>>).value;
      final status = response.statusCode;

      if (status >= 200 && status < 300) {
        final parsed = _tryParseJson(bytes);
        if (bytes.isNotEmpty && parsed == null) {
          return const Failure<TrustHttpResponse>(
            InvalidOperation(_invalidResponse),
          );
        }
        return Success(
          TrustHttpResponse(
            statusCode: status,
            bodyBytes: bytes,
            json: parsed is Map<String, dynamic> ? parsed : null,
          ),
        );
      }

      return Failure<TrustHttpResponse>(_errorFor(status, bytes));
    } on TimeoutException catch (error) {
      logger.warning(_unreachable, 'trust http timeout');
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    } on SocketException catch (error) {
      logger.warning(_unreachable, 'trust http socket error');
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    } on HttpException catch (error) {
      logger.warning(_unreachable, 'trust http protocol error');
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    } on Object catch (error) {
      logger.warning(_unreachable, 'trust http unexpected error');
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    } finally {
      client.close(force: true);
    }
  }

  Future<Result<List<int>>> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in response.timeout(timeout)) {
        if (builder.length + chunk.length > maxResponseBytes) {
          return const Failure<List<int>>(CouldNotExecute(_tooLarge));
        }
        builder.add(chunk);
      }
    } on TimeoutException catch (error) {
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    } on IOException catch (error) {
      return Failure(CouldNotExecute(_unreachable, details: '$error'));
    }
    return Success(builder.takeBytes());
  }

  /// Mapea un status no 2xx a [AppError].
  ///
  /// El sobre `{"error":{"code","message"}}` gana sobre el status: así un 409
  /// con `pairing_rejected` llega a la state machine con ese código exacto.
  AppError _errorFor(int status, List<int> body) {
    final envelope = _errorEnvelope(body);
    if (envelope != null) {
      final message = envelope.message;
      if (message is String && message.isNotEmpty) {
        logger.warning(
          'trust_http_error',
          message,
          data: {'code': envelope.code, 'status': status},
        );
      }
      return InvalidOperation(envelope.code);
    }
    if (status == HttpStatus.unauthorized) {
      return const CouldNotExecute(_unauthorized);
    }
    if (status == HttpStatus.notFound && body.isEmpty) {
      return const NotFound(_notFound);
    }
    return CouldNotExecute('trust_http_status_$status');
  }

  /// Extrae el `code` del sobre de error, o `null` si no aplica.
  static ({String code, Object? message})? _errorEnvelope(List<int> body) {
    final parsed = _tryParseJson(body);
    if (parsed is! Map<String, dynamic>) return null;
    final error = parsed['error'];
    if (error is! Map) return null;
    final code = error['code'];
    if (code is! String || code.isEmpty) return null;
    return (code: code, message: error['message']);
  }

  static Object? _tryParseJson(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
  }

  static Result<Map<String, dynamic>> _requireJsonObject(
    Result<TrustHttpResponse> response,
  ) {
    switch (response) {
      case Failure<TrustHttpResponse>(:final error):
        return Failure<Map<String, dynamic>>(error);
      case Success<TrustHttpResponse>(:final value):
        final json = value.json;
        if (json == null) {
          return const Failure<Map<String, dynamic>>(
            InvalidOperation(_invalidResponse),
          );
        }
        return Success(json);
    }
  }
}
