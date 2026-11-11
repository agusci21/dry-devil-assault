import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';

import '../../nmap/nmap_fixtures.dart';
import '../../nmap/nmap_test_helpers.dart';

final class _FakeRunService implements INmapRunService {
  _FakeRunService(this.output);

  final RunNmapScanOutput output;
  RunNmapScanInput? lastInput;
  int cancelCalls = 0;
  bool _running = false;

  @override
  bool get isRunning => _running;

  @override
  Future<RunNmapScanOutput> run(RunNmapScanInput input) async {
    lastInput = input;
    _running = true;
    return output;
  }

  @override
  void cancel() {
    cancelCalls++;
  }
}

void main() {
  group('NmapUiScreen', () {
    test('muestra el tiempo límite y libera isBusy', () async {
      final report = sampleScanReport();
      final runService = _FakeRunService(
        RunNmapScanSuccess(
          report: report,
          record: sampleScanRecord(report: report),
          exitCode: 130,
          timedOut: true,
        ),
      );
      final screen = NmapUiScreen(
        builder: FakeNmapCommandBuilder(BuildNmapCommandSuccess(fakeCommand())),
        runService: runService,
      );
      final state = screen.createState() as NmapUiState;
      state.step = NmapStep.confirm;

      final emitted = <UiScreen>[];
      final context = UiScreenContext(
        emitPatches: (_) {},
        emitScreen: emitted.add,
      );

      await screen.reduce(
        state,
        const UiEvent(node: 'scan.start', event: 'press'),
        context,
      );
      await pumpEventQueue();

      expect(runService.lastInput?.timeout, const Duration(minutes: 2));
      expect(screen.isBusy(state), isFalse);

      final alert = _findAlert(screen.build(state).root, 'timeout-alert');
      expect(alert, isNotNull);
      expect(alert!.props['severity'], 'warning');
      expect(
        alert.props['message'],
        'Sin actividad: se abortó el escaneo y se conserva el reporte parcial.',
      );

      final emittedAlert = _findAlert(emitted.last.root, 'timeout-alert');
      expect(emittedAlert, isNotNull);
    });
  });
}

UiNode? _findAlert(UiNode node, String id) {
  if (node.id == id && node.type == 'alert') return node;
  for (final child in node.children) {
    final found = _findAlert(child, id);
    if (found != null) return found;
  }
  return null;
}
