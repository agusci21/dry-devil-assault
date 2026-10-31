import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/parameters_step.dart';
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
    wrapView(BettercapParametersStep(cubit: harness.cubit)),
  );
  await tester.pump();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey<String>(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  group('BettercapParametersStep', () {
    testWidgets('sin técnicas pide seleccionar una', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      expect(
        find.textContaining('Selecciona al menos una técnica'),
        findsOneWidget,
      );
      expect(find.text('ARP spoof'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra una sección por técnica seleccionada', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      for (final technique in BettercapTechnique.values) {
        harness.cubit.toggleTechnique(technique);
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await _pump(tester, harness);

      for (final label in [
        'ARP spoof',
        'Sniff',
        'DNS spoof',
        'Proxy HTTP',
        'Proxy HTTPS',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        find.byKey(const ValueKey<String>('bettercap-parameters-advanced')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('los toggles y presets actualizan el borrador', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      for (final technique in [
        BettercapTechnique.arpSpoof,
        BettercapTechnique.netSniff,
        BettercapTechnique.dnsSpoof,
        BettercapTechnique.httpProxy,
      ]) {
        harness.cubit.toggleTechnique(technique);
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await _pump(tester, harness);

      await _tapKey(tester, 'bettercap-arp-fullduplex');
      expect(harness.cubit.state.draft.arp.fullDuplex, isFalse);

      await _tapKey(tester, 'bettercap-sniff-filter-1');
      expect(harness.cubit.state.draft.sniff.filter, 'tcp');

      await _tapKey(tester, 'bettercap-dns-domain-wpad.lab');
      expect(harness.cubit.state.draft.dns.domains, ['lab.test', 'wpad.lab']);

      await _tapKey(tester, 'bettercap-dns-address-gateway');
      expect(harness.cubit.state.draft.dns.addressMode, AddressMode.gateway);

      await _tapKey(tester, 'bettercap-http-port-8082');
      expect(harness.cubit.state.draft.http.port, 8082);

      await tester.ensureVisible(find.text('Opciones avanzadas'));
      await tester.tap(find.text('Opciones avanzadas'));
      await tester.pump();

      await _tapKey(tester, 'bettercap-arp-interval-2000');
      expect(harness.cubit.state.draft.arp.intervalMs, 2000);

      await _tapKey(tester, 'bettercap-dns-ttl-64');
      expect(harness.cubit.state.draft.dns.ttl, 64);

      await _tapKey(tester, 'bettercap-http-sslstrip');
      expect(harness.cubit.state.draft.http.sslstrip, isTrue);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
    testWidgets('cubre toggles, presets y opciones avanzadas', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      for (final technique in BettercapTechnique.values) {
        harness.cubit.toggleTechnique(technique);
      }
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await _pump(tester, harness);

      await _tapKey(tester, 'bettercap-arp-internal');
      expect(harness.cubit.state.draft.arp.internal, isTrue);

      await _tapKey(tester, 'bettercap-sniff-verbose');
      expect(harness.cubit.state.draft.sniff.verbose, isTrue);

      await _tapKey(tester, 'bettercap-sniff-local');
      expect(harness.cubit.state.draft.sniff.local, isTrue);

      await _tapKey(tester, 'bettercap-sniff-filter-none');
      expect(harness.cubit.state.draft.sniff.filter, isEmpty);

      await _tapKey(tester, 'bettercap-dns-all');
      expect(harness.cubit.state.draft.dns.all, isTrue);

      await _tapKey(tester, 'bettercap-http-redirect');
      expect(harness.cubit.state.draft.http.redirect, isTrue);

      await _tapKey(tester, 'bettercap-https-port-8084');
      expect(harness.cubit.state.draft.https.port, 8084);

      await _tapKey(tester, 'bettercap-https-redirect');
      expect(harness.cubit.state.draft.https.redirect, isTrue);

      await _tapKey(tester, 'bettercap-dns-domain-drydevil.lab');
      expect(harness.cubit.state.draft.dns.domains, [
        'lab.test',
        'drydevil.lab',
      ]);

      await _tapKey(tester, 'bettercap-dns-domain-lab.test');
      expect(harness.cubit.state.draft.dns.domains, ['drydevil.lab']);

      await tester.ensureVisible(find.text('Opciones avanzadas'));
      await tester.tap(find.text('Opciones avanzadas'));
      await tester.pump();

      await _tapKey(tester, 'bettercap-arp-interval-none');
      expect(harness.cubit.state.draft.arp.intervalMs, isNull);

      await _tapKey(tester, 'bettercap-sniff-savepcap');
      expect(harness.cubit.state.draft.sniff.savePcap, isTrue);

      await _tapKey(tester, 'bettercap-http-sslstrip');
      expect(harness.cubit.state.draft.http.sslstrip, isTrue);

      await _tapKey(tester, 'bettercap-https-sslstrip');
      expect(harness.cubit.state.draft.https.sslstrip, isTrue);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
