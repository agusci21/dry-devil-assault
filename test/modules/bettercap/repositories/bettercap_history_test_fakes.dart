import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Store en memoria que imita las claves `run_<id>` y `config` de Hive.
final class FakeBettercapStore implements IBettercapStore {
  final Map<String, Map<String, dynamic>> runs =
      <String, Map<String, dynamic>>{};
  Map<String, dynamic>? settings;

  Object? readRunsError;
  Object? writeRunError;
  Object? deleteRunError;
  Object? readSettingsError;
  Object? writeSettingsError;

  int readRunsCalls = 0;
  int writeRunCalls = 0;
  int deleteRunCalls = 0;
  int readSettingsCalls = 0;
  int writeSettingsCalls = 0;

  @override
  Future<void> writeRun(Map<String, dynamic> run) async {
    writeRunCalls++;
    if (writeRunError != null) throw writeRunError!;
    runs['run_${run['id']}'] = run;
  }

  @override
  Future<List<Map<String, dynamic>>> readRuns() async {
    readRunsCalls++;
    if (readRunsError != null) throw readRunsError!;
    return runs.values.toList();
  }

  @override
  Future<void> deleteRun(String id) async {
    deleteRunCalls++;
    if (deleteRunError != null) throw deleteRunError!;
    runs.remove(id.startsWith('run_') ? id : 'run_$id');
  }

  @override
  Future<Map<String, dynamic>?> readSettings() async {
    readSettingsCalls++;
    if (readSettingsError != null) throw readSettingsError!;
    return settings;
  }

  @override
  Future<void> writeSettings(Map<String, dynamic> value) async {
    writeSettingsCalls++;
    if (writeSettingsError != null) throw writeSettingsError!;
    settings = value;
  }
}

/// Ejecución válida y determinista para los tests.
BettercapRun sampleRun({
  String id = '20261030-120000-abcd',
  DateTime? startedAt,
  String interfaceName = 'eth0',
  int durationSeconds = 300,
  String? exportPath,
}) {
  final start = startedAt ?? DateTime.utc(2026, 10, 30, 12);
  return BettercapRun(
    id: id,
    startedAt: start,
    endedAt: start.add(Duration(seconds: durationSeconds)),
    interfaceName: interfaceName,
    targets: const [
      BettercapRunTarget(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '192.168.1.20',
        hostname: 'host-20',
      ),
    ],
    techniques: const {
      BettercapTechnique.arpSpoof,
      BettercapTechnique.httpsProxy,
    },
    durationSeconds: durationSeconds,
    reason: BettercapStopReason.timeout,
    result: BettercapRunResult.stopped,
    eventCounts: const {'endpoint.new': 3, 'net.sniff': 2},
    exportPath: exportPath,
  );
}
