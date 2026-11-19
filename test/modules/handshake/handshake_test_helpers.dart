import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/i_load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/input/load_network_activity_input.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/i_handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';
import 'package:dry_devil/modules/handshake/services/handshake/i_handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/i_handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';

const HcxToolInfo hcx6ToolInfo = HcxToolInfo(
  version: HcxVersion.v6,
  dumpToolVersion: 'hcxdumptool 6.2.7',
  convertToolVersion: 'hcxpcapngtool 6.2.7',
);

const HcxToolInfo hcx7ToolInfo = HcxToolInfo(
  version: HcxVersion.v7,
  dumpToolVersion: 'hcxdumptool 7.0.1',
  convertToolVersion: 'hcxpcapngtool 7.0.1',
);

/// HCX 6.x only (no airmon-ng/airodump-ng).
const HandshakeToolInfo hcx6OnlyToolInfo = HandshakeToolInfo(
  hcx: hcx6ToolInfo,
  convertToolVersion: 'hcxpcapngtool 6.2.7',
  airmonAvailable: false,
  airodumpAvailable: false,
  availableBackends: [HandshakeBackend.hcx6],
);

/// HCX 7.x only (no airmon-ng/airodump-ng).
const HandshakeToolInfo hcxOnlyToolInfo = HandshakeToolInfo(
  hcx: hcx7ToolInfo,
  convertToolVersion: 'hcxpcapngtool 7.0.1',
  airmonAvailable: false,
  airodumpAvailable: false,
  availableBackends: [HandshakeBackend.hcx7],
);

/// airmon-ng + airodump-ng only (no hcxdumptool).
const HandshakeToolInfo airOnlyToolInfo = HandshakeToolInfo(
  convertToolVersion: 'hcxpcapngtool 7.0.1',
  airmonAvailable: true,
  airodumpAvailable: true,
  availableBackends: [HandshakeBackend.airmon],
);

/// Both HCX 7.x and airmon installed; hcx is preferred.
const HandshakeToolInfo defaultToolInfo = HandshakeToolInfo(
  hcx: hcx7ToolInfo,
  convertToolVersion: 'hcxpcapngtool 7.0.1',
  airmonAvailable: true,
  airodumpAvailable: true,
  availableBackends: [HandshakeBackend.hcx7, HandshakeBackend.airmon],
);

/// No capture backend available.
const HandshakeToolInfo noneToolInfo = HandshakeToolInfo(
  convertToolVersion: 'hcxpcapngtool 7.0.1',
  airmonAvailable: false,
  airodumpAvailable: false,
  availableBackends: [],
);

const HandshakeBackend defaultBackend = HandshakeBackend.hcx7;

/// All backends, in the same order as the enum.
const List<HandshakeBackend> allBackends = [
  HandshakeBackend.hcx6,
  HandshakeBackend.hcx7,
  HandshakeBackend.airmon,
];

const WirelessInterface defaultInterface = WirelessInterface(
  name: 'wlan1',
  phy: 0,
  type: 'managed',
  channel: 6,
  frequencyMhz: 2437,
  monitorSupported: true,
);

final class FakeHandshakeService implements IHandshakeService {
  CheckHandshakeEnvironmentOutput environmentOutput =
      const CheckHandshakeEnvironmentSuccess(
        toolInfo: defaultToolInfo,
        isRoot: true,
      );
  ListWirelessInterfacesOutput interfacesOutput =
      const ListWirelessInterfacesSuccess([defaultInterface]);
  ScanAccessPointsOutput? scanOutput;
  StartHandshakeCaptureOutput? captureOutput;
  Completer<ScanAccessPointsOutput>? scanCompleter;
  Completer<StartHandshakeCaptureOutput>? captureCompleter;
  Completer<RestoreManagedInterfaceOutput>? restoreCompleter;
  FinishHandshakeCaptureOutput finishOutput =
      const FinishHandshakeCaptureSuccess(HandshakeConversion.empty());
  RestoreManagedInterfaceOutput restoreOutput =
      const RestoreManagedInterfaceSuccess(
        InterfaceRestoreResult(wasMonitor: true),
      );

  int environmentCalls = 0;
  int interfaceCalls = 0;
  int scanCalls = 0;
  int startCalls = 0;
  int finishCalls = 0;
  int restoreCalls = 0;

