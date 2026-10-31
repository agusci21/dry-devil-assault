import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';

class RecordingSink implements IBettercapExportSink {
  final List<int> bytes = <int>[];
  int flushCount = 0;
  int closeCount = 0;
  bool failWrite = false;
  bool failFlush = false;
  bool failClose = false;

  @override
  void write(List<int> data) {
    if (failWrite) throw StateError('write roto');
    bytes.addAll(data);
  }

  @override
  Future<void> flush() async {
    flushCount += 1;
    if (failFlush) throw StateError('flush roto');
  }

  @override
  Future<void> close() async {
    closeCount += 1;
    if (failClose) throw StateError('close roto');
  }
}

const int _permissionMask = 0x1FF;

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('dd_bettercap_export');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<IBettercapEventExporterHandle> openFake(
    RecordingSink sink, {
    required String runId,
    int maxBytes = BettercapEventExporter.defaultMaxBytes,
    Duration flushInterval = const Duration(hours: 1),
  }) async {
    final exporter = BettercapEventExporter(
      maxBytes: maxBytes,
      flushInterval: flushInterval,
      openSink: (path) async => sink,
      setMode: (path, mode) async {},
    );
    final result = await exporter.open(runId: runId, directory: directory.path);
    expect(result.isSuccess, isTrue);
    return result.valueOrNull!;
  }

  group('BettercapEventExporter apertura', () {
    test(
      'crea directorio 0750 y archivo 0600, y escribe una línea por evento',
      () async {
        final exporter = BettercapEventExporter();

        final result = await exporter.open(
          runId: '20260101-120000-abcd',
          directory: '${directory.path}/',
        );
        final handle = result.valueOrNull!;
        addTearDown(handle.close);

        expect(handle.path, '${directory.path}/20260101-120000-abcd.jsonl');
        expect(
          (await directory.stat()).mode & _permissionMask,
          0x1E8,
          reason: 'directorio 0750',
        );
        expect(
          (await File(handle.path).stat()).mode & _permissionMask,
          0x180,
          reason: 'archivo 0600',
        );

        handle.add('{"tag":"a"}');
        handle.add('{"n":2}');
        await handle.flush();
        await handle.close();

        final expected = '{"tag":"a"}\n{"n":2}\n';
        expect(handle.bytesWritten, utf8.encode(expected).length);
        expect(await File(handle.path).readAsString(), expected);
        expect(handle.isTruncated, isFalse);
        expect(handle.error, isNull);
      },
    );

    test('sanea el runId y usa "run" cuando queda vacío', () async {
      final exporter = BettercapEventExporter();
      final unsafe = await exporter.open(
        runId: '../a b',
        directory: directory.path,
      );
      final empty = await exporter.open(runId: '', directory: directory.path);
      addTearDown(unsafe.valueOrNull!.close);
      addTearDown(empty.valueOrNull!.close);

      expect(unsafe.valueOrNull!.path, endsWith('/___a_b.jsonl'));
      expect(empty.valueOrNull!.path, endsWith('/run.jsonl'));
    });

    test('normaliza el fallo al crear el directorio', () async {
      final notADirectory = File('${directory.path}/archivo');
      await notADirectory.writeAsString('x');
      final exporter = BettercapEventExporter();

      final result = await exporter.open(
        runId: 'run',
        directory: notADirectory.path,
      );

      expect(result.isFailure, isTrue);
      expect(
        result.errorOrNull,
        isA<CouldNotExecute>().having(
          (error) => error.code,
          'code',
          'bettercap_export_open',
        ),
      );
    });

    test('cierra el sink si falla el chmod del archivo', () async {
      final sink = RecordingSink()..failClose = true;
      final exporter = BettercapEventExporter(
        openSink: (path) async => sink,
        setMode: (path, mode) async {
          if (mode == '600') throw StateError('sin chmod');
        },
      );

      final result = await exporter.open(
        runId: 'run',
        directory: directory.path,
      );

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull!.message, contains('sin chmod'));
      expect(sink.closeCount, 1);
    });

    test('expone el tope de 5 MiB por defecto', () {
      expect(BettercapEventExporter.defaultMaxBytes, 5 * 1024 * 1024);
      expect(BettercapEventExporter.flushEveryEvents, 50);
    });
  });

  group('BettercapEventExporter handle', () {
    test('trunca al superar el tope y deja de escribir', () async {
      final sink = RecordingSink();
      final handle = await openFake(sink, runId: 'run', maxBytes: 8);
      addTearDown(handle.close);

      handle.add('abc');
      handle.add('de');
      handle.add('fg');

      expect(handle.bytesWritten, 7);
      expect(handle.isTruncated, isTrue);
      expect(utf8.decode(sink.bytes), 'abc\nde\n');

      handle.add('x');
      expect(handle.bytesWritten, 7);
    });

    test('marca truncado al alcanzar exactamente el tope', () async {
      final sink = RecordingSink();
      final handle = await openFake(sink, runId: 'run', maxBytes: 4);
      addTearDown(handle.close);

      handle.add('abc');

      expect(handle.bytesWritten, 4);
      expect(handle.isTruncated, isTrue);
    });

    test('cuenta bytes UTF-8', () async {
      final sink = RecordingSink();
      final handle = await openFake(sink, runId: 'run', maxBytes: 3);
      addTearDown(handle.close);

      handle.add('ñ');

      expect(handle.bytesWritten, 3);
      expect(handle.isTruncated, isTrue);
    });

    test('ignora add después de close', () async {
      final sink = RecordingSink();
      final handle = await openFake(sink, runId: 'run');
      handle.add('a');
      await handle.close();

      handle.add('b');
      await handle.flush();

      expect(handle.bytesWritten, 2);
      expect(utf8.decode(sink.bytes), 'a\n');
    });

    test('un fallo de escritura queda normalizado y no se propaga', () async {
      final sink = RecordingSink()..failWrite = true;
      final handle = await openFake(sink, runId: 'run');
      addTearDown(handle.close);

      handle.add('a');
      handle.add('b');

      expect(handle.error, isA<CouldNotExecute>());
      expect(handle.error!.code, 'bettercap_export_write');
      expect(handle.bytesWritten, 0);
      await handle.close();
    });

    test('un fallo de flush queda normalizado', () async {
      final sink = RecordingSink()..failFlush = true;
      final handle = await openFake(sink, runId: 'run');
      addTearDown(handle.close);

      await handle.flush();
      await handle.flush();

      expect(handle.error!.code, 'bettercap_export_write');
      expect(sink.flushCount, 1);
    });

    test('un fallo de close queda normalizado', () async {
      final sink = RecordingSink()..failClose = true;
      final handle = await openFake(sink, runId: 'run');

      await handle.close();
      await handle.close();

      expect(handle.error!.code, 'bettercap_export_close');
      expect(sink.closeCount, 1);
    });

    test('si el flush de close falla, igualmente cierra el sink', () async {
      final sink = RecordingSink()..failFlush = true;
      final handle = await openFake(sink, runId: 'run');

      await handle.close();

      expect(handle.error!.code, 'bettercap_export_write');
      expect(sink.closeCount, 1);
    });

    test('hace flush automático al acumular 50 eventos', () async {
      final sink = RecordingSink();
      final handle = await openFake(sink, runId: 'run');
      addTearDown(handle.close);

      for (var index = 0; index < 49; index += 1) {
        handle.add('e');
      }
      expect(sink.flushCount, 0);

      handle.add('e');
      await Future<void>.delayed(Duration.zero);

      expect(sink.flushCount, 1);
    });

    test('hace flush periódico según flushInterval', () async {
      final sink = RecordingSink();
      final handle = await openFake(
        sink,
        runId: 'run',
        flushInterval: const Duration(milliseconds: 5),
      );
      addTearDown(handle.close);

      handle.add('e');
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(sink.flushCount, greaterThanOrEqualTo(1));
    });
  });
}
