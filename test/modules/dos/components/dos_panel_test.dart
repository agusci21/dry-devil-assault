import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/dos_panel.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_execution_view.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

import '../../../test_helpers.dart';

const DosTechniqueCatalog _catalog = DosTechniqueCatalog();

const Map<DosToolId, DosToolStatus> _resourceTools = {
  DosToolId.hping3: DosToolStatus(toolId: DosToolId.hping3, installed: true),
  DosToolId.nping: DosToolStatus(toolId: DosToolId.nping, installed: true),
  DosToolId.siege: DosToolStatus(toolId: DosToolId.siege, installed: true),
  DosToolId.slowhttptest: DosToolStatus(
    toolId: DosToolId.slowhttptest,
    installed: true,
  ),
  DosToolId.yersinia: DosToolStatus(
    toolId: DosToolId.yersinia,
    installed: true,
  ),
  DosToolId.arping: DosToolStatus(toolId: DosToolId.arping, installed: true),
  DosToolId.macof: DosToolStatus(toolId: DosToolId.macof, installed: true),
};

/// Deterministic [IDosService] with synchronous capabilities, an empty history
/// and a manually driven event stream. No process is ever spawned.
final class _FakeDosService implements IDosService {
  final StreamController<DosSessionEvent> _events =
      StreamController<DosSessionEvent>.broadcast();

  StartDosAttackInput? lastStart;
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Stream<DosSessionEvent> get events => _events.stream;

  @override
  DosSession? get activeSession => null;

  void emit(DosSessionEvent event) => _events.add(event);

  Future<void> dispose() => _events.close();

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    return const CheckDosCapabilitiesSuccess(
      DosCapabilities(
        isRoot: true,
        tools: _resourceTools,
        interfaces: ['eth0', 'wlan0'],
        monitorInterfaces: [],
        wirelessInterfaces: [
          DosWirelessInterface(
            name: 'wlan0',
            type: DosWirelessInterfaceType.managed,
          ),
        ],
      ),
    );
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    startCalls++;
    lastStart = input;
    return StartDosAttackSuccess(
      DosSession(
        id: 'session-1',
        techniqueId: input.config.techniqueId,
        config: input.config,
        startedAt: DateTime(2026),
        pid: 4242,
      ),
    );
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    stopCalls++;
    return const StopDosAttackSuccess(DosOutcome.cancelled, null);
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    return const Success<List<DosRunRecord>>(<DosRunRecord>[]);
  }
}

({_FakeDosService service, DosCubit cubit}) _build() {
  final service = _FakeDosService();
  final cubit = DosCubit(
    service: service,
    catalog: _catalog,
    systemInfo: FakeSystemInfoService(GetSystemInfoSuccess(buildSystemInfo())),
  );
  addTearDown(service.dispose);
  addTearDown(cubit.close);
  return (service: service, cubit: cubit);
}

Widget _wrap(DosCubit cubit) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(DdSpacing.sm),
        child: DosPanel(cubit: cubit, ownsCubit: false),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

/// Arrow that opens the technique card containing [label].
Finder _techniqueAction(String label) {
  return find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(DdPanel)),
    matching: find.byIcon(Icons.arrow_forward),
  );
}

/// The panel body must never duplicate the shell app bar actions.
void _expectNoWizardChrome() {
  expect(find.text('Iniciar'), findsNothing);
  expect(find.text('Detener'), findsNothing);
  expect(find.text('Atrás'), findsNothing);
  expect(find.text('Siguiente'), findsNothing);
  expect(find.byIcon(Icons.play_arrow), findsNothing);
  expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
  expect(find.byKey(const ValueKey<String>('dos-start')), findsNothing);
  expect(find.byKey(const ValueKey<String>('dos-stop')), findsNothing);
}

