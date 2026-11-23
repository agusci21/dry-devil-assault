// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_adapter.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_helper_scripts.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/i_bt_trust_channel.dart';

/// Respuesta cruda de una operación por el canal Bluetooth de confianza.
///
/// [bodyBytes] conserva los bytes exactos del wire (los sobres firmados se
/// validan tal cual llegaron). [json] es el cuerpo parseado cuando era un
/// objeto JSON; `null` para cuerpos binarios o no JSON.
final class BtTrustResponse {
  const BtTrustResponse({
    required this.statusCode,
    required this.bodyBytes,
    this.json,
  });

  final int statusCode;
  final List<int> bodyBytes;
  final Map<String, dynamic>? json;
}

/// Cliente del canal Bluetooth de confianza.
///
/// Arma una petición HTTP/1.1 cruda y la entrega al helper Python, que conecta
/// al MAC del par por RFCOMM. El helper es el único que conoce Bluetooth: este
/// cliente se queda en `dart:io` + `Process`, sin Flutter y sin adaptador real.
final class BtTrustChannel implements IBtTrustChannel {
  BtTrustChannel({
    required String clientScriptPath,
    String pythonExecutable = 'python3',
    this.timeout = const Duration(seconds: 15),
    IBtAdapter? adapter,
    bool powerOnAdapter = true,
    IAppLogger logger = const NoopAppLogger(),
  }) : _clientScriptPath = clientScriptPath,
       _pythonExecutable = pythonExecutable,
       _adapter = adapter,
       _powerOnAdapter = powerOnAdapter,
       _logger = logger;

  static const String timeoutCode = 'trust_bt_timeout';
  static const String unreachableCode = 'trust_bt_unreachable';
  static const String invalidResponseCode = 'trust_bt_invalid_response';
  static const String invalidMacCode = 'trust_bt_invalid_mac';
  static const String invalidPathCode = 'trust_bt_invalid_path';
  static const String adapterMissingCode = 'trust_bt_adapter_missing';
  static const String adapterOffCode = 'trust_bt_adapter_off';
  static const String adapterBlockedCode = 'trust_bt_adapter_blocked';
  static const String adapterNotConnectableCode =
      'trust_bt_adapter_not_connectable';

  static final RegExp _macPattern = RegExp(
    r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$',
  );

  final String _clientScriptPath;
  final String _pythonExecutable;
  final IBtAdapter? _adapter;

  /// `true` solo para acciones explícitas de pareo/aprovisionamiento.
  ///
  /// Los avisos best-effort (por ejemplo unpair al peer) no deben encender
  /// Bluetooth si el operador lo tiene apagado.
  final bool _powerOnAdapter;
  final IAppLogger _logger;

  /// Tiempo máximo de toda la operación (arranque, stdin, respuesta y salida).
  final Duration timeout;

  /// Verifica el adaptador local antes de intentar la conexión.
  ///
  /// `ensureReady` intenta encenderlo y dejarlo connectable; si aun así no
  /// puede, devuelve un error accionable en vez de un `EHOSTUNREACH` genérico.
  Future<Failure<BtTrustResponse>?> _checkAdapter(String mac) async {
    final adapter = _adapter;
    if (adapter == null) return null;

    final state = await adapter.ensureReady(powerOn: _powerOnAdapter);
    final String? code;
    if (!state.present) {
      code = adapterMissingCode;
    } else if (state.blocked) {
      code = adapterBlockedCode;
    } else if (!state.powered) {
      code = adapterOffCode;
    } else if (!state.connectable) {
      code = adapterNotConnectableCode;
    } else {
      return null;
    }

    _logger.warning(
      code,
      'El adaptador Bluetooth local no está listo para el canal de confianza.',
      data: <String, Object?>{'mac': mac, ...state.toMap()},
    );
    return Failure<BtTrustResponse>(CouldNotExecute(code, details: code));
  }

