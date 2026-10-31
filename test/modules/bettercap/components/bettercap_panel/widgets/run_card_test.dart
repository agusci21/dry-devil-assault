import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/run_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import '../views/bettercap_views_test_helpers.dart';

BettercapRun _run({
  String id = '20261030-120000-abcd',
  String interfaceName = 'eth0',
  int durationSeconds = 300,
  BettercapStopReason reason = BettercapStopReason.manual,
  BettercapRunResult result = BettercapRunResult.stopped,
  String? exportPath,
  String? errorCode,
}) {
  final startedAt = DateTime(2026, 10, 30, 12);
  return BettercapRun(
    id: id,
    startedAt: startedAt,
    endedAt: startedAt.add(Duration(seconds: durationSeconds)),
    interfaceName: interfaceName,
    targets: const [
      BettercapRunTarget(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '192.168.1.20',
        hostname: 'host-20',
      ),
    ],
    techniques: const {
      BettercapTechnique.arpSpoof,
      BettercapTechnique.httpsProxy,
    },
    durationSeconds: durationSeconds,
    reason: reason,
    result: result,
    eventCounts: const {'endpoint.new': 3, 'net.sniff': 2},
    exportPath: exportPath,
    errorCode: errorCode,
  );
}

void main() {
  group('BettercapRunCard', () {
    testWidgets('muestra fecha, interfaz, duración, motivo y técnicas', (
      tester,
    ) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapRunCard(
            key: const ValueKey<String>('bettercap-run-test'),
            run: _run(exportPath: '/var/log/dry_devil/bettercap/run.jsonl'),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-run-test')),
        findsOneWidget,
      );
      expect(find.text('30/10/2026 12:00'), findsOneWidget);
      expect(find.text('eth0 · 05:00'), findsOneWidget);
      expect(find.text('Motivo: Manual · 1 objetivo'), findsOneWidget);
      expect(find.text('Técnicas: ARP spoof, Proxy HTTPS'), findsOneWidget);
      expect(find.text('Eventos: 5'), findsOneWidget);
      expect(find.text('Detenido'), findsOneWidget);
      expect(
        find.text('Exportado: /var/log/dry_devil/bettercap/run.jsonl'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('marca fallo y traduce el código de error', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapRunCard(
            run: _run(
              interfaceName: 'wlan0',
              durationSeconds: 65,
              reason: BettercapStopReason.engineLost,
              result: BettercapRunResult.failed,
              errorCode: 'bettercap_restore_failed',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Fallido'), findsOneWidget);
      expect(find.text('wlan0 · 01:05'), findsOneWidget);
      expect(find.text('Motivo: Motor perdido · 1 objetivo'), findsOneWidget);
      expect(
        find.text('No se pudo confirmar la restauración ARP'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-run-export')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('formatea duraciones de más de una hora', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(BettercapRunCard(run: _run(durationSeconds: 3661))),
      );
      await tester.pump();

      expect(find.text('eth0 · 1:01:01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('notifica el toque cuando hay callback', (tester) async {
      setLcdViewport(tester);
      var taps = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapRunCard(
            key: const ValueKey<String>('bettercap-run-tap'),
            run: _run(),
            onTap: () => taps++,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('bettercap-run-tap')));
      await tester.pump();

      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
