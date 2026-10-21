import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';

import '../nmap_test_helpers.dart';

NmapCubit _cubit({FakeNmapService? service, FakeNmapCommandBuilder? builder}) {
  return NmapCubit(
    service: service ?? FakeNmapService(),
    builder: builder ?? const NmapCommandBuilder(),
  );
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 1));

Future<void> _ready(NmapCubit cubit) async {
  await cubit.initialize();
  cubit.updateConfig(const NmapScanConfig(targets: '192.168.1.1'));
  cubit.goToStep(NmapStep.confirm);
}

void main() {
  test('console lines are value-equal', () {
    expect(const NmapConsoleLine('x'), const NmapConsoleLine('x'));
    expect(
      const NmapConsoleLine('x').hashCode,
      const NmapConsoleLine('x').hashCode,
    );
    expect(
      const NmapConsoleLine('x', isError: true),
      isNot(const NmapConsoleLine('x')),
    );
  });

  group('NmapCubit initial state', () {
    test('starts in the target step without privilege information', () {
      final cubit = _cubit();
      expect(cubit.state.step, NmapStep.target);
      expect(cubit.state.phase, NmapPhase.configuring);
      expect(cubit.state.outcome, NmapRunOutcome.none);
      expect(cubit.state.privilegeKnown, isFalse);
      expect(cubit.state.isRoot, isFalse);
      expect(cubit.state.command, isNull);
      expect(cubit.state.lines, isEmpty);
      expect(cubit.state.truncated, isFalse);
      expect(cubit.state.hasPrevious, isFalse);
      expect(cubit.state.canGoNext, isFalse);
      expect(cubit.state.canExecute, isFalse);
      expect(cubit.state.elapsed, isNull);
      cubit.close();
    });
  });

  group('NmapCubit.initialize', () {
    test('detects root and builds the preview once', () async {
      final service = FakeNmapService()
        ..privilegeOutput = const CheckNmapPrivilegeSuccess(true);
      final cubit = _cubit(service: service);

      await cubit.initialize();
      await cubit.initialize();

      expect(service.privilegeCalls, 1);
      expect(cubit.state.privilegeKnown, isTrue);
      expect(cubit.state.isRoot, isTrue);
      expect(cubit.state.validationError, isNull);
      expect(cubit.state.command, isNotNull);
      expect(cubit.state.canGoNext, isTrue);
      await cubit.close();
    });

    test('uses sudo when not root', () async {
      final service = FakeNmapService()
        ..privilegeOutput = const CheckNmapPrivilegeSuccess(false);
      final cubit = _cubit(service: service);

      await cubit.initialize();

      expect(cubit.state.isRoot, isFalse);
      expect(cubit.state.privilegeKnown, isTrue);
      await cubit.close();
    });

    test('falls back to sudo when the privilege check fails', () async {
      final service = FakeNmapService()
        ..privilegeOutput = const CheckNmapPrivilegeFailed(
          CouldNotExecute('check_failed'),
        );
      final cubit = _cubit(service: service);

      await cubit.initialize();

      expect(cubit.state.isRoot, isFalse);
      expect(cubit.state.privilegeKnown, isTrue);
      await cubit.close();
    });

    test('does not emit after being closed while checking', () async {
      final completer = Completer<CheckNmapPrivilegeOutput>();
      final service = FakeNmapService()..privilegeCompleter = completer;
      final cubit = _cubit(service: service);
      final future = cubit.initialize();

      final closeFuture = cubit.close();
      completer.complete(const CheckNmapPrivilegeSuccess(true));
      await future;
      await closeFuture;

      expect(cubit.isClosed, isTrue);
    });
  });

  group('NmapCubit configuration and navigation', () {
    test('rebuilds the preview and validates errors', () async {
      final cubit = _cubit();
      await cubit.initialize();

      cubit.updateConfig(const NmapScanConfig(targets: '192.168.1.1'));
      expect(cubit.state.command, isNotNull);
      expect(cubit.state.validationError, isNull);

      cubit.updateConfig(const NmapScanConfig(targets: 'bad target;'));
      expect(cubit.state.command, isNull);
      expect(cubit.state.validationError, isNotNull);
      await cubit.close();
    });

    test('uses a generic message for non-detail errors', () async {
      final builder = FakeNmapCommandBuilder(
        const BuildNmapCommandFailed(GenericError()),
      );
      final cubit = _cubit(builder: builder);

      cubit.updateConfig(const NmapScanConfig(targets: '192.168.1.1'));

      expect(cubit.state.validationError, 'No se pudo preparar el escaneo.');
      await cubit.close();
    });

    test('navigates forward and backward only with a valid command', () async {
      final cubit = _cubit();
      await cubit.initialize();

      cubit.updateConfig(const NmapScanConfig(targets: ''));
      expect(cubit.state.canGoNext, isFalse);
      cubit.nextStep();
      expect(cubit.state.step, NmapStep.target);

      cubit.updateConfig(const NmapScanConfig(targets: '192.168.1.1'));
      expect(cubit.state.canGoNext, isTrue);
      cubit.nextStep();
      expect(cubit.state.step, NmapStep.scan);
      cubit.goToStep(NmapStep.advanced);
      expect(cubit.state.step, NmapStep.advanced);
      cubit.previousStep();
      expect(cubit.state.step, NmapStep.detection);
      cubit.goToStep(NmapStep.confirm);
      cubit.nextStep();
      expect(cubit.state.step, NmapStep.confirm);
      cubit.goToStep(NmapStep.target);
      cubit.previousStep();
      expect(cubit.state.step, NmapStep.target);
      await cubit.close();
    });

    test('ignores updates while running', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      final before = cubit.state.step;

      cubit.updateConfig(const NmapScanConfig(targets: 'other'));
      cubit.goToStep(NmapStep.advanced);
      cubit.previousStep();

      expect(cubit.state.step, before);
      expect(cubit.state.config.targets, '192.168.1.1');
      await handle.finish(0);
      await _flush();
      await cubit.close();
    });
  });

  group('NmapCubit.start', () {
    test('does nothing when execution is not allowed', () async {
      final service = FakeNmapService();
      final cubit = _cubit(service: service);

      await cubit.start();

      expect(service.startCalls, 0);
      await cubit.close();
    });

    test('streams stdout/stderr and completes successfully', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);

      expect(cubit.state.canExecute, isTrue);
      await cubit.start();
      expect(cubit.state.phase, NmapPhase.running);
      expect(cubit.state.startedAt, isNotNull);
      expect(cubit.state.lines, isEmpty);

      handle.emitStdout('one');
      handle.emitStderr('two');
      await _flush();
      expect(cubit.state.lines.map((line) => line.text), ['one', 'two']);
      expect(cubit.state.lines.last.isError, isTrue);

      await handle.finish(0);
      await _flush();
      expect(cubit.state.phase, NmapPhase.finished);
      expect(cubit.state.outcome, NmapRunOutcome.completed);
      expect(cubit.state.exitCode, 0);
      expect(cubit.state.finishedAt, isNotNull);
      expect(cubit.state.elapsed, isNotNull);
      await cubit.close();
    });

    test('marks a non-zero exit as failed', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);

      await cubit.start();
      await handle.finish(2);
      await _flush();

      expect(cubit.state.outcome, NmapRunOutcome.failed);
      expect(cubit.state.exitCode, 2);
      await cubit.close();
    });

    test('reports a start failure as a console error', () async {
      final service = FakeNmapService()
        ..startOutput = const StartNmapScanFailed(
          CouldNotExecute('start_failed', details: 'no se pudo'),
        );
      final cubit = _cubit(service: service);
      await _ready(cubit);

      await cubit.start();

      expect(cubit.state.phase, NmapPhase.finished);
      expect(cubit.state.outcome, NmapRunOutcome.failed);
      expect(cubit.state.lines.single.isError, isTrue);
      expect(cubit.state.lines.single.text, 'no se pudo');
      await cubit.close();
    });

    test('reports a start failure without details with a fallback', () async {
      final service = FakeNmapService()
        ..startOutput = const StartNmapScanFailed(GenericError());
      final cubit = _cubit(service: service);
      await _ready(cubit);

      await cubit.start();

      expect(cubit.state.lines.single.text, 'No se pudo preparar el escaneo.');
      await cubit.close();
    });

    test('ignores a second start while the first is pending', () async {
      final handle = FakeProcessHandle();
      final completer = Completer<StartNmapScanOutput>();
      final service = FakeNmapService()..startCompleter = completer;
      final cubit = _cubit(service: service);
      await _ready(cubit);

      final first = cubit.start();
      await cubit.start();
      expect(service.startCalls, 1);

      completer.complete(StartNmapScanSuccess(fakeSession(handle)));
      await first;
      await handle.finish(0);
      await _flush();
      await cubit.close();
    });

    test('does not emit after being closed while starting', () async {
      final completer = Completer<StartNmapScanOutput>();
      final service = FakeNmapService()..startCompleter = completer;
      final cubit = _cubit(service: service);
      await _ready(cubit);
      final future = cubit.start();

      final closeFuture = cubit.close();
      completer.complete(
        StartNmapScanSuccess(fakeSession(FakeProcessHandle())),
      );
      await future;
      await closeFuture;

      expect(cubit.isClosed, isTrue);
    });
  });

  group('NmapCubit stop/edit/new', () {
    test('stop kills the process and ignores later exit codes', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();

      cubit.stop();
      expect(cubit.state.phase, NmapPhase.finished);
      expect(cubit.state.outcome, NmapRunOutcome.cancelled);
      expect(handle.killCalls, 1);
      handle.emitStdout('late');
      await handle.finish(0);
      await _flush();
      expect(cubit.state.lines, isEmpty);
      expect(cubit.state.outcome, NmapRunOutcome.cancelled);
      await cubit.close();
    });

    test('edit returns to confirm keeping the configuration', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();

      cubit.edit();

      expect(cubit.state.phase, NmapPhase.configuring);
      expect(cubit.state.step, NmapStep.confirm);
      expect(cubit.state.config.targets, '192.168.1.1');
      expect(cubit.state.lines, isEmpty);
      expect(cubit.state.exitCode, isNull);
      expect(cubit.state.startedAt, isNull);
      expect(cubit.state.finishedAt, isNull);
      expect(cubit.state.outcome, NmapRunOutcome.none);
      await cubit.close();
    });

    test('newScan resets the configuration and returns to target', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();

      cubit.newScan();

      expect(cubit.state.phase, NmapPhase.configuring);
      expect(cubit.state.step, NmapStep.target);
      expect(cubit.state.config.targets, '192.168.54.123');
      expect(cubit.state.command, isNotNull);
      expect(cubit.state.validationError, isNull);
      await cubit.close();
    });

    test('newScan while running stops the process', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();

      cubit.newScan();

      expect(handle.killCalls, 1);
      expect(cubit.state.phase, NmapPhase.configuring);
      await cubit.close();
    });

    test('close while running kills the process', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();

      await cubit.close();

      expect(handle.killCalls, 1);
      expect(cubit.isClosed, isTrue);
    });
  });

  group('NmapCubit output buffer', () {
    test('truncates output beyond the memory limit', () async {
      final handle = FakeProcessHandle();
      final session = NmapSession(
        stdoutLines: Stream<String>.fromIterable(
          List<String>.generate(NmapCubit.maxOutputLines + 5, (i) => 'line $i'),
        ),
        stderrLines: const Stream<String>.empty(),
        exitCode: Future.value(0),
        stop: handle.kill,
      );
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(session);
      final cubit = _cubit(service: service);
      await _ready(cubit);

      await cubit.start();
      await _flush();
      await _flush();

      expect(cubit.state.lines.length, NmapCubit.maxOutputLines);
      expect(cubit.state.truncated, isTrue);
      expect(cubit.state.lines.first.text, 'line 5');
      await cubit.close();
    });
  });
}
