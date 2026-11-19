import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/storage/i_hashcat_job_store.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_ticker.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/i_hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_output.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

export 'package:flutter_test/flutter_test.dart' show pumpEventQueue;

/// Salida representativa de `hashcat -I` con un dispositivo.
const String hashcatDeviceListOutput = '''
OpenCL Info:
============

OpenCL Platform ID #1
  Vendor..: NVIDIA Corporation
  Name....: NVIDIA CUDA
  Version.: OpenCL 1.2

  Backend Device ID #1
    Type...........: GPU
    Vendor.ID......: 32
    Vendor.........: NVIDIA Corporation
    Name...........: GeForce GTX 1050
    Version........: 1.0
    Memory.Total...: 4096 MB
''';

final DateTime defaultNow = DateTime.utc(2026, 1, 1, 10);

/// Un `run`/`start` registrado por [FakeProcessRunner].
final class FakeProcessInvocation {
  const FakeProcessInvocation({
    required this.executable,
    required this.arguments,
    required this.started,
  });

  final String executable;
  final List<String> arguments;
  final bool started;
}

final class FakeProcessRunner implements IProcessRunner {
  final List<CommandResult> runResults = [];
  final List<FakeProcessHandle> startHandles = [];
  final List<FakeProcessInvocation> invocations = [];
  Object? runError;
  Object? startError;
  FakeProcessHandle? lastHandle;
  int runCalls = 0;
  int startCalls = 0;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    invocations.add(
      FakeProcessInvocation(
        executable: executable,
        arguments: List<String>.from(arguments),
        started: false,
      ),
    );
    if (runError != null) throw runError!;
    if (runResults.isEmpty) {
      return const CommandResult(exitCode: 0, stdout: '', stderr: '');
    }
    return runResults.removeAt(0);
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    startCalls++;
    invocations.add(
      FakeProcessInvocation(
        executable: executable,
        arguments: List<String>.from(arguments),
        started: true,
      ),
    );
    if (startError != null) throw startError!;
    final handle = startHandles.isEmpty
        ? FakeProcessHandle()
        : startHandles.removeAt(0);
    lastHandle = handle;
    return handle;
  }

  List<FakeProcessInvocation> started() => [
    for (final invocation in invocations)
      if (invocation.started) invocation,
  ];

  List<FakeProcessInvocation> ran() => [
    for (final invocation in invocations)
      if (!invocation.started) invocation,
  ];
}

final class FakeProcessHandle implements IProcessHandle {
  final StreamController<String> stdoutController = StreamController<String>();
  final StreamController<String> stderrController = StreamController<String>();
  final Completer<int> exitCompleter = Completer<int>();
  int pauseCalls = 0;
  int resumeCalls = 0;
  int interruptCalls = 0;
  int killCalls = 0;

  @override
  Stream<String> get stdoutLines => stdoutController.stream;

  @override
  Stream<String> get stderrLines => stderrController.stream;

  @override
  Future<int> get exitCode => exitCompleter.future;

  @override
  int? get pid => null;

  @override
  void pause() => pauseCalls++;

  @override
  void resume() => resumeCalls++;

  @override
  void interrupt() => interruptCalls++;

  @override
  void kill() => killCalls++;

  @override
  void forceKill() {}

  void emitStdout(String line) => stdoutController.add(line);

  void emitStderr(String line) => stderrController.add(line);

  void completeExit(int code) {
    if (!exitCompleter.isCompleted) exitCompleter.complete(code);
  }

  void failExit(Object error) {
    if (!exitCompleter.isCompleted) exitCompleter.completeError(error);
  }

  /// Cierra los streams y completa el código de salida.
  Future<void> finish(int code) async {
    if (!stdoutController.isClosed) unawaited(stdoutController.close());
    if (!stderrController.isClosed) unawaited(stderrController.close());
    completeExit(code);
  }
}

