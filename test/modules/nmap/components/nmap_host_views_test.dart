import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_host_detail_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_host_list_view.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_os_badge.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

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

NmapPort _port(
  int port, {
  String state = 'open',
  String service = 'http',
  String? product,
  String? version,
  String? extraInfo,
  String? reason,
  List<String> cpes = const [],
  List<NmapScript> scripts = const [],
}) {
  return NmapPort(
    port: port,
    protocol: 'tcp',
    state: state,
    service: service,
    product: product,
    version: version,
    extraInfo: extraInfo,
    reason: reason,
    cpes: cpes,
    scripts: scripts,
  );
}

void main() {
  group('NmapHostListView', () {
    testWidgets('renders discoveries and selects a host', (tester) async {
      setViewport(tester, const Size(480, 320));
      final report = NmapScanReport(
        hosts: [
          NmapHost(
            address: '10.0.0.1',
            status: NmapHostStatus.up,
            hostnames: const ['router.local'],
            osMatches: const [NmapOsMatch(name: 'Linux 5.X', accuracy: 98)],
            scripts: const [
              NmapScript(
                id: 'smb-vuln-ms17-010',
                output: 'State: VULNERABLE\nRisk factor: HIGH',
              ),
            ],
            ports: [for (var port = 1; port <= 9; port++) _port(port)],
          ),
          const NmapHost(address: '10.0.0.2', status: NmapHostStatus.down),
          const NmapHost(address: '10.0.0.3', status: NmapHostStatus.unknown),
        ],
      );
      var selected = -1;

      await tester.pumpWidget(
        _wrap(
          NmapHostListView(
            report: report,
            onSelected: (index) {
              selected = index;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 host'), findsOneWidget);
      expect(find.text('9 puertos abiertos'), findsOneWidget);
      expect(find.text('router.local'), findsOneWidget);
      expect(find.text('10.0.0.1'), findsOneWidget);
      expect(find.byIcon(Icons.terminal), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber), findsOneWidget);
      expect(find.textContaining('Linux 5.X'), findsWidgets);
      expect(find.textContaining('Activo'), findsWidgets);
      expect(find.textContaining('…'), findsWidgets);

      await tester.tap(find.text('router.local'));
      await tester.pump();
      expect(selected, 0);
    });

    testWidgets('shows down and unknown hosts when nothing is up', (
      tester,
    ) async {
      setViewport(tester, const Size(480, 320));
      final report = NmapScanReport(
        hosts: const [
          NmapHost(address: '10.0.0.2', status: NmapHostStatus.down),
          NmapHost(address: '10.0.0.3', status: NmapHostStatus.unknown),
        ],
      );

      await tester.pumpWidget(
        _wrap(NmapHostListView(report: report, onSelected: (_) {})),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 hosts'), findsOneWidget);
      expect(find.textContaining('Caído'), findsWidgets);
      expect(find.textContaining('Desconocido'), findsWidgets);
    });

    testWidgets('renders an empty report without host tiles', (tester) async {
      setViewport(tester, const Size(480, 320));
      final report = NmapScanReport(hosts: const []);

      await tester.pumpWidget(
        _wrap(NmapHostListView(report: report, onSelected: (_) {})),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 hosts'), findsOneWidget);
      expect(find.text('0 puertos abiertos'), findsOneWidget);
    });
  });

  group('NmapHostDetailView', () {
    testWidgets('shows all host characteristics', (tester) async {
      setViewport(tester, const Size(480, 320));
      final host = NmapHost(
        address: '10.0.0.1',
        status: NmapHostStatus.up,
        addresses: const [
          NmapAddress(address: '10.0.0.1', type: 'ipv4'),
          NmapAddress(address: '192.168.1.10', type: 'ipv4'),
          NmapAddress(
            address: 'AA:BB:CC:DD:EE:FF',
            type: 'mac',
            vendor: 'Acme',
          ),
        ],
        hostnames: const ['router.local'],
        reason: 'syn-ack',
        ports: [
          _port(
            22,
            service: 'ssh',
            product: 'OpenSSH',
            version: '9.6',
            extraInfo: 'Ubuntu',
            reason: 'syn-ack',
            cpes: const ['cpe:/a:openbsd:openssh:9.6'],
            scripts: const [
              NmapScript(id: 'ssh-hostkey', output: 'SHA256:abc'),
            ],
          ),
          _port(80, state: 'filtered', reason: 'no-response'),
          _port(443, state: 'closed'),
        ],
        extraPorts: const [
          NmapExtraPorts(state: 'closed', count: 990, protocol: 'tcp'),
          NmapExtraPorts(state: 'filtered', count: 5),
        ],
        osMatches: const [
          NmapOsMatch(
            name: 'Linux 5.X',
            accuracy: 98,
            classes: [
              NmapOsClass(
                type: 'general purpose',
                vendor: 'Linux',
                osFamily: 'Linux',
                osGen: '5.X',
                accuracy: 98,
                cpes: ['cpe:/o:linux:linux_kernel:5'],
              ),
            ],
          ),
        ],
        scripts: const [NmapScript(id: 'smb-os-discovery', output: 'Linux')],
        trace: const [
          NmapHop(ttl: 1, address: '10.0.0.254', host: 'gw.local', rtt: 1.2),
          NmapHop(ttl: 2, address: '10.0.0.1'),
        ],
        uptimeSeconds: 3661,
        distance: 2,
        latencyMs: 1.5,
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 2,
            onBack: () {},
            onPrevious: () {},
            onNext: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('10.0.0.1'), findsWidgets);
      expect(find.text('192.168.1.10'), findsOneWidget);
      expect(find.text('router.local'), findsWidgets);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('Activo'), findsOneWidget);
      expect(find.text('syn-ack'), findsWidgets);
      expect(find.textContaining('Acme'), findsOneWidget);
      expect(find.text('Linux 5.X'), findsOneWidget);
      expect(find.text('1h 1m 1s'), findsOneWidget);
      expect(find.text('2 saltos'), findsOneWidget);
      expect(find.text('1.5 ms'), findsOneWidget);
      expect(find.text('Puertos (3)'), findsOneWidget);
      expect(find.textContaining('990 closed/tcp'), findsOneWidget);
      expect(find.textContaining('5 filtered'), findsOneWidget);
      expect(find.text('22/tcp · open'), findsOneWidget);
      expect(find.textContaining('OpenSSH 9.6 (Ubuntu)'), findsOneWidget);
      expect(find.text('cpe:/a:openbsd:openssh:9.6'), findsNothing);

      await tester.ensureVisible(find.text('22/tcp · open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('22/tcp · open'));
      await tester.pumpAndSettle();
      expect(find.text('cpe:/a:openbsd:openssh:9.6'), findsOneWidget);
      expect(find.text('ssh-hostkey'), findsOneWidget);

      expect(find.text('Sistema operativo'), findsOneWidget);

      await tester.ensureVisible(find.text('Sistema operativo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sistema operativo'));
      await tester.pumpAndSettle();
      expect(find.text('general purpose · Linux · 5.X'), findsWidgets);
      expect(find.text('cpe:/o:linux:linux_kernel:5'), findsOneWidget);

      await tester.ensureVisible(find.text('Scripts NSE (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scripts NSE (1)'));
      await tester.pumpAndSettle();
      expect(find.text('smb-os-discovery'), findsOneWidget);

      await tester.ensureVisible(find.text('Ruta (2 saltos)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ruta (2 saltos)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('gw.local'), findsOneWidget);
      expect(find.textContaining('1.2 ms'), findsOneWidget);
    });

    testWidgets('shows OS badge, vulnerabilities and follow-up scans', (
      tester,
    ) async {
      setViewport(tester, const Size(480, 320));
      NmapHost? rescanned;
      NmapHost? audited;
      NmapScanConfig? suggested;
      final host = NmapHost(
        address: '10.0.0.1',
        status: NmapHostStatus.up,
        hostnames: const ['router.local'],
        osMatches: const [
          NmapOsMatch(
            name: 'Linux 5.X',
            accuracy: 98,
            classes: [NmapOsClass(osFamily: 'Linux', osGen: '5.X')],
          ),
        ],
        scripts: [
          const NmapScript(
            id: 'smb-vuln-ms17-010',
            output:
                'State: VULNERABLE\n'
                'Risk factor: HIGH\n'
                'IDs: CVE:CVE-2017-0143',
          ),
          const NmapScript(
            id: 'ssl-heartbleed',
            output:
                'State: VULNERABLE\n'
                'Risk factor: Critical\n'
                'Title: Heartbleed\n'
                'IDs: CVE:CVE-2014-0160',
          ),
          const NmapScript(
            id: 'http-vuln-medium',
            output: 'State: VULNERABLE\nRisk factor: Medium',
          ),
          const NmapScript(
            id: 'http-vuln-low',
            output: 'State: VULNERABLE\nRisk factor: Low',
          ),
          NmapScript(
            id: 'vulners',
            output: [
              for (var index = 0; index < 14; index++)
                'CVE-2020-${1000 + index}',
            ].join('\n'),
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 1,
            onBack: () {},
            onPrevious: () {},
            onNext: () {},
            onRescanHost: (value) => rescanned = value,
            onRunSuggestion: (value) => suggested = value,
            onAuditVulnerabilities: (value) => audited = value,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('router.local'), findsWidgets);
      expect(find.text('10.0.0.1'), findsWidgets);
      expect(find.byIcon(Icons.terminal), findsOneWidget);
      expect(find.text('Versión 5.X'), findsOneWidget);
      expect(find.text('98% de coincidencia'), findsOneWidget);
      expect(find.text('Vulnerabilidades (5)'), findsOneWidget);
      expect(find.text('Crítica'), findsNothing);

      // The summary is collapsible.
      await tester.tap(find.text('Resumen'));
      await tester.pumpAndSettle();
      expect(find.text('Estado'), findsNothing);

      await tester.ensureVisible(find.text('Vulnerabilidades (5)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vulnerabilidades (5)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Crítica'), findsWidgets);
      expect(find.textContaining('Alta'), findsWidgets);
      expect(find.textContaining('Media'), findsWidgets);
      expect(find.textContaining('Baja'), findsWidgets);
      expect(find.textContaining('Sin clasificar'), findsWidgets);
      expect(find.text('CVE-2017-0143'), findsNothing);

      await tester.ensureVisible(find.text('smb-vuln-ms17-010'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('smb-vuln-ms17-010'));
      await tester.pumpAndSettle();
      expect(find.text('CVE-2017-0143'), findsOneWidget);

      await tester.ensureVisible(find.text('CVEs detectados'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CVEs detectados'));
      await tester.pumpAndSettle();
      expect(find.textContaining('…'), findsWidgets);

      await tester.ensureVisible(
        find.text('Auditoría profunda de vulnerabilidades'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auditoría profunda de vulnerabilidades'));
      await tester.pumpAndSettle();
      expect(audited?.address, '10.0.0.1');

      await tester.ensureVisible(find.text('Repetir escaneo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repetir escaneo'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Escanear este host de nuevo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escanear este host de nuevo'));
      await tester.pumpAndSettle();
      expect(rescanned?.address, '10.0.0.1');

      await tester.ensureVisible(find.text('Servicios y SO'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Servicios y SO'));
      await tester.pumpAndSettle();
      expect(suggested?.targets, '10.0.0.1');
      expect(
        suggested?.detectionFlags,
        contains(NmapDetectionFlag.osDetection),
      );
    });

    testWidgets('handles missing optional host data', (tester) async {
      setViewport(tester, const Size(480, 320));
      final host = NmapHost(
        address: '10.0.0.9',
        status: NmapHostStatus.unknown,
        addresses: const [
          NmapAddress(address: '10.0.0.9', type: 'ipv4'),
          NmapAddress(address: 'AA:BB:CC:DD:EE:FF', type: 'mac'),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 1,
            onBack: () {},
            onPrevious: () {},
            onNext: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Desconocido'), findsWidgets);
      expect(find.text('AA:BB:CC:DD:EE:FF'), findsWidgets);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('No detectado'), findsOneWidget);
      expect(find.text('Sin puertos reportados.'), findsOneWidget);
      expect(find.text('Sistema operativo'), findsNothing);
      expect(find.text('Scripts NSE'), findsNothing);
      expect(find.text('Ruta'), findsNothing);
      expect(find.text('1/1'), findsOneWidget);
    });

    testWidgets('caps very large port and trace lists', (tester) async {
      setViewport(tester, const Size(480, 320));
      final host = NmapHost(
        address: '10.0.0.50',
        status: NmapHostStatus.up,
        addresses: const [NmapAddress(address: '10.0.0.50', type: 'ipv4')],
        ports: [for (var port = 1; port <= 301; port++) _port(port)],
        osMatches: const [NmapOsMatch(name: 'Linux', accuracy: 90)],
        trace: [
          for (var ttl = 1; ttl <= 31; ttl++)
            NmapHop(ttl: ttl, address: '10.0.0.$ttl'),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 1,
            onBack: () {},
            onPrevious: () {},
            onNext: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('… y 1 puertos más.'), findsOneWidget);

      await tester.ensureVisible(find.text('Ruta (31 saltos)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ruta (31 saltos)'));
      await tester.pumpAndSettle();
      expect(find.text('… y 1 saltos más.'), findsOneWidget);
      expect(find.text('Sin clasificar'), findsNothing);
    });

    testWidgets('omits its own header when the app bar owns navigation', (
      tester,
    ) async {
      setViewport(tester, const Size(480, 320));
      const host = NmapHost(
        address: '10.0.0.1',
        status: NmapHostStatus.up,
        hostnames: ['router.local'],
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 2,
            showHeader: false,
            onBack: () {},
            onPrevious: () {},
            onNext: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.byIcon(Icons.chevron_left), findsNothing);
      expect(find.text('1/2'), findsNothing);
      expect(find.text('Resumen'), findsOneWidget);
    });

    testWidgets('keeps the back and host navigation buttons tappable', (
      tester,
    ) async {
      setViewport(tester, const Size(480, 320));
      var back = 0;
      var previous = 0;
      var next = 0;
      final host = const NmapHost(
        address: '10.0.0.1',
        status: NmapHostStatus.up,
      );

      await tester.pumpWidget(
        _wrap(
          NmapHostDetailView(
            host: host,
            index: 0,
            total: 2,
            onBack: () => back++,
            onPrevious: () => previous++,
            onNext: () => next++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump();

      expect(back, 1);
      expect(previous, 1);
      expect(next, 1);
    });
  });

  test('nmapOsIcon maps every OS family', () {
    for (final family in NmapOsFamily.values) {
      expect(nmapOsIcon(family), isA<IconData>());
    }
    expect(nmapOsIcon(NmapOsFamily.windows), Icons.window);
    expect(nmapOsIcon(NmapOsFamily.macos), Icons.apple);
    expect(nmapOsIcon(NmapOsFamily.android), Icons.android);
    expect(nmapOsIcon(NmapOsFamily.ios), Icons.phone_iphone);
    expect(nmapOsIcon(NmapOsFamily.networkDevice), Icons.router);
    expect(nmapOsIcon(NmapOsFamily.printer), Icons.print);
    expect(nmapOsIcon(NmapOsFamily.embedded), Icons.memory);
    expect(nmapOsIcon(NmapOsFamily.unknown), Icons.devices_other);
  });

  testWidgets('hides an unknown OS badge when requested', (tester) async {
    setViewport(tester, const Size(480, 320));
    const host = NmapHost(address: '10.0.0.9', status: NmapHostStatus.up);

    await tester.pumpWidget(
      _wrap(const NmapOsBadge(host: host, showWhenUnknown: false)),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.devices_other), findsNothing);
    expect(find.text('SO no detectado'), findsNothing);
  });

  testWidgets('shows an unknown OS badge by default', (tester) async {
    setViewport(tester, const Size(480, 320));
    const host = NmapHost(address: '10.0.0.9', status: NmapHostStatus.up);

    await tester.pumpWidget(_wrap(const NmapOsBadge(host: host)));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.devices_other), findsOneWidget);
    expect(find.text('SO no detectado'), findsOneWidget);
  });
}
