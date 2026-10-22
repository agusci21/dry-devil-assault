import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_result_screen.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_layout.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

import '../../../test_helpers.dart';
import '../nmap_fixtures.dart';

Widget _wrap(Widget child, {Size size = const Size(480, 320)}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Padding(
          padding: const EdgeInsets.all(DdSpacing.sm),
          child: child,
        ),
      ),
    ),
  );
}

Widget _screen({
  NmapScanReport? report,
  NmapResultPane pane = NmapResultPane.list,
  NmapResultPane? externalPane,
  ValueChanged<NmapResultPane>? onPaneChanged,
  bool showTopBar = true,
  bool saved = true,
  String? warning,
  VoidCallback? onBack,
  ValueChanged<NmapHost>? onRescanHost,
  ValueChanged<NmapScanConfig>? onRunSuggestion,
}) {
  return NmapResultScreen(
    report: report ?? sampleScanReport(),
    title: '10.0.0.0/24',
    subtitle: 'Completado · 5s',
    saved: saved,
    warning: warning,
    initialPane: pane,
    pane: externalPane,
    onPaneChanged: onPaneChanged,
    showTopBar: showTopBar,
    onBack: onBack ?? () {},
    onRescanHost: onRescanHost,
    onRunSuggestion: onRunSuggestion,
  );
}

Future<void> _tapTopologyNode(WidgetTester tester) async {
  final map = find.byKey(const ValueKey('nmap-topology-map'));
  final size = tester.getSize(map);
  final topLeft = tester.getTopLeft(map);
  final layout = NmapTopologyLayout.create(
    size: size,
    ringIndices: const [1, 2],
  );
  await tester.tapAt(topLeft + layout.positions.last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the compact list, details and topology', (tester) async {
    setViewport(tester, const Size(480, 320));
    var backCalls = 0;

    await tester.pumpWidget(_wrap(_screen(onBack: () => backCalls++)));
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.0/24'), findsOneWidget);
    expect(find.textContaining('2 hosts'), findsOneWidget);
    expect(find.textContaining('1 puertos abiertos'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
    expect(find.text('router.local'), findsOneWidget);
    expect(find.text('10.0.0.2'), findsOneWidget);

    await tester.tap(find.text('10.0.0.1'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen'), findsOneWidget);
    expect(find.text('Puertos (2)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('10.0.0.2'), findsWidgets);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('10.0.0.1'), findsWidgets);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 hosts'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.hub_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Tú'), findsOneWidget);

    await _tapTopologyNode(tester);

    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();
    expect(find.text('router.local'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(backCalls, 1);
  });

  testWidgets('opens a host from the topology compass', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(_wrap(_screen(pane: NmapResultPane.topology)));
    await tester.pumpAndSettle();

    expect(find.text('Tú'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.east));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.center_focus_strong));
    await tester.pumpAndSettle();
    expect(find.text('Resumen'), findsOneWidget);
  });

  testWidgets('shows a warning and the single-host subtitle', (tester) async {
    setViewport(tester, const Size(480, 320));
    final single = NmapScanReport(hosts: [sampleScanReport().hosts.first]);

    await tester.pumpWidget(
      _wrap(
        _screen(
          report: single,
          saved: false,
          warning: 'No se pudo guardar el escaneo.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('1 host'), findsOneWidget);
    expect(find.text('No se pudo guardar el escaneo.'), findsOneWidget);
    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsNothing);
  });

  testWidgets('shows an empty report', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      _wrap(_screen(report: NmapScanReport(hosts: const []), saved: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sin hosts detectados.'), findsOneWidget);
    expect(find.textContaining('0 hosts'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsNothing);
  });

  testWidgets('shows list and details side by side on a wide screen', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));

    await tester.pumpWidget(_wrap(_screen(), size: const Size(1024, 768)));
    await tester.pumpAndSettle();

    expect(find.text('router.local'), findsWidgets);
    expect(find.text('Resumen'), findsOneWidget);
    expect(find.text('Puertos (2)'), findsOneWidget);

    await tester.tap(find.text('10.0.0.2'));
    await tester.pumpAndSettle();
    expect(find.text('10.0.0.2'), findsWidgets);

    await tester.tap(find.byIcon(Icons.hub_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Tú'), findsOneWidget);
    expect(find.text('Resumen'), findsOneWidget);

    await _tapTopologyNode(tester);

    await tester.tap(find.byIcon(Icons.view_list));
    await tester.pumpAndSettle();
    expect(find.text('router.local'), findsWidgets);
  });

  testWidgets('supports an externally controlled pane and no top bar', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final changes = <NmapResultPane>[];

    await tester.pumpWidget(
      _wrap(
        _screen(
          showTopBar: false,
          externalPane: NmapResultPane.list,
          onPaneChanged: changes.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.0/24'), findsNothing);
    expect(find.byIcon(Icons.view_list), findsNothing);

    await tester.tap(find.text('router.local'));
    await tester.pumpAndSettle();
    expect(find.text('Resumen'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        _screen(
          showTopBar: false,
          externalPane: NmapResultPane.topology,
          onPaneChanged: changes.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tú'), findsOneWidget);
    expect(find.text('Resumen'), findsNothing);
  });

  testWidgets('reports pane changes when controlled externally', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final changes = <NmapResultPane>[];

    await tester.pumpWidget(
      _wrap(
        _screen(externalPane: NmapResultPane.list, onPaneChanged: changes.add),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.hub_outlined));
    await tester.pumpAndSettle();

    expect(changes, [NmapResultPane.topology]);
  });

  testWidgets('forwards host scan actions from the compact detail', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    NmapHost? rescanned;
    NmapScanConfig? suggested;

    await tester.pumpWidget(
      _wrap(
        _screen(
          onRescanHost: (host) => rescanned = host,
          onRunSuggestion: (config) => suggested = config,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('router.local'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repetir escaneo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Escanear este host de nuevo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escanear este host de nuevo'));
    await tester.pumpAndSettle();

    expect(rescanned?.address, '10.0.0.1');

    await tester.ensureVisible(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vulnerabilidades'));
    await tester.pumpAndSettle();

    expect(suggested?.targets, '10.0.0.1');
    expect(suggested?.scriptCategories, {NmapScriptCategory.vuln});
  });

  testWidgets('clamps the selection when the report shrinks', (tester) async {
    setViewport(tester, const Size(480, 320));
    var report = sampleScanReport();

    await tester.pumpWidget(_wrap(_screen(report: report)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('10.0.0.2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    report = NmapScanReport(hosts: [sampleScanReport().hosts.first]);
    await tester.pumpWidget(_wrap(_screen(report: report)));
    await tester.pumpAndSettle();

    expect(find.textContaining('1 host'), findsOneWidget);
    expect(find.text('10.0.0.2'), findsNothing);
  });
}