final class FakeHashcatFiles implements IHashcatFiles {
  final Map<String, String> files = {};
  final Set<String> deletedJobs = {};
  final List<String> prepared = [];
  Object? prepareError;
  Object? existsError;
  Object? readError;
  Object? writeError;
  Object? deleteError;

  HashcatJobPaths pathsFor(String jobId) {
    return HashcatJobPaths(
      jobId: jobId,
      directoryPath: '/jobs/$jobId',
      restoreFilePath: '/jobs/$jobId/restore',
      potfilePath: '/jobs/$jobId/hashcat.potfile',
      outfilePath: '/jobs/$jobId/found.txt',
      ssidWordlistPath: '/jobs/$jobId/ssid_candidates.txt',
      logPath: '/jobs/$jobId/hashcat.log',
    );
  }

  @override
  Future<HashcatJobPaths> prepare(String jobId) async {
    if (prepareError != null) throw prepareError!;
    prepared.add(jobId);
    return pathsFor(jobId);
  }

  @override
  Future<Directory> resourcesRoot() async => Directory('/tmp/dry_devil');

  @override
  Future<bool> exists(String path) async {
    if (existsError != null) throw existsError!;
    return files.containsKey(path);
  }

  @override
  Future<String> readText(String path) async {
    if (readError != null) throw readError!;
    return files[path] ?? '';
  }

  @override
  Future<void> writeText(String path, String content) async {
    if (writeError != null) throw writeError!;
    files[path] = content;
  }

  @override
  Future<void> deleteJob(String jobId) async {
    if (deleteError != null) throw deleteError!;
    deletedJobs.add(jobId);
  }
}

final class FakeHashcatResources implements IHashcatResources {
  List<HashcatWordlist> wordlists = const [];
  final List<List<String>> syncCalls = [];
  String? lastCustomDirectory;
  String? lastSsidJobId;
  List<String>? lastSsidCandidates;
  Object? listError;
  Object? syncError;
  Object? writeError;

  @override
  Future<List<HashcatWordlist>> listWordlists({String? customDirectory}) async {
    lastCustomDirectory = customDirectory;
    if (listError != null) throw listError!;
    return wordlists;
  }

  @override
  Future<List<String>> syncRules(List<String> fileNames) async {
    if (syncError != null) throw syncError!;
    syncCalls.add(List<String>.from(fileNames));
    return [for (final fileName in fileNames) '/rules/$fileName'];
  }

  @override
  Future<String> writeSsidWordlist(
    String jobId,
    List<String> candidates,
  ) async {
    if (writeError != null) throw writeError!;
    lastSsidJobId = jobId;
    lastSsidCandidates = List<String>.from(candidates);
    return '/jobs/$jobId/ssid_candidates.txt';
  }
}

final class FakeHashcatJobStore implements IHashcatJobStore {
  final Map<String, Map<String, dynamic>> documents = {};
  List<Map<String, dynamic>>? readAllResult;
  Object? readError;
  Object? writeError;
  Object? deleteError;
  int readCalls = 0;
  int writeCalls = 0;
  int deleteCalls = 0;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    writeCalls++;
    if (writeError != null) throw writeError!;
    documents[key] = Map<String, dynamic>.from(value);
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async {
    readCalls++;
    if (readError != null) throw readError!;
    return readAllResult ?? documents.values.toList();
  }

  @override
  Future<void> delete(String key) async {
    deleteCalls++;
    if (deleteError != null) throw deleteError!;
    documents.remove(key);
  }
}

final class FakeSystemInfoService implements ISystemInfoService {
  GetSystemInfoOutput output = GetSystemInfoSuccess(defaultSystemInfo);
  Object? error;
  int calls = 0;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) async {
    calls++;
    if (error != null) throw error!;
    return output;
  }
}

