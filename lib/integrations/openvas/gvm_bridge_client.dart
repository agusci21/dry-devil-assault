import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';

/// Cliente HTTP del bridge OpenVAS.
///
/// Responsabilidades:
/// - reutilizar un único [HttpClient] con `connectionTimeout` de 2 s;
/// - aplicar un timeout total distinto por operación (salud corta, creación y
///   reporte largos, mutaciones medias);
/// - limitar el cuerpo de respuesta para no agotar la memoria de la Pi;
/// - traducir cualquier fallo a [Result] sin lanzar excepciones de control.
///
/// Nunca registra cuerpos completos: los mensajes del bridge solo se adjuntan
/// como `details` truncado en el error normalizado.
final class GvmBridgeClient implements IGvmBridgeClient {
  GvmBridgeClient({
    HttpClient? httpClient,
    this.connectionTimeout = const Duration(seconds: 2),
    this.healthTimeout = const Duration(seconds: 3),
    this.createTimeout = const Duration(seconds: 30),
    this.statusTimeout = const Duration(seconds: 30),
    this.reportTimeout = const Duration(seconds: 30),
    this.mutationTimeout = const Duration(seconds: 10),
    this.maxResponseBytes = defaultMaxResponseBytes,
  }) : _httpClient = httpClient ?? HttpClient() {
    _httpClient.connectionTimeout = connectionTimeout;
  }

  /// Tope de respuesta. Los reportes con muchos hallazgos superan holgadamente
  /// los 64 KiB de otras APIs, pero se acota para proteger la memoria.
  static const int defaultMaxResponseBytes = 4 * 1024 * 1024;

  /// Longitud máxima de los detalles de error adjuntos.
  static const int _maxErrorDetailLength = 240;

  final HttpClient _httpClient;

  /// Timeout para establecer la conexión TCP.
  final Duration connectionTimeout;

  /// Timeout total de `GET /health`.
  final Duration healthTimeout;

  /// Timeout total de `POST /api/scans`.
  final Duration createTimeout;

  /// Timeout total de `GET /api/scans/{id}`.
  final Duration statusTimeout;

  /// Timeout total de `GET /api/scans/{id}/report`.
  final Duration reportTimeout;

  /// Timeout total de `cancel` y `delete`.
  final Duration mutationTimeout;

  /// Máximo de bytes aceptados en el cuerpo de una respuesta.
  final int maxResponseBytes;

  bool _closed = false;

  /// Cierra el cliente y sus conexiones. Idempotente.
  ///
  /// No forma parte de [IGvmBridgeClient] porque el contrato de servicio no
  /// expone el ciclo de vida del transporte; el composition root decide cuándo
  /// liberarlo.
  void close() {
    if (_closed) return;
    _closed = true;
    _httpClient.close(force: true);
  }

  @override
  Future<Result<GvmHealth>> health(GvmServer server) async {
    final response = await _execute(
      server: server,
      method: 'GET',
      path: '/health',
      timeout: healthTimeout,
      // Un 503 sigue siendo un payload de salud válido: el bridge responde
      // `gvmd: unreachable|auth_failed`, que la UI necesita mostrar. Un 503 de
      // otro servicio no trae esas claves y se descarta más abajo.
      allowServiceUnavailable: true,
    );
    return response.fold(
      onSuccess: (value) => Success(_parseHealth(value.body)),
      onFailure: (error) => Failure<GvmHealth>(error),
    );
  }

  @override
  Future<Result<GvmScanSnapshot>> createScan(
    GvmServer server,
    String target,
  ) async {
    final response = await _execute(
      server: server,
      method: 'POST',
      path: '/api/scans',
      timeout: createTimeout,
      jsonBody: jsonEncode(<String, String>{'target': target}),
    );
    return response.fold(
      onSuccess: (value) => _parseSnapshot(value.body),
      onFailure: (error) => Failure<GvmScanSnapshot>(error),
    );
  }