void main() {
  testWidgets(
    'Recursos: DHCP no pide objetivo y ARP pide objetivo, interfaz y cantidad',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final harness = _build();
      final cubit = harness.cubit;
      await tester.pumpWidget(_wrap(cubit));
      await _settle(tester);

      await _tap(tester, find.widgetWithText(DdButton, 'Recursos'));
      expect(cubit.state.phase, DosPhase.selectingTechnique);
      expect(find.text('Recursos'), findsOneWidget);
      expect(find.text('DHCP starvation'), findsOneWidget);
      expect(find.text('ARP flood'), findsOneWidget);
      expect(find.text('MAC/CAM table flood'), findsOneWidget);
      expect(find.text('Agotamiento de conexiones'), findsOneWidget);

      await _tap(tester, _techniqueAction('DHCP starvation'));
      expect(cubit.state.phase, DosPhase.configuringTarget);
      expect(cubit.state.technique?.id, 'dhcp_starvation');
      expect(cubit.state.target, isEmpty);
      expect(cubit.state.phaseLabel, 'Interfaz · DHCP starvation');
      expect(find.text('Objetivo'), findsNothing);
      expect(find.text('IP del objetivo'), findsNothing);
      expect(find.text('Interfaz de red'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('wlan0'), findsOneWidget);

      expect(cubit.state.canGoNext, isTrue);
      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.configuringParams);
      expect(find.text('Duración (s)'), findsOneWidget);
      expect(find.text('Interfaz de red'), findsNothing);

      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.confirming);
      expect(find.text('DHCP starvation'), findsOneWidget);
      expect(find.textContaining('Objetivo'), findsNothing);
      expect(cubit.state.phaseLabel, isNot(contains('Objetivo')));
      expect(find.text('Interfaz:'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('Duración:'), findsOneWidget);
      expect(find.text('30s'), findsOneWidget);
      _expectNoWizardChrome();

      cubit.back();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.configuringParams);
      expect(find.text('Duración (s)'), findsOneWidget);

      cubit.back();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.configuringTarget);
      expect(find.text('Interfaz de red'), findsOneWidget);
      expect(find.text('IP del objetivo'), findsNothing);

      cubit.back();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.selectingTechnique);

      await _tap(tester, _techniqueAction('ARP flood'));
      expect(cubit.state.phase, DosPhase.configuringTarget);
      expect(cubit.state.technique?.id, 'arp_flood');
      expect(cubit.state.target, '192.168.1.2');
      expect(find.text('IP del objetivo'), findsOneWidget);
      expect(find.text('Interfaz de red'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);

      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.configuringParams);
      expect(find.text('Cantidad'), findsOneWidget);
      expect(find.text('Intervalo (s)'), findsOneWidget);
      expect(find.text('Duración (s)'), findsOneWidget);

      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.confirming);
      expect(find.text('Objetivo:'), findsOneWidget);
      expect(find.text('192.168.1.2'), findsOneWidget);
      expect(find.text('Interfaz:'), findsOneWidget);
      expect(find.text('eth0'), findsOneWidget);
      expect(find.text('Cantidad:'), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
      expect(find.text('Intervalo:'), findsOneWidget);
      expect(find.text('1s'), findsOneWidget);
      _expectNoWizardChrome();
    },
  );

  testWidgets(
    'Recursos: tcp_exhaustion pide objetivo, puerto, tasa y cantidad',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final harness = _build();
      final cubit = harness.cubit;
      await tester.pumpWidget(_wrap(cubit));
      await _settle(tester);

      cubit.selectFamily(DosFamily.resource);
      await _settle(tester);
      cubit.selectTechnique(_catalog.byId('tcp_exhaustion')!);
      await _settle(tester);

      expect(cubit.state.phase, DosPhase.configuringTarget);
      expect(find.text('Objetivo'), findsOneWidget);
      expect(find.text('IP del objetivo'), findsOneWidget);
      expect(find.text('Servicio'), findsOneWidget);
      expect(find.text('Puerto TCP'), findsOneWidget);
      expect(find.text('Interfaz de red'), findsNothing);
      expect(cubit.state.target, '192.168.1.2');

      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.configuringParams);
      expect(find.text('Tasa (pps)'), findsOneWidget);
      expect(find.text('Cantidad'), findsOneWidget);
      expect(find.text('Duración (s)'), findsOneWidget);
      expect(find.text('Puerto TCP'), findsNothing);

      cubit.next();
      await _settle(tester);
      expect(cubit.state.phase, DosPhase.confirming);
      expect(find.text('Objetivo:'), findsOneWidget);
      expect(find.text('192.168.1.2'), findsOneWidget);
      expect(find.text('Puerto:'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
      expect(find.text('Tasa (pps):'), findsOneWidget);
      expect(find.text('Cantidad:'), findsOneWidget);
      expect(find.text('100'), findsNWidgets(2));
      _expectNoWizardChrome();
    },
  );

  testWidgets('el panel ejecuta sin duplicar Detener y cierra el flujo', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final harness = _build();
    final cubit = harness.cubit;
    await tester.pumpWidget(_wrap(cubit));
    await _settle(tester);

    cubit.selectFamily(DosFamily.resource);
    await _settle(tester);
    cubit.selectTechnique(_catalog.byId('arp_flood')!);
    await _settle(tester);
    cubit.next();
    await _settle(tester);
    cubit.next();
    await _settle(tester);
    expect(cubit.state.phase, DosPhase.confirming);
    expect(cubit.state.canStart, isTrue);

    await cubit.start();
    await _settle(tester);
    expect(cubit.state.phase, DosPhase.running);
    expect(harness.service.startCalls, 1);
    expect(harness.service.lastStart?.confirmed, isTrue);
    expect(harness.service.lastStart?.config.techniqueId, 'arp_flood');
    expect(harness.service.stopCalls, 0);
    expect(find.byType(DosExecutionView), findsOneWidget);
    expect(find.text('En ejecución'), findsOneWidget);
    _expectNoWizardChrome();

    harness.service.emit(
      DosSessionFinished(
        outcome: DosOutcome.completed,
        finishedAt: DateTime(2026, 1, 1, 0, 0, 30),
        exitCode: 0,
      ),
    );
    await _settle(tester);
    expect(cubit.state.phase, DosPhase.finished);
    expect(find.text('Nueva prueba'), findsOneWidget);
    expect(find.text('Detener'), findsNothing);
  });

  testWidgets('Inalámbrico: el paso usa interfaz en vez de objetivo', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final harness = _build();
    final cubit = harness.cubit;
    await tester.pumpWidget(_wrap(cubit));
    await _settle(tester);

    cubit.selectFamily(DosFamily.wireless);
    await _settle(tester);
    cubit.selectTechnique(_catalog.byId('deauth_flood')!);
    await _settle(tester);

    expect(cubit.state.phase, DosPhase.configuringTarget);
    expect(cubit.state.phaseLabel, 'Interfaz WiFi · Deauth/disassoc flood');
    expect(find.text('Objetivo'), findsNothing);
    expect(find.text('MAC del AP objetivo.'), findsNothing);

    cubit.next();
    await _settle(tester);
    cubit.next();
    await _settle(tester);
    expect(cubit.state.phase, DosPhase.confirming);
    expect(cubit.state.phaseLabel, isNot(contains('Objetivo')));
    expect(find.text('Objetivo:'), findsNothing);
    expect(find.text('Interfaz WiFi:'), findsOneWidget);
    expect(find.text('BSSID:'), findsOneWidget);
    _expectNoWizardChrome();
  });
}