  ScanAccessPointsInput? lastScanInput;
  StartHandshakeCaptureInput? lastStartInput;
  FinishHandshakeCaptureInput? lastFinishInput;
  RestoreManagedInterfaceInput? lastRestoreInput;

  @override
  Future<CheckHandshakeEnvironmentOutput> checkEnvironment(
    CheckHandshakeEnvironmentInput input,
  ) async {
    environmentCalls++;
    return environmentOutput;
  }

  @override
  Future<ListWirelessInterfacesOutput> listInterfaces(
    ListWirelessInterfacesInput input,
  ) async {
    interfaceCalls++;
    return interfacesOutput;
  }

  @override
  Future<ScanAccessPointsOutput> scanAccessPoints(
    ScanAccessPointsInput input,
  ) async {
    scanCalls++;
    lastScanInput = input;
    if (scanCompleter != null) return scanCompleter!.future;
    return scanOutput ?? const ScanAccessPointsFailed(GenericError());
  }

  @override
  Future<StartHandshakeCaptureOutput> startCapture(
    StartHandshakeCaptureInput input,
  ) async {
    startCalls++;
    lastStartInput = input;
    if (captureCompleter != null) return captureCompleter!.future;
    return captureOutput ?? const StartHandshakeCaptureFailed(GenericError());
  }

  @override
  Future<FinishHandshakeCaptureOutput> finishCapture(
    FinishHandshakeCaptureInput input,
  ) async {
    finishCalls++;
    lastFinishInput = input;
    return finishOutput;
  }

  @override
  Future<RestoreManagedInterfaceOutput> restoreManagedInterface(
    RestoreManagedInterfaceInput input,
  ) async {
    restoreCalls++;
    lastRestoreInput = input;
    if (restoreCompleter != null) return restoreCompleter!.future;
    return restoreOutput;
  }
}

final class FakeHandshakeHistoryService implements IHandshakeHistoryService {
  SaveHandshakeCaptureOutput saveOutput = const SaveHandshakeCaptureSuccess();
  GetHandshakeHistoryOutput loadOutput = const GetHandshakeHistorySuccess([]);

  int saveCalls = 0;
  int loadCalls = 0;
  SaveHandshakeCaptureInput? lastSaveInput;

  @override
  Future<SaveHandshakeCaptureOutput> save(
    SaveHandshakeCaptureInput input,
  ) async {
    saveCalls++;
    lastSaveInput = input;
    return saveOutput;
  }

  @override
  Future<GetHandshakeHistoryOutput> load(GetHandshakeHistoryInput input) async {
    loadCalls++;
    return loadOutput;
  }
}

final class FakeLoadNetworkActivityUseCase
    implements ILoadNetworkActivityUseCase {
  NetworkActivityIndex index = const NetworkActivityIndex();
  int calls = 0;

  @override
  Future<LoadNetworkActivityOutput> execute(
    LoadNetworkActivityInput input,
  ) async {
    calls++;
    return LoadNetworkActivitySuccess(index);
  }
}

final class FakeHandshakeRepository implements IHandshakeRepository {
  Result<HandshakeToolInfo> environmentResult = const Success(defaultToolInfo);
  Result<bool> rootResult = const Success(true);
  Result<List<WirelessInterface>> interfacesResult = const Success([
    defaultInterface,
  ]);
  Result<HandshakeScanSession>? scanResult;
  Result<HandshakeSession>? captureResult;
  Result<HandshakeConversion> conversionResult = const Success(
    HandshakeConversion.empty(),
  );
  Result<InterfaceRestoreResult> restoreResult = const Success(
    InterfaceRestoreResult(wasMonitor: true),
  );

  int detectCalls = 0;
  int rootCalls = 0;
  int interfaceCalls = 0;
  int scanCalls = 0;
  int captureCalls = 0;
  int finishCalls = 0;
  int restoreCalls = 0;

  StartHandshakeScanQuery? lastScanQuery;
  StartHandshakeCaptureQuery? lastCaptureQuery;
  FinishHandshakeCaptureQuery? lastFinishQuery;
  RestoreManagedInterfaceQuery? lastRestoreQuery;

  @override
  Future<Result<HandshakeToolInfo>> detectEnvironment() async {
    detectCalls++;
    return environmentResult;
  }

