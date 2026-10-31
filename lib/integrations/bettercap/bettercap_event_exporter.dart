import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';

/// Aplica un modo POSIX al abrir el directorio o el archivo.
typedef ExporterModeSetter = Future<void> Function(String path, String mode);

/// Abre el sink de escritura de un archivo recién creado.
typedef ExportSinkOpener = Future<IBettercapExportSink> Function(String path);

/// [IBettercapEventExporter] respaldado por `dart:io`.
///
/// Una línea JSON cruda por evento, flush cada [flushInterval] o al acumular 50
/// eventos, y tope [maxBytes]. Un fallo de disco se guarda en el handle y nunca
/// aborta la ejecución del plan; el llamador consulta [handle.error].
final class BettercapEventExporter implements IBettercapEventExporter {
  BettercapEventExporter({
    this.maxBytes = defaultMaxBytes,
    this.flushInterval = const Duration(seconds: 1),
    ExportSinkOpener? openSink,
    ExporterModeSetter? setMode,
  }) : _openSink = openSink ?? _openDefaultSink,
       _setMode = setMode ?? _chmod;

  /// Tope por ejecución exigido por el spec (5 MiB).
  static const int defaultMaxBytes = 5 * 1024 * 1024;

  /// Eventos acumulados antes de forzar un flush.
  static const int flushEveryEvents = 50;

  final int maxBytes;
  final Duration flushInterval;
  final ExportSinkOpener _openSink;
  final ExporterModeSetter _setMode;

  static final RegExp _unsafeRunId = RegExp(r'[^a-zA-Z0-9_-]');

  @override
  Future<Result<IBettercapEventExporterHandle>> open({
    required String runId,
    required String directory,
  }) async {
    final path = _join(directory, '${_sanitize(runId)}.jsonl');
    IBettercapExportSink? sink;
    try {
      final target = Directory(directory);
      await target.create(recursive: true);
      await _setMode(target.path, '750');
      final openedSink = await _openSink(path);
      sink = openedSink;
      await _setMode(path, '600');
      return Success(
        _BettercapEventExporterHandle(
          path: path,
          sink: openedSink,
          maxBytes: maxBytes,
          flushInterval: flushInterval,
        ),
      );
    } catch (error) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {
          // El error original del open es el que se reporta.
        }
      }
      return Failure(
        CouldNotExecute('bettercap_export_open', details: '$error'),
      );
    }
  }

  static Future<IBettercapExportSink> _openDefaultSink(String path) async {
    final file = await File(path).open(mode: FileMode.writeOnlyAppend);
    return _RandomAccessExportSink(file);
  }

  static Future<void> _chmod(String path, String mode) async {
    await Process.run('chmod', [mode, path]);
  }

  String _sanitize(String runId) {
    final sanitized = runId.replaceAll(_unsafeRunId, '_');
    return sanitized.isEmpty ? 'run' : sanitized;
  }

  String _join(String directory, String file) {
    if (directory.endsWith('/')) return '$directory$file';
    return '$directory/$file';
  }
}

final class _BettercapEventExporterHandle
    implements IBettercapEventExporterHandle {
  _BettercapEventExporterHandle({
    required this.path,
    required IBettercapExportSink sink,
    required this.maxBytes,
    required Duration flushInterval,
  }) : _sink = sink {
    _timer = Timer.periodic(flushInterval, (_) => unawaited(flush()));
  }

  @override
  final String path;

  final int maxBytes;
  final IBettercapExportSink _sink;
  late final Timer _timer;

  int _bytesWritten = 0;
  int _eventsSinceFlush = 0;
  bool _truncated = false;
  bool _closed = false;
  AppError? _error;

  @override
  int get bytesWritten => _bytesWritten;

  @override
  bool get isTruncated => _truncated;

  @override
  AppError? get error => _error;

  @override
  void add(String rawJson) {
    if (_closed || _truncated || _error != null) return;
    final payload = utf8.encode('$rawJson\n');
    if (_bytesWritten + payload.length > maxBytes) {
      _truncated = true;
      return;
    }
    try {
      _sink.write(payload);
      _bytesWritten += payload.length;
      _eventsSinceFlush += 1;
      if (_bytesWritten >= maxBytes) _truncated = true;
      if (_eventsSinceFlush >= BettercapEventExporter.flushEveryEvents) {
        _eventsSinceFlush = 0;
        unawaited(flush());
      }
    } catch (error) {
      _error = CouldNotExecute('bettercap_export_write', details: '$error');
    }
  }

  @override
  Future<void> flush() async {
    if (_closed || _error != null) return;
    try {
      await _sink.flush();
      _eventsSinceFlush = 0;
    } catch (error) {
      _error = CouldNotExecute('bettercap_export_write', details: '$error');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer.cancel();
    if (_error == null) {
      try {
        await _sink.flush();
      } catch (error) {
        _error = CouldNotExecute('bettercap_export_write', details: '$error');
      }
    }
    try {
      await _sink.close();
    } catch (error) {
      _error ??= CouldNotExecute('bettercap_export_close', details: '$error');
    }
  }
}

/// Sink de producción sobre [RandomAccessFile].
final class _RandomAccessExportSink implements IBettercapExportSink {
  _RandomAccessExportSink(this._file);

  final RandomAccessFile _file;

  @override
  void write(List<int> bytes) => _file.writeFromSync(bytes);

  @override
  Future<void> flush() => _file.flush();

  @override
  Future<void> close() => _file.close();
}
