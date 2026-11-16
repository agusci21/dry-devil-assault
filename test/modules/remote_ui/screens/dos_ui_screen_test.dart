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
  _FakeDosService(this.capabilities);

  final DosCapabilities capabilities;
  int startCalls = 0;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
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
  });
}
