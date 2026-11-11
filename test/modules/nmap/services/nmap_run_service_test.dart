import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

import '../nmap_fixtures.dart';
import '../nmap_test_helpers.dart';

void main() {
  group('NmapRunService', () {
    test('parses the XML, saves the record and returns success', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(
        handle,
        reportXml: Future<String?>.value('<nmaprun/>'),
      );
      final report = sampleScanReport();
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final parser = FakeNmapReportParser()
        ..output = ParseNmapReportSuccess(report);
      final history = FakeNmapHistoryService();
      final service = NmapRunService(
        service: nmap,
        reportParser: parser,
        historyService: history,
      );
      final command = fakeCommand();
      final lines = <String>[];

      final future = service.run(
        RunNmapScanInput(command: command, origin: 'remote', onLine: lines.add),
      );
      await pumpEventQueue();

      expect(service.isRunning, isTrue);
      handle.emitStdout('Starting Nmap');
      handle.emitStderr('Warning');
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      final success = output as RunNmapScanSuccess;
      expect(success.exitCode, 0);
      expect(success.report, same(report));
      expect(success.record.report, same(report));
      expect(success.record.command, command.display);
      expect(success.record.targets, command.targets);
      expect(success.record.outcome, NmapScanOutcome.completed);
      expect(success.record.exitCode, 0);
      expect(service.isRunning, isFalse);
      expect(lines, ['Starting Nmap', 'Warning']);
      expect(nmap.startCalls, 1);
      expect(parser.calls, 1);
      expect(parser.lastXml, '<nmaprun/>');
      expect(history.saveCalls, 1);
      expect(history.lastRecord, same(success.record));
    });

    test(
      'returns success with a null report when the XML is missing',
      () async {
        final handle = FakeProcessHandle();
        final session = fakeSession(handle, reportXml: Future<String?>.value());
        final nmap = FakeNmapService()
          ..startOutput = StartNmapScanSuccess(session);
        final parser = FakeNmapReportParser()
          ..output = ParseNmapReportSuccess(sampleScanReport());
        final history = FakeNmapHistoryService();
        final service = NmapRunService(
          service: nmap,
          reportParser: parser,
          historyService: history,
        );

        final future = service.run(RunNmapScanInput(command: fakeCommand()));
        await pumpEventQueue();
        await handle.finish(0);

        final output = await future;

        expect(output, isA<RunNmapScanSuccess>());
        final success = output as RunNmapScanSuccess;
        expect(success.report, isNull);
        expect(success.record.report, isNull);
        expect(success.record.outcome, NmapScanOutcome.completed);
        expect(parser.calls, 0);
        expect(history.saveCalls, 1);
      },
    );

    test('treats a blank XML as missing', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(
        handle,
        reportXml: Future<String?>.value('   '),
      );
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final parser = FakeNmapReportParser()
        ..output = ParseNmapReportSuccess(sampleScanReport());
      final service = NmapRunService(
        service: nmap,
        reportParser: parser,
        historyService: FakeNmapHistoryService(),
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect((output as RunNmapScanSuccess).report, isNull);
      expect(parser.calls, 0);
    });

    test('returns success without report when parsing fails', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(
        handle,
        reportXml: Future<String?>.value('<nmaprun/>'),
      );
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportFailed(GenericError());
      final history = FakeNmapHistoryService();
      final service = NmapRunService(
        service: nmap,
        reportParser: parser,
        historyService: history,
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      final success = output as RunNmapScanSuccess;
      expect(success.report, isNull);
      expect(success.record.report, isNull);
      expect(parser.calls, 1);
      expect(history.saveCalls, 1);
    });

    test('returns success with failed outcome on non-zero exit', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(handle, reportXml: Future<String?>.value());
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final history = FakeNmapHistoryService();
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser(),
        historyService: history,
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      await handle.finish(3);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      final success = output as RunNmapScanSuccess;
      expect(success.exitCode, 3);
      expect(success.record.exitCode, 3);
      expect(success.record.outcome, NmapScanOutcome.failed);
      expect(history.saveCalls, 1);
    });

    test('forwards the inactivity timeout to the Nmap service', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(
        handle,
        reportXml: Future<String?>.value('<nmaprun/>'),
      );
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser()
          ..output = ParseNmapReportSuccess(sampleScanReport()),
        historyService: FakeNmapHistoryService(),
      );

      final future = service.run(
        RunNmapScanInput(
          command: fakeCommand(),
          timeout: const Duration(minutes: 10),
        ),
      );
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      expect(
        nmap.lastStartInput?.inactivityTimeout,
        const Duration(minutes: 10),
      );
    });

    test('interrupts an inactive scan and keeps the partial report', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(
        handle,
        reportXml: Future<String?>.value('<nmaprun/>'),
      );
      final report = sampleScanReport();
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final history = FakeNmapHistoryService();
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser()
          ..output = ParseNmapReportSuccess(report),
        historyService: history,
      );

      final future = service.run(
        RunNmapScanInput(
          command: fakeCommand(),
          timeout: const Duration(milliseconds: 40),
        ),
      );
      await pumpEventQueue();

      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(handle.interruptCalls, 1);

      await handle.finish(130);
      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      final success = output as RunNmapScanSuccess;
      expect(success.timedOut, isTrue);
      expect(success.exitCode, 130);
      expect(success.report, same(report));
      expect(success.record.outcome, NmapScanOutcome.timedOut);
      expect(success.record.report, same(report));
      expect(history.lastRecord?.outcome, NmapScanOutcome.timedOut);
    });

    test('returns Failed when start fails', () async {
      final nmap = FakeNmapService()
        ..startOutput = const StartNmapScanFailed(fakeFailure);
      final parser = FakeNmapReportParser();
      final history = FakeNmapHistoryService();
      final service = NmapRunService(
        service: nmap,
        reportParser: parser,
        historyService: history,
      );

      final output = await service.run(
        RunNmapScanInput(command: fakeCommand()),
      );

      expect(output, isA<RunNmapScanFailed>());
      expect((output as RunNmapScanFailed).error, same(fakeFailure));
      expect(service.isRunning, isFalse);
      expect(parser.calls, 0);
      expect(history.saveCalls, 0);
    });

    test('returns Failed when start throws unexpectedly', () async {
      final completer = Completer<StartNmapScanOutput>();
      final nmap = FakeNmapService()..startCompleter = completer;
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser(),
        historyService: FakeNmapHistoryService(),
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      completer.completeError(StateError('boom'));

      final output = await future;

      expect(output, isA<RunNmapScanFailed>());
      final error = (output as RunNmapScanFailed).error;
      expect(error, isA<UnexpectedError>());
      expect(error.message, contains('boom'));
      expect(service.isRunning, isFalse);
    });

    test('rejects a second run while one is active with busy', () async {
      final completer = Completer<StartNmapScanOutput>();
      final nmap = FakeNmapService()..startCompleter = completer;
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser(),
        historyService: FakeNmapHistoryService(),
      );

      final first = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      expect(service.isRunning, isTrue);

      final second = await service.run(
        RunNmapScanInput(command: fakeCommand()),
      );

      expect(second, isA<RunNmapScanFailed>());
      final error = (second as RunNmapScanFailed).error;
      expect(error, isA<CouldNotExecute>());
      expect((error as CouldNotExecute).code, 'busy');
      expect(nmap.startCalls, 1);

      completer.complete(const StartNmapScanFailed(fakeFailure));
      expect(await first, isA<RunNmapScanFailed>());
      expect(service.isRunning, isFalse);
    });

    test(
      'cancel stops the active session and saves a cancelled record',
      () async {
        final handle = FakeProcessHandle();
        final session = fakeSession(
          handle,
          reportXml: Future<String?>.value('<nmaprun/>'),
        );
        final nmap = FakeNmapService()
          ..startOutput = StartNmapScanSuccess(session);
        final parser = FakeNmapReportParser()
          ..output = ParseNmapReportSuccess(sampleScanReport());
        final history = FakeNmapHistoryService();
        final service = NmapRunService(
          service: nmap,
          reportParser: parser,
          historyService: history,
        );

        final future = service.run(RunNmapScanInput(command: fakeCommand()));
        await pumpEventQueue();

        service.cancel();

        expect(handle.killCalls, 1);
        expect(service.isRunning, isTrue);

        await handle.finish(1);
        final output = await future;

        expect(output, isA<RunNmapScanSuccess>());
        final success = output as RunNmapScanSuccess;
        expect(success.report, isNull);
        expect(success.record.report, isNull);
        expect(success.record.outcome, NmapScanOutcome.cancelled);
        expect(parser.calls, 0);
        expect(history.saveCalls, 1);
        expect(service.isRunning, isFalse);
      },
    );

    test('cancel is a no-op when no scan is active', () {
      final service = NmapRunService(
        service: FakeNmapService(),
        reportParser: FakeNmapReportParser(),
        historyService: FakeNmapHistoryService(),
      );

      service.cancel();

      expect(service.isRunning, isFalse);
    });

    test('returns success even when persistence fails', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(handle, reportXml: Future<String?>.value());
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final history = FakeNmapHistoryService()
        ..saveOutput = const SaveNmapScanFailed(fakeFailure);
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser(),
        historyService: history,
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      expect(history.saveCalls, 1);
    });

    test('returns success even when persistence throws', () async {
      final handle = FakeProcessHandle();
      final session = fakeSession(handle, reportXml: Future<String?>.value());
      final nmap = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final history = FakeNmapHistoryService()
        ..saveError = Exception('disco lleno');
      final service = NmapRunService(
        service: nmap,
        reportParser: FakeNmapReportParser(),
        historyService: history,
      );

      final future = service.run(RunNmapScanInput(command: fakeCommand()));
      await pumpEventQueue();
      await handle.finish(0);

      final output = await future;

      expect(output, isA<RunNmapScanSuccess>());
      expect(history.saveCalls, 1);
    });
  });
}
