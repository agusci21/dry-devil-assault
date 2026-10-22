import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/nmap_history_panel.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';

import '../../../test_helpers.dart';
import '../nmap_fixtures.dart';
import '../nmap_test_helpers.dart';

Widget _wrap(NmapHistoryCubit cubit) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: SizedBox(
        width: 480,
        height: 320,
        child: Padding(
          padding: const EdgeInsets.all(DdSpacing.sm),
          child: NmapHistoryPanel(cubit: cubit, ownsCubit: false),
        ),
      ),
    ),
  );
}

NmapHistoryCubit _cubit(FakeNmapHistoryService service) =>
    NmapHistoryCubit(service: service);

void main() {
  testWidgets('shows saved scans and opens a record', (tester) async {
    setViewport(tester, const Size(480, 320));
    final record = sampleScanRecord();
    final service = FakeNmapHistoryService()
      ..historyOutput = GetNmapHistorySuccess([record]);
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('1 escaneo'), findsOneWidget);
    expect(find.text('10.0.0.0/24'), findsOneWidget);
    expect(
      find.textContaining('2 hosts · 1 abiertos · Completado'),
      findsOneWidget,
    );
    expect(find.text(record.command), findsOneWidget);

    await tester.tap(find.text('10.0.0.0/24'));
    await tester.pumpAndSettle();

    expect(find.text('router.local'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
    expect(find.textContaining(record.command), findsOneWidget);
    expect(find.textContaining('Completado'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('1 escaneo'), findsOneWidget);
  });

  testWidgets('renders spacing between multiple records', (tester) async {
    setViewport(tester, const Size(480, 320));
    final first = sampleScanRecord();
    final second = NmapScanRecord(
      id: 'second',
      command: 'nmap 10.0.0.2',
      targets: const ['10.0.0.2'],
      outcome: NmapScanOutcome.failed,
      startedAt: DateTime.utc(2026, 1, 1),
      finishedAt: DateTime.utc(2026, 1, 1, 0, 0, 1),
      duration: const Duration(seconds: 1),
      savedAt: DateTime.utc(2026, 1, 1, 0, 0, 2),
    );
    final service = FakeNmapHistoryService()
      ..historyOutput = GetNmapHistorySuccess([first, second]);
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('2 escaneos'), findsOneWidget);
    expect(find.text('10.0.0.0/24'), findsOneWidget);
    expect(find.text('10.0.0.2'), findsOneWidget);
  });

  testWidgets('shows an empty history', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeNmapHistoryService()
      ..historyOutput = const GetNmapHistorySuccess([]);
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('0 escaneos'), findsOneWidget);
    expect(find.text('Sin escaneos guardados.'), findsOneWidget);
  });

  testWidgets('shows a loading state', (tester) async {
    setViewport(tester, const Size(480, 320));
    final completer = Completer<GetNmapHistoryOutput>();
    final service = FakeNmapHistoryService()..historyCompleter = completer;
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();

    expect(find.text('Cargando historial…'), findsOneWidget);

    completer.complete(const GetNmapHistorySuccess([]));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Sin escaneos guardados.'), findsOneWidget);
  });

  testWidgets('retries after a failure', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeNmapHistoryService()
      ..historyOutput = const GetNmapHistoryFailed(
        CouldNotExecute('history_failed'),
      );
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('No se pudo cargar el historial.'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(service.loadCalls, 2);
  });

  testWidgets('refreshes the list with the refresh button', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeNmapHistoryService()
      ..historyOutput = const GetNmapHistorySuccess([]);
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(service.loadCalls, 1);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(service.loadCalls, 2);
  });

  testWidgets('shows details for a record without report', (tester) async {
    setViewport(tester, const Size(480, 320));
    final record = NmapScanRecord(
      id: 'cancelled',
      command: 'nmap 10.0.0.1',
      targets: const ['10.0.0.1'],
      outcome: NmapScanOutcome.cancelled,
      startedAt: DateTime.utc(2026),
      finishedAt: DateTime.utc(2026, 1, 1, 0, 0, 1),
      duration: const Duration(seconds: 1),
      savedAt: DateTime.utc(2026, 1, 1, 0, 0, 2),
    );
    final service = FakeNmapHistoryService()
      ..historyOutput = GetNmapHistorySuccess([record]);
    final cubit = _cubit(service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.text('10.0.0.1'));
    await tester.pumpAndSettle();
    expect(find.text('Sin hosts detectados.'), findsOneWidget);
    expect(find.textContaining('Detenido'), findsOneWidget);
    expect(find.textContaining('nmap 10.0.0.1'), findsOneWidget);
  });
}