const SystemInfo defaultSystemInfo = SystemInfo(
  hostname: 'raspberrypi',
  osName: 'Raspberry Pi OS',
  kernelVersion: '6.6.0',
  cpuModel: 'Cortex-A53',
  uptimeSeconds: 120,
  loadAverage1m: 0.1,
  loadAverage5m: 0.2,
  loadAverage15m: 0.3,
  memoryTotalBytes: 512 * 1024 * 1024,
  memoryFreeBytes: 256 * 1024 * 1024,
  memoryAvailableBytes: 300 * 1024 * 1024,
  temperatureCelsius: 54.5,
  ipAddresses: ['192.168.1.10'],
);

const HashcatDevice defaultDevice = HashcatDevice(
  backendName: 'OpenCL',
  deviceId: 1,
  type: HashcatDeviceType.cpu,
  name: 'Cortex-A53',
  vendor: 'Broadcom',
  memoryMb: 512,
);

HashcatJob buildJob({
  String id = 'job-1',
  HashcatJobStatus status = HashcatJobStatus.paused,
  DateTime? createdAt,
  DateTime? updatedAt,
  String? sessionName,
  String hashPath = '/hashes/a.hc22000',
  String wordlistPath = '/words/rockyou.txt',
  String profileId = 'balanced',
  List<String> ruleIds = const ['basic'],
  int deviceId = 1,
  HashcatDeviceType deviceType = HashcatDeviceType.cpu,
  String deviceName = 'Cortex-A53',
  bool autoPauseEnabled = false,
  int tempThresholdC = 80,
  int? exitCode,
  String? error,
  List<HashcatFinding> findings = const [],
  int progressDone = 0,
  int progressTotal = 0,
}) {
  final start = createdAt ?? defaultNow;
  return HashcatJob(
    id: id,
    createdAt: start,
    updatedAt: updatedAt ?? start,
    targetLabel: 'Casa',
    ssid: 'Casa',
    hashPath: hashPath,
    hashMode: 22000,
    profileId: profileId,
    wordlistPath: wordlistPath,
    wordlistSource: HashcatWordlistSource.system,
    ruleIds: ruleIds,
    deviceId: deviceId,
    deviceName: deviceName,
    deviceType: deviceType,
    autoPauseEnabled: autoPauseEnabled,
    tempThresholdC: tempThresholdC,
    status: status,
    progressDone: progressDone,
    progressTotal: progressTotal,
    sessionName: sessionName ?? id,
    restoreFilePath: '/jobs/$id/restore',
    potfilePath: '/jobs/$id/hashcat.potfile',
    outfilePath: '/jobs/$id/found.txt',
    exitCode: exitCode,
    error: error,
    findings: findings,
  );
}

HandshakeRecord buildHashcatRecord({
  String id = 'handshake-1',
  String? hashPath = '/hashes/b.hc22000',
  String? targetSsid = 'Vecina',
  String? targetBssid = '11:22:33:44:55:66',
  int? channel = 6,
  int hashCount = 2,
  List<HandshakeNetwork> networks = const [],
}) {
  return HandshakeRecord(
    id: id,
    interfaceName: 'wlan0',
    outcome: HandshakeOutcome.completed,
    passive: false,
    startedAt: defaultNow,
    finishedAt: defaultNow,
    duration: const Duration(seconds: 30),
    targetBssid: targetBssid,
    targetSsid: targetSsid,
    channel: channel,
    hashPath: hashPath,
    hashCount: hashCount,
    networks: networks,
  );
}

HashcatRunConfig buildConfig({
  String jobId = 'job-1',
  String hashPath = '/hashes/a.hc22000',
  String wordlistPath = '/words/rockyou.txt',
  String sessionName = 'dd_job',
  String targetLabel = 'Casa',
  String? ssid = 'Casa',
  HashcatEffortProfile profile = HashcatEffortProfile.balanced,
  List<String> ruleIds = const ['basic'],
  HashcatDevice device = defaultDevice,
  bool autoPauseEnabled = false,
  int tempThresholdC = 80,
}) {
  return HashcatRunConfig(
    hashPath: hashPath,
    hashMode: 22000,
    jobId: jobId,
    sessionName: sessionName,
    targetLabel: targetLabel,
    ssid: ssid,
    profile: profile,
    wordlistPath: wordlistPath,
    ruleIds: ruleIds,
    resolvedRulePaths: const [],
    device: device,
    autoPauseEnabled: autoPauseEnabled,
    tempThresholdC: tempThresholdC,
    workdir: '',
    restoreFilePath: '',
    potfilePath: '',
    outfilePath: '',
  );
}

