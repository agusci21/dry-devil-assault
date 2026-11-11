import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/nmap_scan_operation.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';

import '../../nmap/nmap_fixtures.dart';
import '../../nmap/nmap_test_helpers.dart';

final class _FakeRunService implements INmapRunService {
  RunNmapScanOutput? output;
  Object? error;
  int runCalls = 0;
  int cancelCalls = 0;
  RunNmapScanInput? lastInput;

  @override
  bool get isRunning => false;

  @override
  Future<RunNmapScanOutput> run(RunNmapScanInput input) async {
    runCalls++;
    lastInput = input;
    if (error != null) throw error!;
    return output ?? const RunNmapScanFailed(CouldNotExecute('busy'));
  }

  @override
  void cancel() => cancelCalls++;
}

final class _FakeBuilder implements INmapCommandBuilder {
  BuildNmapCommandOutput? output;
  int calls = 0;
  BuildNmapCommandInput? lastInput;

  @override
  BuildNmapCommandOutput build(BuildNmapCommandInput input) {
    calls++;
    lastInput = input;
    return output ?? BuildNmapCommandSuccess(fakeCommand(sudo: false));
  }
}

ControlOperationContext _context({
  Map<String, dynamic> arguments = const {},
  List<String>? outputs,
}) {
  return ControlOperationContext(
    arguments: ControlArguments(arguments),
    impactUi: false,
    emitOutput: (stream, data) => outputs?.add('$stream:$data'),
    emitProgress: (percent, message) {},
  );
}