  @override
  Future<Result<bool>> isRoot() async {
    rootCalls++;
    return rootResult;
  }

  @override
  Future<Result<List<WirelessInterface>>> listInterfaces() async {
    interfaceCalls++;
    return interfacesResult;
  }

  @override
  Future<Result<HandshakeScanSession>> startScan(
    StartHandshakeScanQuery query,
  ) async {
    scanCalls++;
    lastScanQuery = query;
    return scanResult ?? const Failure(GenericError());
  }

  @override
  Future<Result<HandshakeSession>> startCapture(
    StartHandshakeCaptureQuery query,
  ) async {
    captureCalls++;
    lastCaptureQuery = query;
    return captureResult ?? const Failure(GenericError());
  }

  @override
  Future<Result<HandshakeConversion>> finishCapture(
    FinishHandshakeCaptureQuery query,
  ) async {
    finishCalls++;
    lastFinishQuery = query;
    return conversionResult;
  }

  @override
  Future<Result<InterfaceRestoreResult>> restoreManagedInterface(
    RestoreManagedInterfaceQuery query,
  ) async {
    restoreCalls++;
    lastRestoreQuery = query;
    return restoreResult;
  }
}

final class FakeHandshakeHistoryRepository
    implements IHandshakeHistoryRepository {
  Result<bool> saveResult = const Success(true);
  Result<List<HandshakeRecord>> loadResult = const Success([]);
  int saveCalls = 0;
  int loadCalls = 0;

  @override
  Future<Result<bool>> save(SaveHandshakeCaptureCommand command) async {
    saveCalls++;
    return saveResult;
  }

  @override
  Future<Result<List<HandshakeRecord>>> findAll(
    FindAllHandshakeCapturesQuery query,
  ) async {
    loadCalls++;
    return loadResult;
  }
}

final class FakeHcxCaptureFiles implements IHcxCaptureFiles {
  HcxCaptureFilesPaths paths = const HcxCaptureFilesPaths(
    pcapngPath: '/tmp/capture.pcapng',
    hashPath: '/tmp/capture.hc22000',
  );
  final Map<String, List<String>> files = {};
  final Map<String, String> copiedFiles = {};
  final Set<String> deleted = {};
  Object? prepareError;
  Object? deleteError;
  Object? copyError;

  @override
  Future<HcxCaptureFilesPaths> prepare(String captureId) async {
    if (prepareError != null) throw prepareError!;
    return paths;
  }

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<List<String>> readLines(String path) async => files[path] ?? const [];

  @override
  Future<void> writeLines(String path, List<String> lines) async {
    files[path] = List<String>.from(lines);
  }

  @override
  Future<void> copyInto(String sourcePath, String destPath) async {
    if (copyError != null) throw copyError!;
    copiedFiles[destPath] = sourcePath;
  }

  @override
  Future<void> deleteFile(String path) async {
    if (deleteError != null) throw deleteError!;
    deleted.add(path);
    files.remove(path);
  }
}

/// One `run`/`start` invocation recorded by [QueuedProcessRunner].
final class ProcessInvocation {
  const ProcessInvocation({
    required this.executable,
    required this.arguments,
    required this.started,
  });

  final String executable;
  final List<String> arguments;
  final bool started;

  @override
  String toString() =>
      '${started ? 'start' : 'run'} $executable ${arguments.join(' ')}';
}

final class QueuedProcessRunner implements IProcessRunner {
  final List<CommandResult> runResults = [];
  final List<IProcessHandle> startHandles = [];
  final List<ProcessInvocation> invocations = [];
  Object? runError;
  Object? startError;
  final List<Object?> startErrors = [];
  final Set<String> throwingExecutables = <String>{};
  int runCalls = 0;
  int startCalls = 0;
  String? lastExecutable;
  List<String>? lastArguments;

  /// Invocations of [executable], in call order.
  List<ProcessInvocation> called(String executable) => [
    for (final invocation in invocations)
      if (invocation.executable == executable) invocation,
  ];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    lastExecutable = executable;
    lastArguments = arguments;
    invocations.add(
      ProcessInvocation(
        executable: executable,
        arguments: List<String>.from(arguments),
        started: false,
      ),
    );
    if (runError != null) throw runError!;
    if (throwingExecutables.contains(executable)) {
      throw StateError('missing $executable');
    }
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
    lastExecutable = executable;
    lastArguments = arguments;
    invocations.add(
      ProcessInvocation(
        executable: executable,
        arguments: List<String>.from(arguments),
        started: true,
      ),
    );
    if (startError != null) throw startError!;
    if (startErrors.isNotEmpty) {
      final error = startErrors.removeAt(0);
      if (error != null) throw error;
    }
    if (startHandles.isEmpty) return FakeProcessHandle();
    return startHandles.removeAt(0);
  }
}

