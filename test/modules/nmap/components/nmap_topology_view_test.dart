import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_layout.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_view.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

import '../../../test_helpers.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: SizedBox(
        width: 480,
        height: 320,
        child: Padding(
          padding: const EdgeInsets.all(DdSpacing.sm),
          child: child,
        ),
      ),
    ),
  );
}

NmapScanReport _report() {
  return NmapScanReport(
    hosts: [
      for (var index = 1; index <= 5; index++)
        NmapHost(
          address: '10.0.0.$index',
          status: NmapHostStatus.up,
          hostnames: index == 1 ? const ['router.local'] : const [],
        ),
    ],
  );
}

void main() {
  testWidgets('renders the topology and navigates with the compass', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final report = _report();
    var selected = 0;
    int? opened;
    var selectCalls = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _wrap(
          NmapTopologyView(
            report: report,
            selectedIndex: selected,
            onSelect: (index) {
              selectCalls++;
              setState(() => selected = index);
            },
            onOpen: (index) => opened = index,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.1 · router.local'), findsOneWidget);
    expect(find.text('Tú'), findsOneWidget);
    expect(find.byIcon(Icons.west), findsOneWidget);
    expect(find.byIcon(Icons.north), findsOneWidget);
    expect(find.byIcon(Icons.south), findsOneWidget);
    expect(find.byIcon(Icons.east), findsOneWidget);
    expect(find.byIcon(Icons.center_focus_strong), findsOneWidget);

    final map = find.byKey(const ValueKey('nmap-topology-map'));
    final mapSize = tester.getSize(map);
    final mapTopLeft = tester.getTopLeft(map);
    final layout = NmapTopologyLayout.create(
      size: mapSize,
      ringIndices: List<int>.filled(report.visibleHosts.length, 2),
    );
    await tester.tapAt(mapTopLeft + layout.positions[2]);
    await tester.pump();
    expect(selected, 2);

    final before = selectCalls;
    await tester.tap(find.byIcon(Icons.east));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.west));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.north));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.south));
    await tester.pump();
    expect(selectCalls, greaterThan(before));

    await tester.tap(find.byIcon(Icons.center_focus_strong));
    await tester.pump();
    expect(opened, selected);
  });

  testWidgets('shows down and unknown hosts and an empty report', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final report = NmapScanReport(
      hosts: [
        const NmapHost(address: '10.0.0.1', status: NmapHostStatus.down),
        const NmapHost(address: '10.0.0.2', status: NmapHostStatus.unknown),
      ],
    );
    var selected = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _wrap(
          NmapTopologyView(
            report: report,
            selectedIndex: selected,
            onSelect: (index) => setState(() => selected = index),
            onOpen: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('10.0.0.1'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        NmapTopologyView(
          report: const NmapScanReport(hosts: []),
          selectedIndex: 0,
          onSelect: (_) {},
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin hosts detectados.'), findsOneWidget);
    expect(find.byIcon(Icons.west), findsNothing);
  });

  testWidgets('uses traceroute length to choose rings', (tester) async {
    setViewport(tester, const Size(480, 320));
    final report = NmapScanReport(
      hosts: const [
        NmapHost(
          address: '10.0.0.1',
          status: NmapHostStatus.up,
          trace: [NmapHop(ttl: 1, address: '10.0.0.254')],
        ),
        NmapHost(
          address: '10.0.0.2',
          status: NmapHostStatus.up,
          trace: [
            NmapHop(ttl: 1, address: '10.0.0.254'),
            NmapHop(ttl: 2, address: '10.0.0.2'),
          ],
        ),
        NmapHost(
          address: '10.0.0.3',
          status: NmapHostStatus.up,
          trace: [
            NmapHop(ttl: 1, address: '10.0.0.254'),
            NmapHop(ttl: 2, address: '10.0.0.1'),
            NmapHop(ttl: 3, address: '10.0.0.3'),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      _wrap(
        NmapTopologyView(
          report: report,
          selectedIndex: 0,
          onSelect: (_) {},
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.1'), findsOneWidget);
  });

  testWidgets('clamps an out-of-range selected index', (tester) async {
    setViewport(tester, const Size(480, 320));
    await tester.pumpWidget(
      _wrap(
        NmapTopologyView(
          report: _report(),
          selectedIndex: 99,
          onSelect: (_) {},
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.5'), findsOneWidget);
  });
}
