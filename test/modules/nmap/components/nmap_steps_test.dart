import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_advanced_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_confirm_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_detection_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_scan_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_target_step.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_ip_target.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

import '../../../test_helpers.dart';
import '../nmap_test_helpers.dart';

Widget _wrapStep(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(DdSpacing.sm),
        child: DdScrollArea(child: child),
      ),
    ),
  );
}

NmapScanConfig _maxConfig() {
  return const NmapScanConfig(
    targets: '192.168.1.1',
    technique: NmapTechnique.tcpSyn,
    portPreset: NmapPortPreset.topPorts,
    topPorts: '100',
    discoveryFlags: {NmapDiscoveryFlag.tcpSynPing, NmapDiscoveryFlag.noDns},
    detectionFlags: {
      NmapDetectionFlag.serviceVersion,
      NmapDetectionFlag.osDetection,
    },
    scriptCategories: {NmapScriptCategory.vuln},
    advancedFlags: {NmapAdvancedFlag.ipv6, NmapAdvancedFlag.fragment},
    mtu: '24',
    // El stepper parte de "Auto" para probar el ciclo vacío → 0 → 1 → vacío,
    // independiente del valor por defecto de reintentos del operador.
    maxRetries: '',
    sendMode: NmapSendMode.eth,
    scanFlags: {NmapTcpFlag.syn},
    verbosity: NmapVerbosity.verbose,
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('target step selects octets and mask with hold acceleration', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var config = const NmapScanConfig();
    await tester.pumpWidget(
      _wrapStep(
        StatefulBuilder(
          builder: (context, setState) => NmapTargetStep(
            config: config,
            onChanged: (next) => setState(() => config = next),
          ),
        ),
      ),
    );

    expect(config.targets, '192.168.54.0/24');
    expect(find.byType(TextField), findsNothing);

    await _tap(tester, find.byKey(const ValueKey<String>('nmap-octet-1-up')));
    expect(config.targets, '193.168.54.0/24');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-octet-1-down')));
    expect(config.targets, '192.168.54.0/24');

    await _tap(tester, find.byKey(const ValueKey<String>('nmap-mask-up')));
    expect(config.targets, '192.168.54.0/25');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-mask-down')));
    expect(config.targets, '192.168.54.0/24');

    final up4 = find.byKey(const ValueKey<String>('nmap-octet-4-up'));
    await tester.ensureVisible(up4);
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(tester.getCenter(up4));
    await tester.pump(const Duration(milliseconds: 1200));
    await hold.up();
    await tester.pumpAndSettle();
    final heldTarget = NmapIpTarget.tryParse(config.targets)!;
    expect(heldTarget.octets.last, greaterThan(0));
    expect(heldTarget.mask, 24);

    await _tap(tester, find.text('Ayuda'));
    expect(find.textContaining('No hace falta teclado'), findsOneWidget);
  });

  testWidgets('scan step edits technique, top ports and advanced discovery', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var config = _maxConfig();
    await tester.pumpWidget(
      _wrapStep(
        StatefulBuilder(
          builder: (context, setState) => NmapScanStep(
            config: config,
            onChanged: (next) => setState(() => config = next),
          ),
        ),
      ),
    );

    expect(find.text('Idle scan (-sI)'), findsNothing);
    await _tap(tester, find.text('TCP connect (-sT)'));
    expect(config.technique, NmapTechnique.tcpConnect);

    expect(find.text('Personalizado (-p)'), findsNothing);
    expect(find.text('Cantidad top'), findsOneWidget);
    expect(find.text('TCP FIN (-sF)'), findsNothing);
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-top-ports-inc')),
    );
    expect(config.topPorts, '200');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-top-ports-dec')),
    );
    expect(config.topPorts, '100');

    await _tap(tester, find.text('Rápido (-F, top 100)'));
    expect(config.portPreset, NmapPortPreset.fast);

    await _tap(tester, find.text('Opciones avanzadas'));
    expect(find.text('TCP FIN (-sF)'), findsOneWidget);
    await _tap(tester, find.text('TCP FIN (-sF)'));
    expect(config.technique, NmapTechnique.tcpFin);
    await _tap(tester, find.text('Sin ping (-Pn)'));
    expect(config.discoveryFlags, contains(NmapDiscoveryFlag.noPing));
    await _tap(tester, find.text('Sin ping (-Pn)'));
    expect(config.discoveryFlags, isNot(contains(NmapDiscoveryFlag.noPing)));
    await _tap(tester, find.text('Escaneo secuencial (-r)'));
    expect(config.sequential, isTrue);

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('detection step uses toggles and numeric steppers', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var config = _maxConfig();
    await tester.pumpWidget(
      _wrapStep(
        StatefulBuilder(
          builder: (context, setState) => NmapDetectionStep(
            config: config,
            onChanged: (next) => setState(() => config = next),
          ),
        ),
      ),
    );

    await _tap(tester, find.text('Solo puertos abiertos (--open)'));
    expect(config.detectionFlags, contains(NmapDetectionFlag.openOnly));
    await _tap(tester, find.text('Modo agresivo (-A)'));
    expect(config.detectionFlags, contains(NmapDetectionFlag.aggressive));

    await _tap(tester, find.text('Opciones avanzadas'));
    await _tap(tester, find.text('Traceroute'));
    expect(config.detectionFlags, contains(NmapDetectionFlag.traceroute));
    await _tap(tester, find.text('Traceroute'));
    expect(
      config.detectionFlags,
      isNot(contains(NmapDetectionFlag.traceroute)),
    );
    expect(find.text('Intensidad de versión'), findsOneWidget);
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-version-intensity-dec')),
    );
    expect(config.versionIntensity, '6');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-version-intensity-inc')),
    );
    expect(config.versionIntensity, '7');

    expect(find.text('Auto'), findsOneWidget);
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-os-tries-inc')),
    );
    expect(config.maxOsTries, '1');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-os-tries-inc')),
    );
    expect(config.maxOsTries, '2');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-os-tries-dec')),
    );
    expect(config.maxOsTries, '1');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-os-tries-dec')),
    );
    expect(config.maxOsTries, isEmpty);

    await _tap(tester, find.text('safe'));
    expect(config.scriptCategories, contains(NmapScriptCategory.safe));
    await _tap(tester, find.text('vuln'));
    expect(config.scriptCategories, isNot(contains(NmapScriptCategory.vuln)));

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('advanced step exposes timing first and advanced options last', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    var config = _maxConfig();
    await tester.pumpWidget(
      _wrapStep(
        StatefulBuilder(
          builder: (context, setState) => NmapAdvancedStep(
            config: config,
            onChanged: (next) => setState(() => config = next),
          ),
        ),
      ),
    );

    await _tap(tester, find.text('T5 · Insano'));
    expect(config.timing, NmapTiming.insane);

    await _tap(tester, find.text('Opciones avanzadas'));
    expect(find.text('Auto'), findsWidgets);
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-max-rate-inc')));
    expect(config.maxRate, '100');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-max-rate-inc')));
    expect(config.maxRate, '200');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-max-rate-dec')));
    expect(config.maxRate, '100');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-max-rate-dec')));
    expect(config.maxRate, isEmpty);

    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-retries-inc')),
    );
    expect(config.maxRetries, '0');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-retries-inc')),
    );
    expect(config.maxRetries, '1');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-retries-dec')),
    );
    expect(config.maxRetries, '0');
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-max-retries-dec')),
    );
    expect(config.maxRetries, isEmpty);

    await _tap(tester, find.byKey(const ValueKey<String>('nmap-mtu-inc')));
    expect(config.mtu, '32');
    await _tap(tester, find.byKey(const ValueKey<String>('nmap-mtu-dec')));
    expect(config.mtu, '24');

    await _tap(tester, find.text('IP (--send-ip)'));
    expect(config.sendMode, NmapSendMode.ip);
    await _tap(tester, find.text('Muy detallada (-vv)'));
    expect(config.verbosity, NmapVerbosity.veryVerbose);

    await _tap(tester, find.text('Modo IPv6 (-6)'));
    expect(config.advancedFlags, isNot(contains(NmapAdvancedFlag.ipv6)));
    await _tap(tester, find.text('Aleatorizar hosts'));
    expect(config.advancedFlags, contains(NmapAdvancedFlag.randomizeHosts));

    await _tap(tester, find.text('ACK'));
    expect(config.scanFlags, contains(NmapTcpFlag.ack));
    await _tap(tester, find.text('SYN'));
    expect(config.scanFlags, isNot(contains(NmapTcpFlag.syn)));
    expect(config.scanFlags, contains(NmapTcpFlag.ack));

    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('advanced step edits the inactivity timeout', (tester) async {
    setViewport(tester, const Size(480, 320));
    var config = const NmapScanConfig();
    await tester.pumpWidget(
      _wrapStep(
        StatefulBuilder(
          builder: (context, setState) => NmapAdvancedStep(
            config: config,
            onChanged: (next) => setState(() => config = next),
          ),
        ),
      ),
    );

    expect(config.inactivityTimeout, const Duration(minutes: 2));
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-session-timeout-inc')),
    );
    expect(config.inactivityTimeout, const Duration(minutes: 3));
    await _tap(
      tester,
      find.byKey(const ValueKey<String>('nmap-session-timeout-inc')),
    );
    expect(config.inactivityTimeout, const Duration(minutes: 4));
    expect(find.text('4'), findsOneWidget);
    expect(find.textContaining('no es un flag de nmap'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('confirm step shows command and executes', (tester) async {
    setViewport(tester, const Size(480, 320));
    var executed = false;
    NmapStep? tapped;
    final state = const NmapState.initial().copyWith(
      step: NmapStep.confirm,
      command: fakeCommand(sudo: false),
      isRoot: true,
      privilegeKnown: true,
    );

    await tester.pumpWidget(
      _wrapStep(
        NmapConfirmStep(
          state: state,
          onStepTap: (step) => tapped = step,
          onExecute: () => executed = true,
        ),
      ),
    );

    expect(find.text('Comando a ejecutar'), findsOneWidget);
    expect(find.text('Como root'), findsOneWidget);
    expect(find.text('Ejecutar escaneo'), findsOneWidget);
    expect(find.textContaining('La app no corre como root'), findsNothing);

    await _tap(tester, find.text('-sS').first);
    expect(tapped, NmapStep.scan);
    await _tap(tester, find.text('Ejecutar escaneo'));
    expect(executed, isTrue);
  });

  testWidgets('confirm step warns about sudo and handles missing commands', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final state = const NmapState.initial().copyWith(
      step: NmapStep.confirm,
      command: fakeCommand(sudo: true),
      isRoot: false,
      privilegeKnown: true,
    );

    await tester.pumpWidget(
      _wrapStep(
        NmapConfirmStep(state: state, onStepTap: (_) {}, onExecute: () {}),
      ),
    );
    expect(find.textContaining('La app no corre como root'), findsOneWidget);
    expect(find.text('Con sudo -n'), findsOneWidget);

    final missing = const NmapState.initial().copyWith(
      step: NmapStep.confirm,
      isRoot: false,
      privilegeKnown: false,
    );
    await tester.pumpWidget(
      _wrapStep(
        NmapConfirmStep(state: missing, onStepTap: (_) {}, onExecute: () {}),
      ),
    );
    expect(
      find.text('Completa la configuración para ver el comando.'),
      findsOneWidget,
    );
  });

  testWidgets('confirm step disables execute until privileges are known', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final state = const NmapState.initial().copyWith(
      step: NmapStep.confirm,
      command: fakeCommand(sudo: true),
      isRoot: false,
      privilegeKnown: false,
    );

    await tester.pumpWidget(
      _wrapStep(
        NmapConfirmStep(state: state, onStepTap: (_) {}, onExecute: () {}),
      ),
    );

    final button = tester.widget<DdButton>(
      find.widgetWithText(DdButton, 'Comprobando privilegios…'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('target step uses full width on very narrow screens', (
    tester,
  ) async {
    setViewport(tester, const Size(280, 320));
    await tester.pumpWidget(
      _wrapStep(
        NmapTargetStep(
          config: const NmapScanConfig(targets: '127.0.0.1'),
          onChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NmapTargetStep), findsOneWidget);
  });
}
