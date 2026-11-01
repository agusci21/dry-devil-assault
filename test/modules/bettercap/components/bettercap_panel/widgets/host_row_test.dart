import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_row.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

import '../views/bettercap_views_test_helpers.dart';

ValueKey<String> _rowKey(String mac) =>
    ValueKey<String>('bettercap-host-row-$mac');

void main() {
  group('HostRow', () {
    testWidgets('con nombre muestra el nombre como título y la IP debajo', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '10.0.0.2',
        hostname: 'nas.local',
        vendor: 'Synology',
      );

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.text('nas.local'), findsOneWidget);
      expect(find.text('10.0.0.2'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:01'), findsNothing);
      expect(find.text('Synology'), findsNothing);
      expect(find.byKey(_rowKey('aa:bb:cc:dd:ee:01')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin nombre usa la IP como título', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:02', ipv4: '10.0.0.3');

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.text('10.0.0.3'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:02'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('usa el alias cuando no hay hostname', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:05',
        ipv4: '10.0.0.5',
        alias: 'impresora',
      );

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.text('impresora'), findsOneWidget);
      expect(find.text('10.0.0.5'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:05'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin IPv4 mantiene el nombre y marca el subtítulo', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:04',
        ipv6: 'fe80::4',
        hostname: 'solo-v6',
      );

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.text('solo-v6'), findsOneWidget);
      expect(find.text('Sin IPv4'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:04'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin nombre ni IPv4 muestra el marcador', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:06');

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.text('Sin IPv4'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:06'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con onTap muestra el checkbox y alterna al seleccionar', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:07',
        ipv4: '10.0.0.7',
        hostname: 'nas',
      );
      var taps = 0;

      await tester.pumpWidget(
        wrapView(HostRow(host: host, onTap: () => taps++)),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsNothing);

      await tester.tap(find.byKey(_rowKey('aa:bb:cc:dd:ee:07')));
      expect(taps, 1);

      await tester.pumpWidget(
        wrapView(HostRow(host: host, selected: true, onTap: () => taps++)),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_box), findsOneWidget);
      expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin onTap no muestra checkbox', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:08',
        ipv4: '10.0.0.8',
        hostname: 'solo-lectura',
      );

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
      expect(find.byIcon(Icons.check_box), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin IPv4 no es seleccionable aunque exista lista', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:09', hostname: 'solo-v6');

      await tester.pumpWidget(wrapView(const HostRow(host: host)));
      await tester.pump();

      expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
      expect(find.byIcon(Icons.check_box), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la fila respeta la altura mínima táctil de 48', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:0a', ipv4: '10.0.0.10');

      await tester.pumpWidget(wrapView(HostRow(host: host, onTap: () {})));
      await tester.pump();

      final size = tester.getSize(find.byKey(_rowKey('aa:bb:cc:dd:ee:0a')));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('separa el indicador 16 px del borde derecho de la fila', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:0c', ipv4: '10.0.0.12');

      await tester.pumpWidget(wrapView(HostRow(host: host, onTap: () {})));
      await tester.pump();

      final row = tester.getRect(find.byKey(_rowKey('aa:bb:cc:dd:ee:0c')));
      final icon = tester.getRect(find.byIcon(Icons.check_box_outline_blank));

      // 4 px del padding del contenedor + 16 px del nuevo padding del icono.
      expect(
        row.right - icon.right,
        closeTo(DdSpacing.md + DdSpacing.xs, 0.01),
      );
      expect(row.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('expone semántica de botón y estado de selección', (
      tester,
    ) async {
      setLcdViewport(tester);
      final handle = tester.ensureSemantics();
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:0b',
        ipv4: '10.0.0.11',
        hostname: 'nas',
      );

      await tester.pumpWidget(
        wrapView(const HostRow(host: host, onTap: _noop)),
      );
      await tester.pump();

      final unselected = tester.getSemantics(
        find.byKey(_rowKey('aa:bb:cc:dd:ee:0b')),
      );
      expect(unselected.label, contains('no seleccionado'));
      expect(
        unselected,
        isSemantics(isButton: true, hasSelectedState: true, isSelected: false),
      );

      await tester.pumpWidget(
        wrapView(const HostRow(host: host, selected: true, onTap: _noop)),
      );
      await tester.pump();

      final selected = tester.getSemantics(
        find.byKey(_rowKey('aa:bb:cc:dd:ee:0b')),
      );
      expect(selected.label, contains('seleccionado'));
      expect(
        selected,
        isSemantics(isButton: true, hasSelectedState: true, isSelected: true),
      );
      handle.dispose();
      expect(tester.takeException(), isNull);
    });
  });
}

void _noop() {}