final class FakeHashcatRepository implements IHashcatRepository {
  Result<List<HashcatDevice>> devicesResult = const Success(<HashcatDevice>[]);
  Result<HashcatWordlistCatalog> wordlistsResult = const Success(
    HashcatWordlistCatalog(wordlists: []),
  );
  Result<String> writeSsidResult = const Success(
    '/jobs/job-1/ssid_candidates.txt',
  );
  Result<HashcatJob>? startResult;
  Result<HashcatJob>? restoreResult;
  Result<void> controlResult = const Success<void>(null);
  Result<HashcatLiveStatus>? statusResult;
  Result<List<HashcatJob>> jobsResult = const Success(<HashcatJob>[]);
  Result<void> deleteResult = const Success<void>(null);

  int detectCalls = 0;
  int listCalls = 0;
  int writeSsidCalls = 0;
  int startCalls = 0;
  int restoreCalls = 0;
  int controlCalls = 0;
  int statusCalls = 0;
  int loadCalls = 0;
  int loadInsightsCalls = 0;
  int deleteCalls = 0;

  ListHashcatWordlistsQuery? lastListQuery;
  WriteSsidWordlistQuery? lastWriteQuery;
  StartHashcatJobCommand? lastStartCommand;
  RestoreHashcatJobCommand? lastRestoreCommand;
  HashcatJobControlCommand? lastControlCommand;
  HashcatLiveStatusQuery? lastStatusQuery;
  DeleteHashcatJobCommand? lastDeleteCommand;

  @override
  Future<Result<List<HashcatDevice>>> detectDevices() async {
    detectCalls++;
    return devicesResult;
  }

  @override
  Future<Result<HashcatWordlistCatalog>> listWordlists(
    ListHashcatWordlistsQuery query,
  ) async {
    listCalls++;
    lastListQuery = query;
    return wordlistsResult;
  }

  @override
  Future<Result<String>> writeSsidWordlist(WriteSsidWordlistQuery query) async {
    writeSsidCalls++;
    lastWriteQuery = query;
    return writeSsidResult;
  }

  @override
  Future<Result<HashcatJob>> startJob(StartHashcatJobCommand command) async {
    startCalls++;
    lastStartCommand = command;
    return startResult ?? const Failure(GenericError());
  }

  @override
  Future<Result<HashcatJob>> restoreJob(
    RestoreHashcatJobCommand command,
  ) async {
    restoreCalls++;
    lastRestoreCommand = command;
    return restoreResult ?? const Failure(GenericError());
  }

  @override
  Future<Result<void>> controlJob(HashcatJobControlCommand command) async {
    controlCalls++;
    lastControlCommand = command;
    return controlResult;
  }

  @override
  Future<Result<HashcatLiveStatus>> readStatus(
    HashcatLiveStatusQuery query,
  ) async {
    statusCalls++;
    lastStatusQuery = query;
    return statusResult ?? const Failure(GenericError());
  }

  @override
  Future<Result<List<HashcatJob>>> loadJobs(LoadHashcatJobsQuery query) async {
    loadCalls++;
    return jobsResult;
  }

  @override
  Future<Result<List<HashcatJob>>> loadJobsForInsights() async {
    loadInsightsCalls++;
    return jobsResult;
  }

  @override
  Future<Result<void>> deleteJob(DeleteHashcatJobCommand command) async {
    deleteCalls++;
    lastDeleteCommand = command;
    return deleteResult;
  }

  @override
  Future<Result<bool>> save(SaveHashcatJobCommand command) async =>
      const Success(true);
}

