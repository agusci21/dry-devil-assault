import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/techniques_step.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/technique_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

const List<BettercapHost> _hosts = [
  BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '10.0.0.1'),
];

Future<void> _pump(WidgetTester tester, BettercapViewHarness harness) async {
  await tester.pumpWidget(
    wrapView(BettercapTechniquesStep(cubit: harness.cubit)),
  );
  await tester.pump();
}

TechniqueCard _card(WidgetTester tester, BettercapTechnique technique) {
  return tester.widget<TechniqueCard>(
    find.byKey(ValueKey<String>('bettercap-technique-${technique.id}')),
  );
}

void main() {
  group('BettercapTechniquesStep', () {
    testWidgets('muestra las cinco tarjetas sin selección', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      for (final technique in BettercapTechnique.values) {
        expect(
          find.byKey(ValueKey<String>('bettercap-technique-${technique.id}')),
          findsOneWidget,
        );
        expect(_card(tester, technique).selected, isFalse);
      }
      expect(find.text('0 técnicas seleccionadas'), findsOneWidget);
      expect(
        find.text('Setup implícito: net.recon on + net.probe on'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar una tarjeta alterna la técnica', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      final arpKey = find.byKey(
        const ValueKey<String>('bettercap-technique-arp.spoof'),
      );
      await tester.ensureVisible(arpKey);
      await tester.tap(arpKey);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpSpoof),
        isTrue,
      );
      expect(_card(tester, BettercapTechnique.arpSpoof).selected, isTrue);
      expect(find.text('1 técnicas seleccionadas'), findsOneWidget);
      expect(find.textContaining('Full duplex sí'), findsOneWidget);

      await tester.tap(arpKey);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(
        harness.cubit.state.draft.isSelected(BettercapTechnique.arpSpoof),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('el resumen refleja los parámetros del borrador', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      harness.cubit.toggleTechnique(BettercapTechnique.dnsSpoof);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await _pump(tester, harness);

      expect(
        find.textContaining('Dominios lab.test · TTL 1024'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('el resumen de sniff usa el filtro y el PCAP', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      harness.cubit.toggleTechnique(BettercapTechnique.netSniff);
      harness.cubit.updateDraft(
        harness.cubit.state.draft.copyWith(
          sniff: const NetSniffOptions(filter: 'tcp', savePcap: true),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await _pump(tester, harness);

      expect(find.textContaining('Filtro tcp · PCAP sí'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
