import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

/// DoS use cases shared by the local UI, SDUI and the control API.
///
/// The contract is intentionally backend-agnostic: a real implementation can
/// wrap system binaries while the UI phase uses an in-memory simulation.
abstract interface class IDosService {
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  );

  Future<StartDosAttackOutput> start(StartDosAttackInput input);

  Future<StopDosAttackOutput> stop(StopDosAttackInput input);

  /// Most recent runs first, capped at [limit].
  Future<List<DosRunRecord>> history({int limit = 20});

  /// Live session events (started, log lines, finished).
  Stream<DosSessionEvent> get events;

  /// Currently running session, if any.
  DosSession? get activeSession;
}
