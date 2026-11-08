import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/nmap/components/nmap_history_panel/cubit/nmap_history_cubit.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/shell/components/history_panel/history_panel.dart';

import '../../test_helpers.dart';
import '../handshake/handshake_test_helpers.dart';
import '../nmap/nmap_test_helpers.dart';

Widget history(HistoryFeature feature, {ValueChanged<bool>? onDetail}) => wrap(
  SizedBox(
    height: 600,
    child: HistoryPanel(initialFeature: feature, onDetailChanged: onDetail),
  ),
);

void main() {
  setUp(() {
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    final nmapService = FakeNmapHistoryService()
      ..historyOutput = const GetNmapHistorySuccess([]);
    final handshakeService = FakeHandshakeHistoryService()
      ..loadOutput = GetHandshakeHistorySuccess([
        HandshakeRecord(
          id: '1',
          interfaceName: 'wlan1',
          outcome: HandshakeOutcome.completed,
          passive: true,
          startedAt: DateTime.utc(2026, 1, 1),
          finishedAt: DateTime.utc(2026, 1, 1, 0, 1),
          duration: const Duration(minutes: 1),
          targetSsid: 'MiRed',
          hashCount: 1,
          eapolCount: 1,
          networks: const [
            HandshakeNetwork(
              bssid: 'aa:bb:cc:dd:ee:ff',
              ssid: 'MiRed',
              eapolCount: 1,
              pmkidCount: 0,
            ),
          ],
        ),
      ]);
    injector.registerFactory<NmapHistoryCubit>(
      () => NmapHistoryCubit(service: nmapService),
    );
    injector.registerFactory<HandshakeHistoryCubit>(
      () => HandshakeHistoryCubit(service: handshakeService),
    );
  });

  tearDown(IoCManager.reset);

  testWidgets('selector switches between both implemented histories', (
    tester,
  ) async {
    await tester.pumpWidget(history(HistoryFeature.networkScans));
    await tester.pumpAndSettle();
    expect(find.text('Escaneos'), findsOneWidget);
    expect(find.text('Handshakes'), findsOneWidget);
    expect(find.text('Sin escaneos guardados.'), findsOneWidget);

    await tester.tap(find.text('Handshakes'));
    await tester.pumpAndSettle();
    expect(find.text('1 captura'), findsOneWidget);
    expect(find.text('MiRed'), findsOneWidget);

    await tester.tap(find.text('Escaneos'));
    await tester.pumpAndSettle();
    expect(find.text('Sin escaneos guardados.'), findsOneWidget);
  });

  testWidgets('initial feature changes are applied on rebuild', (tester) async {
    var detail = false;
    await tester.pumpWidget(
      history(HistoryFeature.networkScans, onDetail: (open) => detail = open),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin escaneos guardados.'), findsOneWidget);

    await tester.pumpWidget(
      history(HistoryFeature.handshakes, onDetail: (open) => detail = open),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 captura'), findsOneWidget);
    expect(detail, isFalse);
    expect(
      IoCManager.get<HandshakeHistoryCubit>(),
      isA<HandshakeHistoryCubit>(),
    );
  });
}