HashcatLiveStatus buildLiveStatus({
  String jobId = 'job-1',
  HashcatJobStatus status = HashcatJobStatus.running,
  List<HashcatConsoleLine> lines = const [],
  int fromLine = 0,
  int? nextLine,
  bool truncated = false,
  HashcatStatusSnapshot? snapshot,
  List<HashcatFinding> findings = const [],
  int? exitCode,
  bool paused = false,
}) {
  return HashcatLiveStatus(
    jobId: jobId,
    status: status,
    lines: lines,
    fromLine: fromLine,
    nextLine: nextLine ?? fromLine + lines.length,
    truncated: truncated,
    snapshot: snapshot,
    findings: findings,
    exitCode: exitCode,
    paused: paused,
  );
}

/// `IHashcatService` programable para los tests del cubit y del panel.
final class FakeHashcatService implements IHashcatService {
  DetectHashcatDevicesOutput devicesOutput = const HashcatDevicesSuccess(
    <HashcatDevice>[defaultDevice],
  );
  ListHashcatWordlistsOutput wordlistsOutput = const HashcatWordlistsSuccess(
    HashcatWordlistCatalog(wordlists: []),
  );
  WriteSsidWordlistOutput writeSsidOutput = const HashcatWordlistWriteSuccess(
    '/jobs/job-1/ssid_candidates.txt',
  );
  StartHashcatJobOutput? startOutput;
  RestoreHashcatJobOutput? restoreOutput;
  ControlHashcatJobOutput controlOutput = const HashcatControlSuccess();
  ReadHashcatStatusOutput? statusOutput;
  LoadHashcatJobsOutput jobsOutput = const HashcatJobsSuccess(<HashcatJob>[]);
  DeleteHashcatJobOutput deleteOutput = const HashcatDeleteSuccess();

  int detectCalls = 0;
  int listCalls = 0;
  int writeSsidCalls = 0;
  int startCalls = 0;
  int restoreCalls = 0;
  int controlCalls = 0;
  int statusCalls = 0;
  int loadCalls = 0;
  int deleteCalls = 0;

  /// Si no es `null`, cada método espera a que se complete.
  Completer<void>? gate;

  /// Gate específico de `controlJob`, para cerrar el cubit entre el poll y la
  /// auto-pausa térmica.
  Completer<void>? controlGate;

  Future<void> _wait() async {
    final gate = this.gate;
    if (gate != null) await gate.future;
  }

  ListHashcatWordlistsInput? lastWordlistsInput;
  WriteSsidWordlistInput? lastWriteInput;
  StartHashcatJobInput? lastStartInput;
  RestoreHashcatJobInput? lastRestoreInput;
  ControlHashcatJobInput? lastControlInput;
  ReadHashcatStatusInput? lastStatusInput;
  DeleteHashcatJobInput? lastDeleteInput;

  @override
  Future<DetectHashcatDevicesOutput> detectDevices(
    DetectHashcatDevicesInput input,
  ) async {
    detectCalls++;
    await _wait();
    return devicesOutput;
  }

  @override
  Future<ListHashcatWordlistsOutput> listWordlists(
    ListHashcatWordlistsInput input,
  ) async {
    listCalls++;
    lastWordlistsInput = input;
    await _wait();
    return wordlistsOutput;
  }

  @override
  Future<WriteSsidWordlistOutput> writeSsidWordlist(
    WriteSsidWordlistInput input,
  ) async {
    writeSsidCalls++;
    lastWriteInput = input;
    await _wait();
    return writeSsidOutput;
  }

  @override
  Future<StartHashcatJobOutput> startJob(StartHashcatJobInput input) async {
    startCalls++;
    lastStartInput = input;
    await _wait();
    return startOutput ??
        HashcatStartSuccess(buildJob(status: HashcatJobStatus.running));
  }