  /// Envía un `POST <path>` con [body] al par [mac].
  ///
  /// Valida MAC y path antes de tocar el proceso. Los fallos de transporte se
  /// devuelven tipados; nunca se lanzan excepciones de control de flujo.
  @override
  Future<Result<BtTrustResponse>> post({
    required String mac,
    required String path,
    required List<int> body,
  }) async {
    final target = mac.trim();
    if (!_macPattern.hasMatch(target)) {
      _logger.warning(
        invalidMacCode,
        'MAC de par invalida para el canal Bluetooth.',
        data: <String, Object?>{'mac': mac},
      );
      return const Failure<BtTrustResponse>(InvalidOperation(invalidMacCode));
    }
    if (!_isValidPath(path)) {
      _logger.warning(
        invalidPathCode,
        'Path invalido para el canal Bluetooth.',
        data: <String, Object?>{'path': path},
      );
      return const Failure<BtTrustResponse>(InvalidOperation(invalidPathCode));
    }

    final adapterFailure = await _checkAdapter(target);
    if (adapterFailure != null) return adapterFailure;

    final request = BtHttpCodec.encodeRequest(path: path, body: body);

    Process? process;
    StreamSubscription<List<int>>? stdoutSubscription;
    StreamSubscription<List<int>>? stderrSubscription;
    final stdoutBytes = BytesBuilder(copy: false);
    final stderrBytes = BytesBuilder(copy: false);
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    try {
      process = await Process.start(_pythonExecutable, <String>[
        _clientScriptPath,
        '--mac',
        target,
        '--channel',
        '${BtHelperScripts.channel}',
      ], workingDirectory: '/');

      stdoutSubscription = process.stdout.listen(
        stdoutBytes.add,
        onError: (Object error) {
          _completeQuietly(stdoutDone);
          _logger.debug(
            'trust_bt_stdout_failed',
            'Error leyendo stdout del cliente Bluetooth.',
            data: <String, Object?>{'error': '$error'},
          );
        },
        onDone: () => _completeQuietly(stdoutDone),
        cancelOnError: false,
      );
      stderrSubscription = process.stderr.listen(
        stderrBytes.add,
        onError: (Object error) {
          _completeQuietly(stderrDone);
          _logger.debug(
            'trust_bt_stderr_failed',
            'Error leyendo stderr del cliente Bluetooth.',
            data: <String, Object?>{'error': '$error'},
          );
        },
        onDone: () => _completeQuietly(stderrDone),
        cancelOnError: false,
      );

      final int exitCode;
      try {
        exitCode = await _exchange(
          process: process,
          request: request,
          stdoutDone: stdoutDone,
          stderrDone: stderrDone,
        ).timeout(timeout);
      } on TimeoutException {
        _logger.warning(
          timeoutCode,
          'El canal Bluetooth agoto el tiempo de espera.',
          data: <String, Object?>{'mac': target, 'path': path},
        );
        await _terminate(process);
        return const Failure<BtTrustResponse>(CouldNotExecute(timeoutCode));
      }

      final stderrText = utf8.decode(
        stderrBytes.takeBytes(),
        allowMalformed: true,
      );
      if (exitCode != 0) {
        _logger.warning(
          unreachableCode,
          'El cliente Bluetooth termino con error.',
          data: <String, Object?>{
            'mac': target,
            'exit_code': exitCode,
            'stderr': stderrText,
          },
        );
        return Failure<BtTrustResponse>(
          CouldNotExecute(unreachableCode, details: stderrText),
        );
      }

      final decoded = BtHttpCodec.decodeResponse(stdoutBytes.takeBytes());
      if (decoded is Failure<BtTrustResponse>) {
        _logger.warning(
          invalidResponseCode,
          'Respuesta HTTP invalida por el canal Bluetooth.',
          data: <String, Object?>{'mac': target, 'path': path},
        );
        return decoded;
      }

      return _mapStatus((decoded as Success<BtTrustResponse>).value);
    } on ProcessException catch (error) {
      _logger.warning(
        unreachableCode,
        'No se pudo ejecutar el cliente Bluetooth.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure<BtTrustResponse>(
        CouldNotExecute(unreachableCode, details: '$error'),
      );
    } on Object catch (error) {
      _logger.warning(
        unreachableCode,
        'Fallo inesperado en el canal Bluetooth.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure<BtTrustResponse>(
        CouldNotExecute(unreachableCode, details: '$error'),
      );
    } finally {
      await stdoutSubscription?.cancel();
      await stderrSubscription?.cancel();
      // Un timeout pudo cortar las suscripciones antes de su `onDone`: cerrar
      // los completers evita dejar futuros pendientes en la Pi.
      _completeQuietly(stdoutDone);
      _completeQuietly(stderrDone);
      if (process != null) _killQuietly(process);
    }
  }

  /// Escribe la petición, espera el exit code y drena stdout/stderr.
  Future<int> _exchange({
    required Process process,
    required List<int> request,
    required Completer<void> stdoutDone,
    required Completer<void> stderrDone,
  }) async {
    try {
      process.stdin.add(request);
      await process.stdin.close();
    } on Object catch (error) {
      // El proceso pudo cerrar stdin al fallar; exit/stderr explican el motivo.
      _logger.debug(
        'trust_bt_stdin_failed',
        'No se pudo escribir la peticion al cliente Bluetooth.',
        data: <String, Object?>{'error': '$error'},
      );
    }
    final exitCode = await process.exitCode;
    await Future.wait<void>(<Future<void>>[
      stdoutDone.future,
      stderrDone.future,
    ]);
    return exitCode;
  }

  /// Traduce el status HTTP a `Failure`/`Success` con el mismo criterio que el
  /// cliente HTTP: el sobre `{"error":{"code","message"}}` gana al status.
  Result<BtTrustResponse> _mapStatus(BtTrustResponse response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return Success(response);

    if (status >= 400) {
      final envelope = _errorEnvelope(response.json);
      if (envelope != null) {
        final message = envelope.message;
        if (message is String && message.isNotEmpty) {
          _logger.warning(
            'trust_bt_error',
            message,
            data: <String, Object?>{'code': envelope.code, 'status': status},
          );
        }
        return Failure<BtTrustResponse>(InvalidOperation(envelope.code));
      }
    }

    return Failure<BtTrustResponse>(CouldNotExecute('trust_bt_status_$status'));
  }

