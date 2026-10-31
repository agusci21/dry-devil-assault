import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/engine_status_banner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('BettercapEngineStatusBanner', () {
    const labels = <BettercapEnginePhase, String>{
      BettercapEnginePhase.missing: 'Motor ausente',
      BettercapEnginePhase.orphan: 'Motor huérfano',
      BettercapEnginePhase.stopped: 'Motor detenido',
      BettercapEnginePhase.starting: 'Motor iniciando',
      BettercapEnginePhase.ready: 'Motor listo',
      BettercapEnginePhase.running: 'Motor en ejecución',
      BettercapEnginePhase.stopping: 'Motor deteniendo',
      BettercapEnginePhase.failed: 'Motor en error',
      BettercapEnginePhase.degraded: 'Motor degradado',
    };

    for (final entry in labels.entries) {
      testWidgets('muestra la etiqueta ${entry.value}', (tester) async {
        setLcdViewport(tester);

        await tester.pumpWidget(
          wrapView(
            BettercapEngineStatusBanner(
              phase: entry.key,
              version: '2.32.0',
              interfaceName: 'eth0',
            ),
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey<String>('bettercap-engine-status-banner')),
          findsOneWidget,
        );
        expect(find.text(entry.value), findsOneWidget);
        expect(find.text('bettercap 2.32.0'), findsOneWidget);
        expect(find.text('Interfaz eth0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('colorea el indicador según la fase', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          const BettercapEngineStatusBanner(phase: BettercapEnginePhase.ready),
        ),
      );
      await tester.pump();

      final ready = tester.widget<DdStatusIndicator>(
        find.byKey(const ValueKey<String>('bettercap-engine-status')),
      );
      expect(ready.label, 'Motor listo');
      expect(ready.color, AppColors.primary);

      await tester.pumpWidget(
        wrapView(
          const BettercapEngineStatusBanner(
            phase: BettercapEnginePhase.failed,
            detail: 'Bettercap no pudo iniciarse',
          ),
        ),
      );
      await tester.pump();

      final failed = tester.widget<DdStatusIndicator>(
        find.byKey(const ValueKey<String>('bettercap-engine-status')),
      );
      expect(failed.label, 'Motor en error');
      expect(failed.color, AppColors.danger);
      expect(find.text('Bettercap no pudo iniciarse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('omite versión e interfaz si no se conocen', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          const BettercapEngineStatusBanner(
            phase: BettercapEnginePhase.stopped,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-engine-version')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-engine-interface')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