  @override
  Future<RestoreHashcatJobOutput> restoreJob(
    RestoreHashcatJobInput input,
  ) async {
    restoreCalls++;
    lastRestoreInput = input;
    await _wait();
    return restoreOutput ??
        HashcatRestoreSuccess(buildJob(status: HashcatJobStatus.running));
  }

  @override
  Future<ControlHashcatJobOutput> controlJob(
    ControlHashcatJobInput input,
  ) async {
    controlCalls++;
    lastControlInput = input;
    final controlGate = this.controlGate;
    if (controlGate != null) await controlGate.future;
    await _wait();
    return controlOutput;
  }

  @override
  Future<ReadHashcatStatusOutput> readStatus(
    ReadHashcatStatusInput input,
  ) async {
    statusCalls++;
    lastStatusInput = input;
    await _wait();
    return statusOutput ?? HashcatStatusSuccess(status: buildLiveStatus());
  }

  @override
  Future<LoadHashcatJobsOutput> loadJobs(LoadHashcatJobsInput input) async {
    loadCalls++;
    await _wait();
    return jobsOutput;
  }

  @override
  Future<DeleteHashcatJobOutput> deleteJob(DeleteHashcatJobInput input) async {
    deleteCalls++;
    lastDeleteInput = input;
    await _wait();
    return deleteOutput;
  }
}

/// `IHandshakeHistoryService` programable para el `load` del cubit.
final class FakeHashcatHistoryService implements IHandshakeHistoryService {
  GetHandshakeHistoryOutput loadOutput = const GetHandshakeHistorySuccess([]);

  int loadCalls = 0;

  /// Si no es `null`, `load` espera a que se complete.
  Completer<void>? gate;

  @override
  Future<SaveHandshakeCaptureOutput> save(
    SaveHandshakeCaptureInput input,
  ) async {
    return const SaveHandshakeCaptureSuccess();
  }

  @override
  Future<GetHandshakeHistoryOutput> load(GetHandshakeHistoryInput input) async {
    loadCalls++;
    final gate = this.gate;
    if (gate != null) await gate.future;
    return loadOutput;
  }
}

/// `HashcatTicker` manual: registra los cancel y expone el `onTick`.
final class ManualHashcatTicker implements HashcatTicker {
  ManualHashcatTicker(this.interval, this.onTick);

  final Duration interval;
  final void Function() onTick;
  int cancelCalls = 0;

  /// Sigue armado mientras nadie lo cancele.
  bool get isActive => cancelCalls == 0;

  @override
  void cancel() => cancelCalls++;
}

/// `HashcatTimerFactory` de test: guarda los tickers y permite dispararlos.
final class FakeHashcatTimerFactory {
  final List<ManualHashcatTicker> tickers = [];

  ManualHashcatTicker? get latest => tickers.isEmpty ? null : tickers.last;

  int get createCalls => tickers.length;

  int get cancelCalls =>
      tickers.fold(0, (total, ticker) => total + ticker.cancelCalls);

  bool get hasActive => tickers.any((ticker) => ticker.isActive);

  Duration? get interval => latest?.interval;

  HashcatTicker call(Duration interval, void Function() onTick) {
    final ticker = ManualHashcatTicker(interval, onTick);
    tickers.add(ticker);
    return ticker;
  }

  /// Dispara el último ticker y drena las microtareas del poll.
  Future<void> tick() async {
    latest?.onTick();
    await pumpEventQueue();
  }
}

/// Cubit real con servicio/historial falsos, para los widget tests.
HashcatCubit buildHashcatCubit({
  FakeHashcatService? service,
  FakeHashcatHistoryService? history,
  HashcatLaunchData? seed,
  FakeHashcatTimerFactory? timers,
}) {
  return HashcatCubit(
    service: service ?? FakeHashcatService(),
    seed: seed,
    historyService: history,
    timerFactory: (timers ?? FakeHashcatTimerFactory()).call,
    clock: () => DateTime.fromMillisecondsSinceEpoch(1234),
  );
}
