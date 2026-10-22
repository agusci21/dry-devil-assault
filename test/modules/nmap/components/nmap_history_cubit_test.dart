import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_state.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';

import '../nmap_fixtures.dart';
import '../nmap_test_helpers.dart';

void main() {
  test('starts in the initial state', () {
    final cubit = NmapHistoryCubit(service: FakeNmapHistoryService());
    expect(cubit.state, isA<NmapHistoryInitial>());
    expect(cubit.state, const NmapHistoryInitial());
    expect(cubit.state.props, isEmpty);
    cubit.close();
  });

  test('loads records', () async {
    final records = [sampleScanRecord()];
    final service = FakeNmapHistoryService()
      ..historyOutput = GetNmapHistorySuccess(records);
    final cubit = NmapHistoryCubit(service: service);

    await cubit.load();

    expect(service.loadCalls, 1);
    expect(cubit.state, isA<NmapHistoryLoaded>());
    expect((cubit.state as NmapHistoryLoaded).records, records);
    expect(cubit.state.props, [records]);
    await cubit.close();
  });

  test('maps a failure', () async {
    final service = FakeNmapHistoryService()
      ..historyOutput = const GetNmapHistoryFailed(
        CouldNotExecute('history_failed'),
      );
    final cubit = NmapHistoryCubit(service: service);

    await cubit.load();

    expect(cubit.state, isA<NmapHistoryFailed>());
    expect((cubit.state as NmapHistoryFailed).error.code, 'history_failed');
    expect(cubit.state.props, isNotEmpty);
    await cubit.close();
  });

  test('ignores a load while another one is pending', () async {
    final completer = Completer<GetNmapHistoryOutput>();
    final service = FakeNmapHistoryService()..historyCompleter = completer;
    final cubit = NmapHistoryCubit(service: service);

    final first = cubit.load();
    expect(cubit.state, isA<NmapHistoryLoading>());
    await cubit.load();
    expect(service.loadCalls, 1);

    completer.complete(const GetNmapHistorySuccess([]));
    await first;
    expect(cubit.state, isA<NmapHistoryLoaded>());
    await cubit.close();
  });

  test('does not emit after being closed while loading', () async {
    final completer = Completer<GetNmapHistoryOutput>();
    final service = FakeNmapHistoryService()..historyCompleter = completer;
    final cubit = NmapHistoryCubit(service: service);
    final future = cubit.load();

    final closeFuture = cubit.close();
    completer.complete(const GetNmapHistorySuccess([]));
    await future;
    await closeFuture;

    expect(cubit.isClosed, isTrue);
  });
}
