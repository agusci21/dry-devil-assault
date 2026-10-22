import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/handshake_history_panel.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';

import '../../../test_helpers.dart';
import '../handshake_test_helpers.dart';

HandshakeRecord record(
  String id,
  HandshakeOutcome outcome, {
  bool hashes = true,
}) {
  final finished = DateTime.utc(2026, 1, 2).add(Duration(hours: id.length));
  return HandshakeRecord(
    id: id,
    interfaceName: 'wlan1',
    outcome: outcome,
    passive: true,
    startedAt: finished.subtract(const Duration(minutes: 2)),
    finishedAt: finished,
    duration: const Duration(minutes: 2),
    targetBssid: 'aa:bb:cc:dd:ee:ff',
    targetSsid: 'MiRed',
    channel: 6,
    hashPath: hashes ? '/tmp/$id.hc22000' : null,
    hashCount: hashes ? 2 : 0,
    eapolCount: hashes ? 1 : 0,
    pmkidCount: hashes ? 1 : 0,
    accessPointCount: 1,
    clientCount: 2,
    networks: hashes
        ? const [
            HandshakeNetwork(
              bssid: 'aa:bb:cc:dd:ee:ff',
              ssid: 'MiRed',
              eapolCount: 1,
              pmkidCount: 1,
            ),
          ]
        : const [],
  );
}

Future<HandshakeHistoryCubit> historyCubit(
  FakeHandshakeHistoryService service,
) async {
  final cubit = HandshakeHistoryCubit(service: service);
  addTearDown(cubit.close);
  await cubit.load();
  return cubit;
}

void main() {
  testWidgets('lists captures, opens one and goes back', (tester) async {
    final service = FakeHandshakeHistoryService()
      ..loadOutput = GetHandshakeHistorySuccess([
        record('1', HandshakeOutcome.completed),
        record('2', HandshakeOutcome.failed, hashes: false),
        record('3', HandshakeOutcome.cancelled, hashes: false),
        record('4', HandshakeOutcome.none, hashes: false),
      ]);
    final cubit = await historyCubit(service);
    var detail = false;
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HandshakeHistoryPanel(
            cubit: cubit,
            ownsCubit: false,
            onDetailChanged: (open) => detail = open,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('4 capturas'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.textContaining('2 hashes'), findsOneWidget);
    expect(find.textContaining('pasivo'), findsWidgets);

    await tester.tap(find.text('MiRed').first);
    await tester.pump();
    expect(detail, isTrue);
    expect(find.text('Resultado de la captura'), findsOneWidget);
    expect(find.text('Redes capturadas'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    expect(detail, isFalse);
    expect(find.text('4 capturas'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();
    expect(service.loadCalls, 3);
  });

  testWidgets('shows empty and failure states', (tester) async {
    final service = FakeHandshakeHistoryService()
      ..loadOutput = const GetHandshakeHistorySuccess([]);
    final cubit = await historyCubit(service);
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HandshakeHistoryPanel(cubit: cubit, ownsCubit: false),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Sin capturas guardadas.'), findsOneWidget);

    service.loadOutput = const GetHandshakeHistoryFailed(GenericError());
    await cubit.load();
    await tester.pump();
    expect(find.text('No se pudieron cargar las capturas.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('opens a capture without hashes', (tester) async {
    final service = FakeHandshakeHistoryService()
      ..loadOutput = GetHandshakeHistorySuccess([
        record('1', HandshakeOutcome.completed, hashes: false),
      ]);
    final cubit = await historyCubit(service);
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HandshakeHistoryPanel(cubit: cubit, ownsCubit: false),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('MiRed').first);
    await tester.pump();
    expect(find.text('Sin hashes capturados'), findsOneWidget);
  });
}
