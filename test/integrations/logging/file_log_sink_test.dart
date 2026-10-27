import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/logging/file_log_sink.dart';

AppLogEntry _entry(String message, {int level = 1}) => AppLogEntry(
  timestamp: DateTime.utc(2026, 10, 22, 12, 0, 0),
  level: AppLogLevel.values[level],
  event: 'test.event',
  message: message,
);

final class _FakeRandomAccessFile implements RandomAccessFile {
  int size = 0;
  final List<String> writes = <String>[];
  Object? lengthError;
  Object? writeError;
  Object? flushError;
  Object? closeError;

  @override
  Future<int> length() async {
    if (lengthError != null) throw lengthError!;
    return size;
  }

  @override
  Future<RandomAccessFile> writeString(
    String value, {
    Encoding encoding = utf8,
  }) async {
    if (writeError != null) throw writeError!;
    writes.add(value);
    size += utf8.encode(value).length;
    return this;
  }

  @override
  Future<RandomAccessFile> flush() async {
    if (flushError != null) throw flushError!;
    return this;
  }

  @override
  Future<void> close() async {
    if (closeError != null) throw closeError!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('dd_log_sink_');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('creates the directory and appends one JSON line per entry', () async {
    final path = '${directory.path}/nested/dry_devil.log';
    final sink = await FileLogSink.open(path: path);

    await sink.write(_entry('primera'));
    await sink.write(_entry('segunda'));
    await sink.flush();
    await sink.close();

    expect(sink.path, path);
    final lines = await File(path).readAsLines();
    expect(lines, hasLength(2));
    expect(
      (jsonDecode(lines.first) as Map<String, dynamic>)['message'],
      'primera',
    );
    expect(
      (jsonDecode(lines.last) as Map<String, dynamic>)['message'],
      'segunda',
    );
  });

  test('rotates by size, keeping the configured number of backups', () async {
    final path = '${directory.path}/dry_devil.log';
    final sink = await FileLogSink.open(
      path: path,
      maxBytes: 200,
      maxFiles: 2,
    );

    for (var index = 0; index < 4; index++) {
      await sink.write(_entry('x' * 60));
    }
    await sink.flush();
    await sink.close();

    expect(await File(path).exists(), isTrue);
    expect(await File('$path.1').exists(), isTrue);
    expect(await File('$path.2').exists(), isTrue);
  });

  test('ignores a write after close', () async {
    final path = '${directory.path}/dry_devil.log';
    final sink = await FileLogSink.open(path: path);
    await sink.close();

    await sink.write(_entry('tarde'));
    await sink.flush();

    expect(await File(path).readAsString(), isEmpty);
  });

  test('reports I/O errors without throwing', () async {
    final errors = <Object>[];
    final fake = _FakeRandomAccessFile()..lengthError = const FileSystemException('read-only');
    final sink = await FileLogSink.open(
      path: '${directory.path}/fake.log',
      onError: errors.add,
      openFile: (_) async => fake,
    );

    await sink.write(_entry('falla'));
    fake
      ..lengthError = null
      ..flushError = const FileSystemException('flush');
    await sink.flush();
    fake
      ..flushError = null
      ..closeError = const FileSystemException('close');
    await sink.close();
    await sink.write(_entry('cerrado'));

    expect(errors, hasLength(3));
  });

  test('open fails when the parent path is not a directory', () async {
    final blocker = File('${directory.path}/blocker');
    await blocker.writeAsString('x');

    await expectLater(
      FileLogSink.open(path: '${blocker.path}/dry_devil.log'),
      throwsA(isA<FileSystemException>()),
    );
  });
}