final class FakeProcessHandle implements IProcessHandle {
  final StreamController<String> stdoutController =
      StreamController<String>.broadcast();
  final StreamController<String> stderrController =
      StreamController<String>.broadcast();
  final Completer<int> exitCompleter = Completer<int>();
  int killCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;

  @override
  Stream<String> get stdoutLines => stdoutController.stream;

  @override
  Stream<String> get stderrLines => stderrController.stream;

  @override
  Future<int> get exitCode => exitCompleter.future;

  @override
  int? get pid => null;

  @override
  void interrupt() => kill();

  @override
  void kill() => killCalls++;

  @override
  void forceKill() {}

  @override
  void pause() => pauseCalls++;

  @override
  void resume() => resumeCalls++;

  void emitStdout(String line) => stdoutController.add(line);

  void emitStderr(String line) => stderrController.add(line);

  Future<void> finish(int code) async {
    if (!stdoutController.isClosed) await stdoutController.close();
    if (!stderrController.isClosed) await stderrController.close();
    if (!exitCompleter.isCompleted) exitCompleter.complete(code);
  }
}

HandshakeScanSession scanSessionFrom(
  FakeProcessHandle handle, {
  List<WifiAccessPoint> accessPoints = const [],
  WirelessInterfaceMode mode = WirelessInterfaceMode.monitor,
}) => HandshakeScanSession(
  stdoutLines: handle.stdoutLines,
  stderrLines: handle.stderrLines,
  exitCode: handle.exitCode,
  stop: handle.kill,
  accessPoints: accessPoints,
  mode: mode,
);

HandshakeSession captureSessionFrom(
  FakeProcessHandle handle, {
  String pcapngPath = '/tmp/capture.pcapng',
  String hashPath = '/tmp/capture.hc22000',
  String? monitorInterface,
  Stream<HandshakeConversion>? liveHashes,
}) => HandshakeSession(
  pcapngPath: pcapngPath,
  hashPath: hashPath,
  stdoutLines: handle.stdoutLines,
  stderrLines: handle.stderrLines,
  exitCode: handle.exitCode,
  stop: handle.kill,
  monitorInterface: monitorInterface,
  liveHashes: liveHashes,
);

const WifiAccessPoint targetAccessPoint = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
);

const WifiAccessPoint secondTargetAccessPoint = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:02',
  ssid: 'MiRed 5G',
  channel: 36,
  frequencyMhz: 5180,
  signalDbm: -60,
);

HandshakeConfig targetedConfig({
  String interfaceName = 'wlan1',
  bool passive = true,
  bool stopAfterFirstHandshake = true,
  int durationMinutes = 0,
}) => HandshakeConfig(
  interfaceName: interfaceName,
  targets: const [targetAccessPoint],
  passive: passive,
  stopAfterFirstHandshake: stopAfterFirstHandshake,
  durationMinutes: durationMinutes,
);

/// Multi-target capture used to exercise the airmon global/multi paths.
HandshakeConfig multiTargetConfig({
  String interfaceName = 'wlan1',
  bool passive = true,
  bool stopAfterFirstHandshake = true,
  int durationMinutes = 0,
}) => HandshakeConfig(
  interfaceName: interfaceName,
  targets: const [targetAccessPoint, secondTargetAccessPoint],
  passive: passive,
  stopAfterFirstHandshake: stopAfterFirstHandshake,
  durationMinutes: durationMinutes,
);

/// Global capture: no selected access point.
HandshakeConfig globalConfig({
  String interfaceName = 'wlan1',
  bool passive = true,
  bool stopAfterFirstHandshake = true,
  int durationMinutes = 0,
}) => HandshakeConfig(
  interfaceName: interfaceName,
  passive: passive,
  stopAfterFirstHandshake: stopAfterFirstHandshake,
  durationMinutes: durationMinutes,
);