  @override
  Future<Result<GvmScanSnapshot>> scanStatus(
    GvmServer server,
    String scanId,
  ) async {
    final response = await _execute(
      server: server,
      method: 'GET',
      path: '/api/scans/${Uri.encodeComponent(scanId)}',
      timeout: statusTimeout,
    );
    return response.fold(
      onSuccess: (value) => _parseSnapshot(value.body),
      onFailure: (error) => Failure<GvmScanSnapshot>(error),
    );
  }

  @override
  Future<Result<List<GvmReportFinding>>> report(
    GvmServer server,
    String scanId,
  ) async {
    final response = await _execute(
      server: server,
      method: 'GET',
      path: '/api/scans/${Uri.encodeComponent(scanId)}/report',
      timeout: reportTimeout,
    );
    return response.fold(
      onSuccess: (value) => Success(_parseFindings(value.body)),
      onFailure: (error) => Failure<List<GvmReportFinding>>(error),
    );
  }

  @override
  Future<Result<void>> cancel(GvmServer server, String scanId) async {
    final response = await _execute(
      server: server,
      method: 'POST',
      path: '/api/scans/${Uri.encodeComponent(scanId)}/cancel',
      timeout: mutationTimeout,
    );
    return _asVoid(response);
  }

  @override
  Future<Result<void>> delete(GvmServer server, String scanId) async {
    final response = await _execute(
      server: server,
      method: 'DELETE',
      path: '/api/scans/${Uri.encodeComponent(scanId)}',
      timeout: mutationTimeout,
    );
    return _asVoid(response);
  }

  Result<void> _asVoid(Result<_BridgeResponse> response) {
    return response.fold(
      onSuccess: (_) => const Success<void>(null),
      onFailure: (error) => Failure<void>(error),
    );
  }

  Future<Result<_BridgeResponse>> _execute({
    required GvmServer server,
    required String method,
    required String path,
    required Duration timeout,
    String? jsonBody,
    bool allowServiceUnavailable = false,
  }) async {
    if (_closed) {
      return const Failure(
        CouldNotExecute('openvas_bridge_unreachable', details: 'client closed'),
      );
    }
    final uri = Uri.parse('${server.baseUrl}$path');
    try {
      return await _send(
        uri: uri,
        method: method,
        jsonBody: jsonBody,
        allowServiceUnavailable: allowServiceUnavailable,
      ).timeout(timeout);
    } on TimeoutException {
      return Failure(
        CouldNotExecute(
          'openvas_bridge_unreachable',
          details: 'timeout after ${timeout.inMilliseconds} ms',
        ),
      );
    } on IOException {
      // SocketException, HttpException y TlsException comparten esta rama.
      return const Failure(CouldNotExecute('openvas_bridge_unreachable'));
    } on FormatException {
      return const Failure(
        CouldNotExecute('openvas_bridge_error', details: 'malformed_response'),
      );
    }
  }

  Future<Result<_BridgeResponse>> _send({
    required Uri uri,
    required String method,
    required String? jsonBody,
    required bool allowServiceUnavailable,
  }) async {
    final request = await _httpClient.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
    if (jsonBody != null) {
      request.headers.contentType = ContentType.json;
      // El bridge usa un handler HTTP/1.0 y exige `Content-Length`; se fija a
      // mano para no enviar chunked.
      final bytes = utf8.encode(jsonBody);
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    final body = await _readBody(response);
    if (body == null) {
      return Failure(
        CouldNotExecute(
          'openvas_bridge_error',
          details: 'response exceeds the $maxResponseBytes-byte limit',
        ),
      );
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) {
      return Success(
        _BridgeResponse(_decodeObject(body) ?? const <String, Object?>{}),
      );
    }

    if (allowServiceUnavailable && status == HttpStatus.serviceUnavailable) {
      final decoded = _decodeObject(body);
      if (decoded != null &&
          (decoded.containsKey('status') || decoded.containsKey('gvmd'))) {
        return Success(_BridgeResponse(decoded));
      }
      return const Failure(
        CouldNotExecute(
          'openvas_bridge_error',
          details: 'invalid_health_payload',
        ),
      );
    }

    return Failure(_mapError(status, body));
  }

  AppError _mapError(int status, String body) {
    final decoded = _decodeObject(body);
    final error = decoded?['error'];
    String? code;
    String? message;
    if (error is Map) {
      code = _stringOrNull(error['code']);
      message = _stringOrNull(error['message']);
    }
    final details = _truncate([?code, ?message].join(': '));

    return switch (status) {
      HttpStatus.conflict =>
        code == 'report_not_ready'
            ? const InvalidOperation('openvas_report_not_ready')
            : const InvalidOperation('openvas_feeds_not_ready'),
      HttpStatus.badRequest => const InvalidOperation('openvas_invalid_target'),
      HttpStatus.notFound => const NotFound('openvas_scan_not_found'),
      _ => CouldNotExecute(
        'openvas_bridge_error',
        details: details.isEmpty ? 'http_$status' : details,
      ),
    };
  }

  /// Lee el cuerpo respetando [maxResponseBytes].
  ///
  /// Devuelve `null` cuando el cuerpo excede el tope.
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

  Map<String, Object?>? _decodeObject(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      return null;
    }
    return null;
  }

