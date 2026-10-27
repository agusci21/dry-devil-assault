import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// Opens the underlying file handle. Injectable so tests can exercise I/O
/// failures (disk full, read-only SD card) without touching the real device.
typedef RandomAccessFileOpener = Future<RandomAccessFile> Function(String path);

/// Appends JSON-lines entries to a file and rotates it by size.
///
/// Size-based rotation is done inside the app (not only with logrotate) because
/// the target is a Raspberry Pi with an SD card: an unattended kiosk must not
/// be able to fill the card even when `cron`/logrotate is not running.
final class FileLogSink implements ILogSink {
  FileLogSink._({
    required String path,
    required int maxBytes,
    required int maxFiles,
    required void Function(Object error)? onError,
    required RandomAccessFileOpener openFile,
  }) : _path = path,
       _maxBytes = maxBytes,
       _maxFiles = maxFiles,
       _onError = onError,
       _openFile = openFile;

  /// Default size of a single log file (1 MiB).
  static const int defaultMaxBytes = 1024 * 1024;

  /// Number of rotated backups kept (`dry_devil.log.1` … `.3`).
  static const int defaultMaxFiles = 3;

  /// Opens (or creates) `path` for appending.
  static Future<FileLogSink> open({
    required String path,
    int maxBytes = defaultMaxBytes,
    int maxFiles = defaultMaxFiles,
    void Function(Object error)? onError,
    RandomAccessFileOpener? openFile,
  }) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final sink = FileLogSink._(
      path: path,
      maxBytes: maxBytes,
      maxFiles: maxFiles,
      onError: onError,
      openFile:
          openFile ?? (path) => File(path).open(mode: FileMode.append),
    );
    await sink._open();
    return sink;
  }

  final String _path;
  final int _maxBytes;
  final int _maxFiles;
  final void Function(Object error)? _onError;
  final RandomAccessFileOpener _openFile;

  RandomAccessFile? _file;
  Future<void> _pending = Future<void>.value();

  String get path => _path;

  Future<void> _open() async {
    _file = await _openFile(_path);
  }

  @override
  Future<void> write(AppLogEntry entry) {
    final line = '${entry.toJsonLine()}\n';
    _pending = _pending.then((_) => _append(line));
    return _pending;
  }

  Future<void> _append(String line) async {
    try {
      final file = _file;
      if (file == null) return;
      final lineBytes = utf8.encode(line).length;
      if (await file.length() + lineBytes > _maxBytes) {
        await _rotate();
      }
      await _file?.writeString(line);
    } catch (error) {
      _onError?.call(error);
    }
  }

  Future<void> _rotate() async {
    await _file?.close();
    _file = null;
    for (var index = _maxFiles - 1; index >= 1; index--) {
      final from = File('$_path.$index');
      if (!await from.exists()) continue;
      final to = File('$_path.${index + 1}');
      if (await to.exists()) await to.delete();
      await from.rename(to.path);
    }
    final current = File(_path);
    if (await current.exists()) {
      await current.rename('$_path.1');
    }
    await _open();
  }

  @override
  Future<void> flush() async {
    _pending = _pending.then((_) async {
      try {
        await _file?.flush();
      } catch (error) {
        _onError?.call(error);
      }
    });
    return _pending;
  }

  @override
  Future<void> close() async {
    await flush();
    try {
      await _file?.close();
    } catch (error) {
      _onError?.call(error);
    }
    _file = null;
  }
}