void main() {
  group('NmapScanOperation', () {
    test('describes the scan action and its arguments', () {
      final operation = NmapScanOperation(
        runService: _FakeRunService(),
        commandBuilder: _FakeBuilder(),
      );

      expect(operation.module, 'nmap');
      expect(operation.action, 'scan');
      expect(operation.descriptor.id, 'scan');
      expect(operation.descriptor.arguments.map((argument) => argument.name), [
        'target',
        'osDetection',
        'extra',
      ]);
      expect(operation.descriptor.arguments.first.required, isTrue);
      expect(
        operation.descriptor.arguments.first.defaultValue,
        '192.168.1.0/24',
      );
    });

    test('rejects an empty target without building a command', () async {
      final builder = _FakeBuilder();
      final operation = NmapScanOperation(
        runService: _FakeRunService(),
        commandBuilder: builder,
      );

      final result = await operation.execute(
        _context(arguments: const {'target': '   '}),
      );

      expect(result, isA<Failure<Map<String, dynamic>>>());
      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'invalid_argument:target');
      expect(builder.calls, 0);
    });

    test('rejects a non-string target', () async {
      final builder = _FakeBuilder();
      final operation = NmapScanOperation(
        runService: _FakeRunService(),
        commandBuilder: builder,
      );

      final result = await operation.execute(
        _context(arguments: const {'target': 42}),
      );

      expect(result.errorOrNull?.code, 'invalid_argument:target');
      expect(builder.calls, 0);
    });

    test('runs the built command and reports the host count', () async {
      final builder = _FakeBuilder();
      final runService = _FakeRunService();
      final command = fakeCommand(sudo: false);
      final report = sampleScanReport();
      final outputs = <String>[];
      builder.output = BuildNmapCommandSuccess(command);
      runService.output = RunNmapScanSuccess(
        report: report,
        record: sampleScanRecord(report: report),
        exitCode: 0,
      );
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: builder,
      );

      final result = await operation.execute(
        _context(arguments: const {'target': '10.0.0.0/24'}, outputs: outputs),
      );

      expect(result.valueOrNull, {
        'hosts': 3,
        'exitCode': 0,
        'timedOut': false,
      });
      expect(builder.lastInput?.config.targets, '10.0.0.0/24');
      expect(builder.lastInput?.config.detectionFlags, isEmpty);
      expect(builder.lastInput?.useSudo, isFalse);
      expect(runService.lastInput?.command, same(command));
      expect(runService.lastInput?.origin, 'remote');
      expect(runService.lastInput?.timeout, const Duration(minutes: 2));

      runService.lastInput?.onLine?.call('Starting Nmap');
      expect(outputs, ['stdout:Starting Nmap\n']);
    });

    test('uses the default target and enables OS detection', () async {
      final builder = _FakeBuilder();
      final runService = _FakeRunService();
      runService.output = RunNmapScanSuccess(
        report: sampleScanReport(),
        record: sampleScanRecord(),
        exitCode: 0,
      );
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: builder,
      );

      await operation.execute(_context(arguments: const {'osDetection': true}));

      expect(builder.lastInput?.config.targets, '192.168.1.0/24');
      expect(builder.lastInput?.config.detectionFlags, {
        NmapDetectionFlag.osDetection,
      });
    });

    test('reports zero hosts when the report is unavailable', () async {
      final runService = _FakeRunService();
      runService.output = RunNmapScanSuccess(
        report: null,
        record: sampleScanRecord(report: null),
        exitCode: 1,
      );
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: _FakeBuilder(),
      );

      final result = await operation.execute(_context());

      expect(result.valueOrNull, {
        'hosts': 0,
        'exitCode': 1,
        'timedOut': false,
      });
    });

    test('rejects a non-boolean OS detection flag', () async {
      final builder = _FakeBuilder();
      final operation = NmapScanOperation(
        runService: _FakeRunService(),
        commandBuilder: builder,
      );

      final result = await operation.execute(
        _context(arguments: const {'osDetection': 'yes'}),
      );

      expect(result.errorOrNull?.code, 'invalid_argument:osDetection');
      expect(builder.calls, 0);
    });

    test('propagates a command-builder failure', () async {
      const error = CouldNotExecute('nmap_target_invalid');
      final builder = _FakeBuilder()
        ..output = const BuildNmapCommandFailed(error);
      final runService = _FakeRunService();
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: builder,
      );

      final result = await operation.execute(_context());

      expect(result.errorOrNull, same(error));
      expect(runService.runCalls, 0);
    });

    test('propagates a run failure', () async {
      const error = CouldNotExecute('busy');
      final runService = _FakeRunService()
        ..output = const RunNmapScanFailed(error);
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: _FakeBuilder(),
      );

      final result = await operation.execute(_context());

      expect(result.errorOrNull, same(error));
    });

    test('normalizes an unexpected run exception', () async {
      final runService = _FakeRunService()..error = StateError('boom');
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: _FakeBuilder(),
      );

      final result = await operation.execute(_context());

      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error?.code, 'nmap_scan_failed');
      expect((error as CouldNotExecute).details, contains('boom'));
    });

    test('appends validated extra arguments to the built command', () async {
      final builder = _FakeBuilder();
      final runService = _FakeRunService();
      final command = fakeCommand(sudo: false);
      final report = sampleScanReport();
      builder.output = BuildNmapCommandSuccess(command);
      runService.output = RunNmapScanSuccess(
        report: report,
        record: sampleScanRecord(report: report),
        exitCode: 0,
      );
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: builder,
      );

      await operation.execute(
        _context(
          arguments: const {'target': '10.0.0.0/24', 'extra': '-T4 -p 22,80'},
        ),
      );

      expect(runService.lastInput?.command.arguments, [
        ...command.arguments,
        '-T4',
        '-p',
        '22,80',
      ]);
    });

    test('rejects extra arguments with shell metacharacters', () async {
      final builder = _FakeBuilder();
      final runService = _FakeRunService();
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: builder,
      );

      final result = await operation.execute(
        _context(
          arguments: const {'target': '10.0.0.0/24', 'extra': '-T4; rm -rf /'},
        ),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(builder.calls, 0);
      expect(runService.runCalls, 0);
    });

    test('cancels through the run service', () {
      final runService = _FakeRunService();
      final operation = NmapScanOperation(
        runService: runService,
        commandBuilder: _FakeBuilder(),
      );

      operation.cancel();

      expect(runService.cancelCalls, 1);
    });
  });
}
