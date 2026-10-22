import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

import '../nmap_test_helpers.dart';

const NmapScanReport _report = NmapScanReport(
  hosts: [
    NmapHost(address: '10.0.0.1', status: NmapHostStatus.up),
    NmapHost(address: '10.0.0.2', status: NmapHostStatus.up),
  ],
);

void main() {
  test('initial state is empty and cannot execute', () {
    const state = NmapState.initial();

    expect(state.step, NmapStep.target);
    expect(state.phase, NmapPhase.configuring);
    expect(state.outcome, NmapRunOutcome.none);
    expect(state.view, NmapResultView.console);
    expect(state.elapsed, isNull);
    expect(state.report, isNull);
    expect(state.reportError, isNull);
    expect(state.reportLoading, isFalse);
    expect(state.reportHosts, isEmpty);
    expect(state.canShowResults, isFalse);
    expect(state.historySaved, isFalse);
    expect(state.historyError, isNull);
    expect(state.hasPrevious, isFalse);
    expect(state.canGoNext, isFalse);
    expect(state.canExecute, isFalse);
    expect(state, const NmapState.initial());
    expect(state.hashCode, const NmapState.initial().hashCode);
  });

  test('copyWith updates and clears every optional field', () {
    final startedAt = DateTime.utc(2023, 11, 14);
    final finishedAt = DateTime.utc(2023, 11, 15);
    final state = const NmapState.initial().copyWith(
      config: const NmapScanConfig(targets: '10.0.0.1'),
      step: NmapStep.confirm,
      isRoot: true,
      privilegeKnown: true,
      command: fakeCommand(),
      validationError: 'invalid',
      phase: NmapPhase.finished,
      outcome: NmapRunOutcome.completed,
      lines: const [NmapConsoleLine('done')],
      exitCode: 0,
      startedAt: startedAt,
      finishedAt: finishedAt,
      truncated: true,
      elapsed: const Duration(seconds: 2),
      report: _report,
      reportError: 'report error',
      reportLoading: true,
      view: NmapResultView.results,
      resultPane: NmapResultPane.topology,
      selectedHostIndex: 1,
      hostDetailOpen: true,
      historySaved: true,
      historyError: 'history error',
    );

    expect(state.config.targets, '10.0.0.1');
    expect(state.step, NmapStep.confirm);
    expect(state.isRoot, isTrue);
    expect(state.privilegeKnown, isTrue);
    expect(state.command, isNotNull);
    expect(state.validationError, 'invalid');
    expect(state.phase, NmapPhase.finished);
    expect(state.outcome, NmapRunOutcome.completed);
    expect(state.lines.single.text, 'done');
    expect(state.exitCode, 0);
    expect(state.startedAt, startedAt);
    expect(state.finishedAt, finishedAt);
    expect(state.truncated, isTrue);
    expect(state.elapsed, const Duration(seconds: 2));
    expect(state.report, _report);
    expect(state.reportError, 'report error');
    expect(state.reportLoading, isTrue);
    expect(state.view, NmapResultView.results);
    expect(state.resultPane, NmapResultPane.topology);
    expect(state.reportHosts, _report.hosts);
    expect(state.selectedHostIndex, 1);
    expect(state.selectedHost?.address, '10.0.0.2');
    expect(state.selectedHostNumber, 2);
    expect(state.hostDetailOpen, isTrue);
    expect(state.canShowResults, isTrue);
    expect(state.historySaved, isTrue);
    expect(state.historyError, 'history error');
    expect(state.hasPrevious, isTrue);
    expect(state.canGoNext, isFalse);
    expect(state.canExecute, isFalse);

    final cleared = state.copyWith(
      command: null,
      validationError: null,
      exitCode: null,
      startedAt: null,
      finishedAt: null,
      elapsed: null,
      report: null,
      reportError: null,
      reportLoading: false,
      historySaved: false,
      historyError: null,
    );
    expect(cleared.command, isNull);
    expect(cleared.validationError, isNull);
    expect(cleared.exitCode, isNull);
    expect(cleared.startedAt, isNull);
    expect(cleared.finishedAt, isNull);
    expect(cleared.elapsed, isNull);
    expect(cleared.report, isNull);
    expect(cleared.reportError, isNull);
    expect(cleared.reportLoading, isFalse);
    expect(cleared.reportHosts, isEmpty);
    expect(cleared.canShowResults, isFalse);
    expect(cleared.historySaved, isFalse);
    expect(cleared.historyError, isNull);
    expect(cleared, isNot(state));
  });

  test('clamps the selected host and handles empty reports', () {
    final high = const NmapState.initial().copyWith(
      report: _report,
      selectedHostIndex: 9,
    );
    expect(high.selectedHost?.address, '10.0.0.2');
    expect(high.selectedHostNumber, 2);

    final negative = const NmapState.initial().copyWith(
      report: _report,
      selectedHostIndex: -2,
    );
    expect(negative.selectedHost?.address, '10.0.0.1');
    expect(negative.selectedHostNumber, 1);

    const empty = NmapState.initial();
    expect(empty.selectedHost, isNull);
    expect(empty.selectedHostNumber, 0);
  });

  test('copyWith without arguments keeps every value', () {
    final state = const NmapState.initial().copyWith(
      report: _report,
      view: NmapResultView.results,
    );
    expect(state.copyWith(), state);
  });

  test('canExecute requires the confirm step, privileges and a command', () {
    final state = const NmapState.initial().copyWith(
      step: NmapStep.confirm,
      command: fakeCommand(),
      privilegeKnown: true,
    );
    expect(state.canExecute, isTrue);

    expect(state.copyWith(step: NmapStep.target).canExecute, isFalse);
    expect(state.copyWith(privilegeKnown: false).canExecute, isFalse);
    expect(state.copyWith(command: null).canExecute, isFalse);
    expect(state.copyWith(phase: NmapPhase.running).canExecute, isFalse);
  });
}
