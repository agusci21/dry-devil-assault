import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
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
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/screens/dos_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

final class _FakeDosService implements IDosService {
  _FakeDosService(this.capabilities, {this.capabilityFailures = 0});

  final DosCapabilities capabilities;
  int capabilityFailures;
  int startCalls = 0;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    if (capabilityFailures > 0) {
      capabilityFailures--;
      return const CheckDosCapabilitiesFailed(GenericError());
    }
    return CheckDosCapabilitiesSuccess(capabilities);
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    startCalls++;
    return const StartDosAttackFailed(InvalidOperation('not_started'));
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    return const StopDosAttackFailed(InvalidOperation('not_running'));
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    return const Success<List<DosRunRecord>>([]);
  }

  @override
  Stream<DosSessionEvent> get events => const Stream<DosSessionEvent>.empty();

  @override
  DosSession? get activeSession => null;
}

DosCapabilities _capabilities() {
  return DosCapabilities(
    isRoot: true,
    tools: {
      for (final toolId in DosToolId.values)
        toolId: DosToolStatus(toolId: toolId, installed: true, version: '1.0'),
    },
    interfaces: const ['eth0', 'wlan0'],
    monitorInterfaces: const ['wlan0mon'],
    wirelessInterfaces: const [
      DosWirelessInterface(
        name: 'wlan0',
        type: DosWirelessInterfaceType.managed,
      ),
      DosWirelessInterface(
        name: 'wlan0mon',
        type: DosWirelessInterfaceType.monitor,
      ),
    ],
  );
}

UiScreenContext _context() {
  return UiScreenContext(emitPatches: (_) {}, emitScreen: (_) {});
}

Future<UiReduceResult> _change(
  DosUiScreen screen,
  DosUiState state,
  String node,
  Object? value,
) {
  return screen.reduce(
    state,
    UiEvent(node: node, event: 'change', value: value),
    _context(),
  );
}

Future<UiReduceResult> _press(DosUiScreen screen, DosUiState state) {
  return screen.reduce(
    state,
    const UiEvent(node: 'dos.start', event: 'press'),
    _context(),
  );
}

UiNode? _find(UiNode node, String id) {
  if (node.id == id) return node;
  for (final child in node.children) {
    final found = _find(child, id);
    if (found != null) return found;
  }
  return null;
}

UiNode? _findSection(UiNode node, String title) {
  if (node.type == 'section' && node.props['title'] == title) return node;
  for (final child in node.children) {
    final found = _findSection(child, title);
    if (found != null) return found;
  }
  return null;
}

