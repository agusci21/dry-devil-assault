import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';

import '../nmap_test_helpers.dart';
import '../../../test_helpers.dart';

NmapCubit _cubit({
  FakeNmapService? service,
  FakeNmapCommandBuilder? builder,
  INmapReportParser? reportParser,
  FakeNmapHistoryService? historyService,
  ISystemInfoService? systemInfoService,
  Duration elapsedTick = const Duration(seconds: 1),
}) {
  return NmapCubit(
    service: service ?? FakeNmapService(),
    builder: builder ?? const NmapCommandBuilder(),
    reportParser: reportParser ?? const NmapReportParser(),
    historyService: historyService ?? FakeNmapHistoryService(),
    systemInfoService: systemInfoService,
    elapsedTick: elapsedTick,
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

    test('forwards the inactivity timeout to the service', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();

      expect(
        service.lastStartInput?.inactivityTimeout,
        const Duration(minutes: 2),
      );

      await handle.finish(0);
      await _flush();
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
      expect(cubit.state.config.targets, '192.168.54.0/24');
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

  group('NmapCubit target suggestions', () {
    test(
      'uses the local /24 subnet when the system snapshot succeeds',
      () async {
        final cubit = _cubit(
          systemInfoService: FakeSystemInfoService(
            GetSystemInfoSuccess(buildSystemInfo()),
          ),
        );

        await cubit.initialize();

        expect(cubit.state.config.targets, '192.168.1.0/24');
        await cubit.close();
      },
    );

    test('keeps the default target when the snapshot fails', () async {
      final cubit = _cubit(
        systemInfoService: FakeSystemInfoService(
          const GetSystemInfoFailed(GenericError()),
        ),
      );

      await cubit.initialize();

      expect(cubit.state.config.targets, '192.168.54.0/24');
      await cubit.close();
    });

    test('keeps the default target when no address can be derived', () async {
      final cubit = _cubit(
        systemInfoService: FakeSystemInfoService(
          GetSystemInfoSuccess(
            buildSystemInfo().copyWith(ipAddresses: const []),
          ),
        ),
      );

      await cubit.initialize();

      expect(cubit.state.config.targets, '192.168.54.0/24');
      await cubit.close();
    });

    test(
      'does not overwrite a target edited before the snapshot arrives',
      () async {
        final completer = Completer<GetSystemInfoOutput>();
        final cubit = _cubit(
          systemInfoService: CompleterSystemInfoService(completer),
        );
        final initializing = cubit.initialize();

        cubit.updateConfig(const NmapScanConfig(targets: '10.0.0.0/24'));
        completer.complete(GetSystemInfoSuccess(buildSystemInfo()));
        await initializing;

        expect(cubit.state.config.targets, '10.0.0.0/24');
        await cubit.close();
      },
    );

    test('newScan re-applies the local subnet', () async {
      final cubit = _cubit(
        systemInfoService: FakeSystemInfoService(
          GetSystemInfoSuccess(buildSystemInfo()),
        ),
      );
      await cubit.initialize();
      cubit.updateConfig(const NmapScanConfig(targets: '10.0.0.9'));

      cubit.newScan();
      await _flush();

      expect(cubit.state.config.targets, '192.168.1.0/24');
      await cubit.close();
    });

    test('rescanHost prefills the host IP and preserves options', () async {
      final cubit = _cubit();
      await cubit.initialize();
      cubit.updateConfig(
        const NmapScanConfig(
          targets: '10.0.0.0/24',
          detectionFlags: {NmapDetectionFlag.serviceVersion},
        ),
      );

      cubit.rescanHost(
        const NmapHost(address: '10.0.0.42', status: NmapHostStatus.up),
      );

      expect(cubit.state.phase, NmapPhase.configuring);
      expect(cubit.state.step, NmapStep.target);
      expect(cubit.state.config.targets, '10.0.0.42');
      expect(cubit.state.config.detectionFlags, {
        NmapDetectionFlag.serviceVersion,
      });
      await cubit.close();
    });

    test(
      'applySuggestion configures and opens the confirmation step',
      () async {
        final cubit = _cubit();
        await cubit.initialize();

        cubit.applySuggestion(
          const NmapScanConfig(
            targets: '10.0.0.42',
            detectionFlags: {NmapDetectionFlag.osDetection},
            scriptCategories: {NmapScriptCategory.vuln},
          ),
        );

        expect(cubit.state.phase, NmapPhase.configuring);
        expect(cubit.state.step, NmapStep.confirm);
        expect(cubit.state.config.targets, '10.0.0.42');
        expect(cubit.state.config.scriptCategories, {NmapScriptCategory.vuln});
        await cubit.close();
      },
    );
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
        reportXml: Future<String?>.value(),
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

  group('NmapCubit report parsing', () {
    test('parses the XML report and opens the results screen', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('<nmaprun/>')),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportSuccess(_sampleReport);
      final history = FakeNmapHistoryService();
      final cubit = _cubit(
        service: service,
        reportParser: parser,
        historyService: history,
      );
      await _ready(cubit);
      await cubit.start();

      await handle.finish(0);
      await _flush();
      await _flush();

      expect(parser.calls, 1);
      expect(parser.lastXml, '<nmaprun/>');
      expect(cubit.state.report, same(_sampleReport));
      expect(cubit.state.reportLoading, isFalse);
      expect(cubit.state.view, NmapResultView.results);
      expect(cubit.state.reportHosts, hasLength(2));
      expect(cubit.state.canShowResults, isTrue);
      expect(history.saveCalls, 1);
      expect(history.lastRecord?.report, same(_sampleReport));
      expect(cubit.state.historySaved, isTrue);

      cubit.showConsole();
      expect(cubit.state.view, NmapResultView.console);
      cubit.setResultPane(NmapResultPane.topology);
      expect(cubit.state.view, NmapResultView.results);
      expect(cubit.state.resultPane, NmapResultPane.topology);
      cubit.showResults();
      expect(cubit.state.view, NmapResultView.results);
      cubit.setResultPane(NmapResultPane.topology);
      expect(cubit.state.resultPane, NmapResultPane.topology);
      await cubit.close();
    });

    test('ignores result navigation before a report exists', () async {
      final cubit = _cubit();
      await _ready(cubit);

      cubit.showConsole();
      cubit.showResults();
      cubit.setResultPane(NmapResultPane.topology);

      expect(cubit.state.view, NmapResultView.console);
      expect(cubit.state.resultPane, NmapResultPane.list);
      expect(cubit.state.reportHosts, isEmpty);
      expect(cubit.state.canShowResults, isFalse);
      await cubit.close();
    });

    test('selects hosts and toggles the compact detail', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('<nmaprun/>')),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportSuccess(_sampleReport);
      final cubit = _cubit(service: service, reportParser: parser);
      await _ready(cubit);

      cubit.selectHost(1);
      expect(cubit.state.selectedHostIndex, 0);

      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(cubit.state.selectedHostNumber, 1);
      cubit.selectHost(1);
      expect(cubit.state.selectedHost?.address, '10.0.0.2');
      cubit.selectHost(99);
      expect(cubit.state.selectedHost?.address, '10.0.0.2');
      cubit.selectHost(-3);
      expect(cubit.state.selectedHost?.address, '10.0.0.1');

      cubit.nextHost();
      expect(cubit.state.selectedHost?.address, '10.0.0.2');
      cubit.nextHost();
      expect(cubit.state.selectedHost?.address, '10.0.0.1');
      cubit.previousHost();
      expect(cubit.state.selectedHost?.address, '10.0.0.2');

      expect(cubit.state.hostDetailOpen, isFalse);
      cubit.setHostDetailOpen(true);
      expect(cubit.state.hostDetailOpen, isTrue);
      cubit.setHostDetailOpen(true);
      expect(cubit.state.hostDetailOpen, isTrue);
      cubit.setResultPane(NmapResultPane.topology);
      expect(cubit.state.resultPane, NmapResultPane.topology);
      expect(cubit.state.hostDetailOpen, isFalse);

      cubit.showConsole();
      expect(cubit.state.hostDetailOpen, isFalse);
      cubit.setHostDetailOpen(true);
      expect(cubit.state.hostDetailOpen, isFalse);

      await cubit.close();
    });

    test('ignores host navigation without a report', () async {
      final cubit = _cubit();
      await _ready(cubit);

      cubit.previousHost();
      cubit.nextHost();
      cubit.selectHost(0);
      cubit.setHostDetailOpen(true);

      expect(cubit.state.selectedHostIndex, 0);
      expect(cubit.state.hostDetailOpen, isFalse);
      await cubit.close();
    });

    test('keeps the results visible when history saving fails', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('<nmaprun/>')),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportSuccess(_sampleReport);
      final history = FakeNmapHistoryService()
        ..saveOutput = const SaveNmapScanFailed(
          CouldNotExecute('save_failed', details: 'disco lleno'),
        );
      final cubit = _cubit(
        service: service,
        reportParser: parser,
        historyService: history,
      );
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(cubit.state.view, NmapResultView.results);
      expect(cubit.state.report, same(_sampleReport));
      expect(cubit.state.historySaved, isFalse);
      expect(cubit.state.historyError, 'disco lleno');
      await cubit.close();
    });

    test('uses a generic message when history saving has no details', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value()),
        );
      final history = FakeNmapHistoryService()
        ..saveOutput = const SaveNmapScanFailed(GenericError());
      final cubit = _cubit(service: service, historyService: history);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(
        cubit.state.historyError,
        'No se pudo guardar el escaneo en el historial.',
      );
      await cubit.close();
    });

    test('persists a cancelled scan without a report', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final history = FakeNmapHistoryService();
      final cubit = _cubit(service: service, historyService: history);
      await _ready(cubit);
      await cubit.start();
      cubit.stop();
      await _flush();
      await _flush();

      expect(history.saveCalls, 1);
      expect(history.lastRecord?.outcome, NmapScanOutcome.cancelled);
      expect(history.lastRecord?.report, isNull);
      expect(cubit.state.historySaved, isTrue);
      await cubit.close();
    });

    test('reports an unreadable report after a completed scan', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('   ')),
        );
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(cubit.state.reportLoading, isFalse);
      expect(
        cubit.state.reportError,
        'No se pudo leer el reporte del escaneo.',
      );
      expect(cubit.state.view, NmapResultView.console);
      await cubit.close();
    });

    test('does not flag a missing report after a failed scan', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(1);
      await _flush();
      await _flush();

      expect(cubit.state.outcome, NmapRunOutcome.failed);
      expect(cubit.state.reportError, isNull);
      expect(cubit.state.reportLoading, isFalse);
      await cubit.close();
    });

    test('shows parser details and keeps the console visible', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('<broken>')),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportFailed(
          CouldNotExecute('bad_xml', details: 'XML roto'),
        );
      final cubit = _cubit(service: service, reportParser: parser);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(cubit.state.reportError, 'XML roto');
      expect(cubit.state.view, NmapResultView.console);
      await cubit.close();
    });

    test('uses a generic message for a report parser failure', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: Future.value('<broken>')),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportFailed(GenericError());
      final cubit = _cubit(service: service, reportParser: parser);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();
      await _flush();

      expect(
        cubit.state.reportError,
        'No se pudo leer el reporte del escaneo.',
      );
      await cubit.close();
    });

    test('drops the report when the cubit is closed while waiting', () async {
      final handle = FakeProcessHandle();
      final completer = Completer<String?>();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: completer.future),
        );
      final cubit = _cubit(service: service);
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();

      await cubit.close();
      completer.complete('<nmaprun/>');
      await _flush();

      expect(cubit.isClosed, isTrue);
    });

    test('drops the report when the user edits before it is parsed', () async {
      final handle = FakeProcessHandle();
      final completer = Completer<String?>();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(
          fakeSession(handle, reportXml: completer.future),
        );
      final parser = FakeNmapReportParser()
        ..output = const ParseNmapReportSuccess(_sampleReport);
      final history = FakeNmapHistoryService();
      final cubit = _cubit(
        service: service,
        reportParser: parser,
        historyService: history,
      );
      await _ready(cubit);
      await cubit.start();
      await handle.finish(0);
      await _flush();

      cubit.edit();
      completer.complete('<nmaprun/>');
      await _flush();
      await _flush();

      expect(cubit.state.phase, NmapPhase.configuring);
      expect(cubit.state.report, isNull);
      expect(parser.calls, 1);
      expect(history.saveCalls, 1);
      expect(history.lastRecord?.report, same(_sampleReport));
      await cubit.close();
    });
  });

  group('NmapCubit elapsed timer', () {
    test('refreshes the elapsed duration and stops when finished', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(
        service: service,
        elapsedTick: const Duration(milliseconds: 5),
      );
      await _ready(cubit);
      await cubit.start();

      await Future<void>.delayed(const Duration(milliseconds: 25));
      expect(cubit.state.elapsed, isNotNull);
      expect(cubit.state.elapsed, greaterThan(const Duration(milliseconds: 5)));

      await handle.finish(0);
      await _flush();
      final finalElapsed = cubit.state.elapsed;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cubit.state.elapsed, finalElapsed);
      await cubit.close();
    });

    test('stops the timer when the scan is cancelled', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(
        service: service,
        elapsedTick: const Duration(milliseconds: 5),
      );
      await _ready(cubit);
      await cubit.start();
      await Future<void>.delayed(const Duration(milliseconds: 15));

      cubit.stop();
      final stoppedElapsed = cubit.state.elapsed;
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(cubit.state.elapsed, stoppedElapsed);
      await cubit.close();
    });
  });

  group('NmapCubit inactivity watchdog', () {
    test('interrupts a silent scan and finishes as timed out', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final history = FakeNmapHistoryService();
      final cubit = _cubit(service: service, historyService: history);
      await _ready(cubit);
      cubit.updateConfig(
        const NmapScanConfig(
          targets: '192.168.1.1',
          inactivityTimeout: Duration(milliseconds: 40),
        ),
      );
      await cubit.start();
      expect(cubit.state.phase, NmapPhase.running);

      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(handle.interruptCalls, 1);
      expect(cubit.state.phase, NmapPhase.running);

      await handle.finish(130);
      await _flush();
      await _flush();

      expect(cubit.state.phase, NmapPhase.finished);
      expect(cubit.state.outcome, NmapRunOutcome.timedOut);
      expect(cubit.state.exitCode, 130);
      expect(cubit.state.report, isNull);
      expect(cubit.state.reportLoading, isFalse);
      expect(
        cubit.state.lines.last.text,
        contains('Se conserva el reporte parcial.'),
      );
      expect(history.lastRecord?.outcome, NmapScanOutcome.timedOut);
      await cubit.close();
    });

    test('keeps the scan alive while lines keep arriving', () async {
      final handle = FakeProcessHandle();
      final service = FakeNmapService()
        ..startOutput = StartNmapScanSuccess(fakeSession(handle));
      final cubit = _cubit(service: service);
      await _ready(cubit);
      cubit.updateConfig(
        const NmapScanConfig(
          targets: '192.168.1.1',
          inactivityTimeout: Duration(milliseconds: 40),
        ),
      );
      await cubit.start();

      final ticker = Timer.periodic(
        const Duration(milliseconds: 15),
        (_) => handle.emitStdout('tick'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      ticker.cancel();
      await _flush();

      expect(handle.interruptCalls, 0);

      await handle.finish(0);
      await _flush();

      expect(cubit.state.phase, NmapPhase.finished);
      expect(cubit.state.outcome, NmapRunOutcome.completed);
      await cubit.close();
    });
  });
}

const NmapScanReport _sampleReport = NmapScanReport(
  hosts: [
    NmapHost(
      address: '10.0.0.1',
      status: NmapHostStatus.up,
      hostnames: ['router.local'],
      ports: [
        NmapPort(port: 80, protocol: 'tcp', state: 'open', service: 'http'),
      ],
    ),
    NmapHost(address: '10.0.0.2', status: NmapHostStatus.up),
  ],
);