  String _truncate(String value) {
    if (value.length <= _maxErrorDetailLength) return value;
    return value.substring(0, _maxErrorDetailLength);
  }

  GvmHealth _parseHealth(Map<String, Object?> body) {
    return GvmHealth(
      status: _string(body['status'], 'unknown'),
      version: _string(body['version']),
      gvmd: _string(body['gvmd'], 'unknown'),
      feedsReady: _bool(body['feedsReady']),
      activeScans: _int(body['activeScans']),
    );
  }

  Result<GvmScanSnapshot> _parseSnapshot(Map<String, Object?> body) {
    final scanId = _string(body['scanId']);
    if (scanId.isEmpty) {
      return const Failure(
        CouldNotExecute('openvas_bridge_error', details: 'missing_scan_id'),
      );
    }
    return Success(
      GvmScanSnapshot(
        scanId: scanId,
        status: _string(body['status'], 'unknown').toLowerCase(),
        progress: _int(body['progress']).clamp(0, 100).toInt(),
        reportId: _stringOrNull(body['reportId']),
      ),
    );
  }

  List<GvmReportFinding> _parseFindings(Map<String, Object?> body) {
    final raw = body['findings'];
    if (raw is! List) return const <GvmReportFinding>[];
    final findings = <GvmReportFinding>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final map = item.cast<String, Object?>();
      findings.add(
        GvmReportFinding(
          host: _string(map['host']),
          port: _intOrNull(map['port']),
          protocol: _stringOrNull(map['protocol']),
          nvtOid: _string(map['nvtOid']),
          title: _string(map['title']),
          severity: _double(map['severity']),
          cves: _stringList(map['cves']),
          details: _stringOrNull(map['details']),
          solution: _stringOrNull(map['solution']),
        ),
      );
    }
    return List<GvmReportFinding>.unmodifiable(findings);
  }

  String _string(Object? value, [String fallback = '']) {
    if (value is String) return value;
    return _stringOrNull(value) ?? fallback;
  }

  String? _stringOrNull(Object? value) {
    if (value == null) return null;
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return value.toString();
  }

  int _int(Object? value) => _intOrNull(value) ?? 0;

  int? _intOrNull(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  double _double(Object? value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? 0;
    return 0;
  }

  bool _bool(Object? value) {
    if (value is bool) return value;
    if (value is String) return value.trim().toLowerCase() == 'true';
    return false;
  }

  List<String> _stringList(Object? value) {
    if (value is! List) return const <String>[];
    final items = <String>[];
    for (final entry in value) {
      final text = _stringOrNull(entry);
      if (text != null) items.add(text);
    }
    return List<String>.unmodifiable(items);
  }
}

/// Respuesta JSON ya decodificada.
final class _BridgeResponse {
  const _BridgeResponse(this.body);

  final Map<String, Object?> body;
}