void main() {
  group('DosUiScreen', () {
    test('las capacidades listan todas las herramientas sondeadas', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final root = screen.build(state).root;

      for (final toolId in [
        DosToolId.nping,
        DosToolId.yersinia,
        DosToolId.arping,
        DosToolId.macof,
        DosToolId.mdk4,
        DosToolId.aireplayNg,
      ]) {
        final node = _find(root, 'dos-tool-${toolId.name}');
        expect(node, isNotNull, reason: toolId.name);
        expect(node!.type, 'info');
        expect(node.props['label'], toolId.label, reason: toolId.name);
        expect(node.props['value'], 'Instalado', reason: toolId.name);
      }
      expect(_find(root, 'dos-root'), isNotNull);
      expect(_find(root, 'dos-session'), isNotNull);
    });

    test('dhcp_starvation no exige objetivo y habilita Iniciar', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final result = await _change(
        screen,
        state,
        'technique',
        'dhcp_starvation',
      );
      expect(result.error, isNull);
      expect(state.target, isEmpty);
      expect(state.params['interface'], 'eth0');

      final root = result.screen!.root;
      expect(_find(root, 'target'), isNull);
      expect(_findSection(root, 'Interfaz y parámetros'), isNotNull);
      expect(_find(root, 'param:interface')!.props['kind'], 'enum');
      expect(_find(root, 'dos.start')!.props['enabled'], isTrue);
    });

    test('arp_flood sin objetivo mantiene Iniciar deshabilitado', () async {
      final service = _FakeDosService(_capabilities());
      final screen = DosUiScreen(
        service: service,
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final result = await _change(screen, state, 'technique', 'arp_flood');
      final root = result.screen!.root;
      expect(_find(root, 'target'), isNotNull);
      expect(_find(root, 'dos.start')!.props['enabled'], isFalse);

      final pressed = await _press(screen, state);
      final alert = _find(pressed.screen!.root, 'dos-error');
      expect(alert, isNotNull);
      expect(
        alert!.props['message'],
        'Selecciona un objetivo antes de iniciar.',
      );
      expect(service.startCalls, 0);
    });

    test(
      'tcp_exhaustion inicializa puerto, tasa y cantidad y exige objetivo',
      () async {
        final screen = DosUiScreen(
          service: _FakeDosService(_capabilities()),
          catalog: const DosTechniqueCatalog(),
        );
        final state = screen.createState() as DosUiState;
        await screen.initialize(state);

        final result = await _change(
          screen,
          state,
          'technique',
          'tcp_exhaustion',
        );
        expect(state.params['port'], 80);
        expect(state.params['rate'], 100);
        expect(state.params['count'], 100);
        expect(state.params['duration'], 30);

        final root = result.screen!.root;
        expect(_find(root, 'target'), isNotNull);
        expect(_find(root, 'param:port')!.props['value'], 80);
        expect(_find(root, 'param:rate')!.props['value'], 100);
        expect(_find(root, 'param:count')!.props['value'], 100);
        expect(_find(root, 'param:duration')!.props['value'], 30);
        expect(_find(root, 'dos.start')!.props['enabled'], isFalse);
      },
    );

    test('mac_flood no exige objetivo y habilita Iniciar', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final result = await _change(screen, state, 'technique', 'mac_flood');
      expect(result.error, isNull);
      expect(state.target, isEmpty);
      expect(state.params['interface'], 'eth0');

      final root = result.screen!.root;
      expect(_find(root, 'target'), isNull);
      expect(_find(root, 'dos.start')!.props['enabled'], isTrue);
    });

    test(
      'deauth_flood elige interfaz WiFi, MACs editables y avisa monitor',
      () async {
        final screen = DosUiScreen(
          service: _FakeDosService(_capabilities()),
          catalog: const DosTechniqueCatalog(),
        );
        final state = screen.createState() as DosUiState;
        await screen.initialize(state);

        final result = await _change(
          screen,
          state,
          'technique',
          'deauth_flood',
        );
        expect(result.error, isNull);
        final root = result.screen!.root;

        expect(_find(root, 'target'), isNull);
        final interfaceField = _find(root, 'param:interface')!;
        expect(interfaceField.props['kind'], 'enum');
        final choices = interfaceField.props['choices'] as List;
        final labels = <String, String>{
          for (final choice in choices)
            (choice as Map)['value'] as String: choice['label'] as String,
        };
        expect(labels.keys, containsAll(['wlan0', 'wlan0mon']));
        expect(labels['wlan0'], contains('se cambiará a modo monitor'));
        expect(labels['wlan0mon'], contains('ya en modo monitor'));

        final bssid = _find(root, 'param:bssid')!;
        expect(bssid.props['kind'], 'text');
        expect(bssid.props['format'], 'mac');
        expect(bssid.props['bytes'], 6);
        expect(bssid.props['separator'], ':');
        final client = _find(root, 'param:client')!;
        expect(client.props['kind'], 'text');
        expect(client.props['format'], 'mac');
        expect(_find(root, 'dos-monitor-notice'), isNotNull);

        final beacon = await _change(
          screen,
          state,
          'technique',
          'beacon_flood',
        );
        final beaconRoot = beacon.screen!.root;
        expect(_find(beaconRoot, 'target'), isNull);
        expect(_find(beaconRoot, 'param:bssid'), isNull);
        expect(_find(beaconRoot, 'param:client'), isNull);
      },
    );

    test('dhcp_starvation sin interfaz mantiene Iniciar deshabilitado y '
        'devuelve un error claro', () async {
      final service = _FakeDosService(_capabilities());
      final screen = DosUiScreen(
        service: service,
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      await _change(screen, state, 'technique', 'dhcp_starvation');
      state.params = <String, Object?>{...state.params, 'interface': ''};
      final root = screen.build(state).root;
      expect(_find(root, 'dos.start')!.props['enabled'], isFalse);

      final pressed = await _press(screen, state);
      final alert = _find(pressed.screen!.root, 'dos-error');
      expect(alert, isNotNull);
      expect(
        alert!.props['message'],
        'Selecciona la interfaz antes de iniciar.',
      );
      expect(service.startCalls, 0);
    });

    test('tcp_exhaustion sigue exigiendo objetivo', () async {
      final service = _FakeDosService(_capabilities());
      final screen = DosUiScreen(
        service: service,
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final result = await _change(
        screen,
        state,
        'technique',
        'tcp_exhaustion',
      );
      final root = result.screen!.root;
      expect(_find(root, 'target'), isNotNull);
      expect(_find(root, 'dos.start')!.props['enabled'], isFalse);

      final pressed = await _press(screen, state);
      final alert = _find(pressed.screen!.root, 'dos-error');
      expect(alert, isNotNull);
      expect(
        alert!.props['message'],
        'Selecciona un objetivo antes de iniciar.',
      );
      expect(service.startCalls, 0);
    });

    test('rechaza una interfaz no detectada', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      await _change(screen, state, 'technique', 'dhcp_starvation');

      final rejected = await _change(screen, state, 'param:interface', 'eth9');
      expect(rejected.error, isA<InvalidOperation>());
      expect(rejected.error!.code, 'invalid_event');
      expect(state.params['interface'], 'eth0');

      final accepted = await _change(screen, state, 'param:interface', 'wlan0');
      expect(accepted.error, isNull);
      expect(state.params['interface'], 'wlan0');
    });

    test('las técnicas muestran aviso de riesgo y motivo visible', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      final result = await _change(screen, state, 'technique', 'arp_flood');
      final root = result.screen!.root;

      final risk = _find(root, 'dos-risk');
      expect(risk, isNotNull);
      expect(risk!.props['message'], startsWith('Riesgo Alto:'));
      final readiness = _find(root, 'dos-readiness');
      expect(readiness, isNotNull);
      expect(
        readiness!.props['message'],
        'Selecciona un objetivo antes de iniciar.',
      );

      final medium = await _change(screen, state, 'technique', 'http_flood');
      final mediumRisk = _find(medium.screen!.root, 'dos-risk');
      expect(mediumRisk, isNotNull);
      expect(mediumRisk!.props['message'], startsWith('Riesgo Medio:'));
    });

    test('rechaza el BSSID todo ceros como el panel local', () async {
      final service = _FakeDosService(_capabilities());
      final screen = DosUiScreen(
        service: service,
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);
      await _change(screen, state, 'technique', 'deauth_flood');

      await _change(screen, state, 'param:bssid', '00:00:00:00:00:00');
      final root = screen.build(state).root;
      expect(_find(root, 'dos.start')!.props['enabled'], isFalse);

      final pressed = await _press(screen, state);
      expect(
        _find(pressed.screen!.root, 'dos-error')!.props['message'],
        'Completa el BSSID del punto de acceso.',
      );
      expect(service.startCalls, 0);

      final valid = await _change(
        screen,
        state,
        'param:bssid',
        '02:00:00:00:00:01',
      );
      expect(_find(valid.screen!.root, 'dos.start')!.props['enabled'], isTrue);
    });

    test('tras finalizar exige Nueva prueba antes de reiniciar', () async {
      final screen = DosUiScreen(
        service: _FakeDosService(_capabilities()),
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);
      await _change(screen, state, 'technique', 'arp_flood');
      await _change(screen, state, 'target', '192.168.1.2');

      state.phase = DosUiPhase.finished;
      final root = screen.build(state).root;
      expect(_find(root, 'dos.start')!.props['enabled'], isFalse);
      expect(_find(root, 'dos.reset'), isNotNull);
      expect(_find(root, 'dos-ack-required'), isNotNull);

      final pressed = await _press(screen, state);
      expect(
        _find(pressed.screen!.root, 'dos-error')!.props['message'],
        contains('Nueva prueba'),
      );
    });

    test('un probe fallido permite reintentar y reinicializa', () async {
      final service = _FakeDosService(_capabilities(), capabilityFailures: 1);
      final screen = DosUiScreen(
        service: service,
        catalog: const DosTechniqueCatalog(),
      );
      final state = screen.createState() as DosUiState;
      await screen.initialize(state);

      expect(state.phase, DosUiPhase.failed);
      expect(state.capabilities, isNull);
      final root = screen.build(state).root;
      expect(_find(root, 'dos.start')!.props['enabled'], isTrue);
      expect(_find(root, 'dos-ack-required'), isNull);
      expect(_find(root, 'dos.reset'), isNull);

      final retried = await _press(screen, state);
      expect(state.phase, DosUiPhase.configuring);
      expect(state.capabilities, isNotNull);
      expect(_find(retried.screen!.root, 'dos-error'), isNull);
    });
  });
}