  static ({String code, Object? message})? _errorEnvelope(
    Map<String, dynamic>? json,
  ) {
    if (json == null) return null;
    final error = json['error'];
    if (error is! Map) return null;
    final code = error['code'];
    if (code is! String || code.isEmpty) return null;
    return (code: code, message: error['message']);
  }

  static bool _isValidPath(String path) =>
      path.startsWith('/') &&
      path.isNotEmpty &&
      !path.contains(RegExp(r'[\r\n ]'));

  /// Termina el proceso: SIGTERM y, si no sale, SIGKILL.
  static Future<void> _terminate(Process process) async {
    _killQuietly(process);
    try {
      await process.exitCode.timeout(const Duration(milliseconds: 500));
      return;
    } on TimeoutException {
      // Sigue vivo: se fuerza la salida.
    } on Object {
      return;
    }
    try {
      process.kill(ProcessSignal.sigkill);
    } on Object {
      // El proceso ya no existe.
    }
    try {
      await process.exitCode.timeout(const Duration(milliseconds: 500));
    } on Object {
      // Se ignora: el timeout del canal ya reporto el fallo.
    }
  }

  static void _killQuietly(Process process) {
    try {
      process.kill();
    } on Object {
      // El proceso ya termino.
    }
  }

  static void _completeQuietly(Completer<void> completer) {
    if (!completer.isCompleted) completer.complete();
  }
}

/// Codec HTTP/1.1 mínimo del canal Bluetooth.
///
/// Separado del transporte para poder probarlo sin RFCOMM. No conoce el
/// protocolo de confianza: solo bytes, status y headers.
final class BtHttpCodec {
  const BtHttpCodec._();

  static List<int> encodeRequest({
    required String path,
    required List<int> body,
  }) {
    final head =
        'POST $path HTTP/1.1\r\n'
        'Host: 127.0.0.1:${BtHelperScripts.defaultPort}\r\n'
        'X-Dry-Devil-Transport: bt\r\n'
        'Content-Type: application/json\r\n'
        'Content-Length: ${body.length}\r\n'
        'Connection: close\r\n'
        '\r\n';
    return <int>[...utf8.encode(head), ...body];
  }

  /// Parsea status, headers y cuerpo. Solo falla si el wire no es HTTP válido.
  static Result<BtTrustResponse> decodeResponse(List<int> bytes) {
    const separator = <int>[13, 10, 13, 10];
    final separatorIndex = _indexOf(bytes, separator);
    if (separatorIndex < 0) {
      return const Failure<BtTrustResponse>(
        InvalidOperation(BtTrustChannel.invalidResponseCode),
      );
    }

    final headerText = latin1.decode(bytes.sublist(0, separatorIndex));
    final lines = headerText.split('\r\n');
    if (lines.isEmpty) {
      return const Failure<BtTrustResponse>(
        InvalidOperation(BtTrustChannel.invalidResponseCode),
      );
    }

    final statusParts = lines.first.trim().split(RegExp(r'\s+'));
    if (statusParts.length < 2 || !statusParts.first.startsWith('HTTP/')) {
      return const Failure<BtTrustResponse>(
        InvalidOperation(BtTrustChannel.invalidResponseCode),
      );
    }
    final status = int.tryParse(statusParts[1]);
    if (status == null || status < 100 || status > 599) {
      return const Failure<BtTrustResponse>(
        InvalidOperation(BtTrustChannel.invalidResponseCode),
      );
    }

    int? contentLength;
    for (final line in lines.skip(1)) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final name = line.substring(0, colon).trim().toLowerCase();
      if (name != 'content-length') continue;
      final parsed = int.tryParse(line.substring(colon + 1).trim());
      if (parsed == null || parsed < 0) {
        return const Failure<BtTrustResponse>(
          InvalidOperation(BtTrustChannel.invalidResponseCode),
        );
      }
      contentLength = parsed;
    }

    var bodyBytes = bytes.sublist(separatorIndex + separator.length);
    if (contentLength != null) {
      if (bodyBytes.length < contentLength) {
        return const Failure<BtTrustResponse>(
          InvalidOperation(BtTrustChannel.invalidResponseCode),
        );
      }
      bodyBytes = bodyBytes.sublist(0, contentLength);
    }

    return Success(
      BtTrustResponse(
        statusCode: status,
        bodyBytes: bodyBytes,
        json: _tryParseJsonObject(bodyBytes),
      ),
    );
  }

  static Map<String, dynamic>? _tryParseJsonObject(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static int _indexOf(List<int> bytes, List<int> pattern) {
    if (pattern.isEmpty || bytes.length < pattern.length) return -1;
    final last = bytes.length - pattern.length;
    for (var index = 0; index <= last; index++) {
      var match = true;
      for (var offset = 0; offset < pattern.length; offset++) {
        if (bytes[index + offset] != pattern[offset]) {
          match = false;
          break;
        }
      }
      if (match) return index;
    }
    return -1;
  }
}
