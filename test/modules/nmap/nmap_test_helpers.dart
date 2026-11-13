import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/i_nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/privilege_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/start_nmap_query.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/get_nmap_history/get_nmap_history_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Fake process handle with controllable streams and exit code.
final class FakeProcessHandle implements IProcessHandle {
  final StreamController<String> stdoutController =
      StreamController<String>.broadcast();
  final StreamController<String> stderrController =
      StreamController<String>.broadcast();
  final Completer<int> exitCompleter = Completer<int>();
  int killCalls = 0;
  int interruptCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;

  /// Invoked after [interrupt] is requested (lets a test simulate SIGINT
  /// terminating the process).
  void Function()? onInterrupt;

  @override
  Stream<String> get stdoutLines => stdoutController.stream;

  @override
  Stream<String> get stderrLines => stderrController.stream;

  @override
  Future<int> get exitCode => exitCompleter.future;

  @override
  int? get pid => null;

  @override
  void interrupt() {
    interruptCalls++;
    onInterrupt?.call();
  }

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

final class FakeProcessRunner implements IProcessRunner {
  CommandResult runResult = const CommandResult(
    exitCode: 0,
    stdout: '0',
    stderr: '',
  );
  Object? runError;
  IProcessHandle? startHandle;
  Object? startError;
  int runCalls = 0;
  int startCalls = 0;
  String? lastExecutable;
  List<String>? lastArguments;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    lastExecutable = executable;
    lastArguments = arguments;
    if (runError != null) throw runError!;
    return runResult;
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    startCalls++;
    lastExecutable = executable;
    lastArguments = arguments;
    if (startError != null) throw startError!;
    return startHandle ?? FakeProcessHandle();
  }
}

final class FakeNmapRepository implements INmapRepository {
  Result<bool>? rootResult;
  Result<NmapSession>? startResult;
  int rootCalls = 0;
  int startCalls = 0;

  @override
  Future<Result<bool>> isRoot(PrivilegeQuery query) async {
    rootCalls++;
    return rootResult ?? const Success(true);
  }

  @override
  Future<Result<NmapSession>> start(StartNmapQuery query) async {
    startCalls++;
    return startResult ??
        Success(
          NmapSession(
            stdoutLines: const Stream.empty(),
            stderrLines: const Stream.empty(),
            exitCode: Future.value(0),
            stop: () {},
            reportXml: Future<String?>.value(),
          ),
        );
  }
}

final class FakeNmapService implements INmapService {
  CheckNmapPrivilegeOutput privilegeOutput = const CheckNmapPrivilegeSuccess(
    true,
  );
  StartNmapScanOutput? startOutput;
  Completer<CheckNmapPrivilegeOutput>? privilegeCompleter;
  Completer<StartNmapScanOutput>? startCompleter;
  int privilegeCalls = 0;
  int startCalls = 0;
  StartNmapScanInput? lastStartInput;

  @override
  Future<CheckNmapPrivilegeOutput> checkPrivilege(
    CheckNmapPrivilegeInput input,
  ) {
    privilegeCalls++;
    return privilegeCompleter?.future ?? Future.value(privilegeOutput);
  }

  @override
  Future<StartNmapScanOutput> start(StartNmapScanInput input) {
    startCalls++;
    lastStartInput = input;
    return startCompleter?.future ??
        Future.value(
          startOutput ??
              StartNmapScanSuccess(
                NmapSession(
                  stdoutLines: const Stream.empty(),
                  stderrLines: const Stream.empty(),
                  exitCode: Future.value(0),
                  stop: () {},
                  reportXml: Future<String?>.value(),
                ),
              ),
        );
  }
}

final class FakeNmapCommandBuilder implements INmapCommandBuilder {
  FakeNmapCommandBuilder(this.output);

  BuildNmapCommandOutput output;
  int calls = 0;

  @override
  BuildNmapCommandOutput build(BuildNmapCommandInput input) {
    calls++;
    return output;
  }
}

NmapCommand fakeCommand({bool sudo = true, NmapStep step = NmapStep.scan}) {
  return NmapCommand(
    executable: sudo ? 'sudo' : 'nmap',
    arguments: sudo
        ? const ['-n', 'nmap', '-sS', '192.168.1.1']
        : const ['-sS', '192.168.1.1'],
    tokens: [
      if (sudo) const NmapCommandToken(text: 'sudo', kind: NmapTokenKind.sudo),
      if (sudo) const NmapCommandToken(text: '-n', kind: NmapTokenKind.option),
      const NmapCommandToken(text: 'nmap', kind: NmapTokenKind.executable),
      NmapCommandToken(text: '-sS', kind: NmapTokenKind.option, step: step),
      const NmapCommandToken(
        text: '192.168.1.1',
        kind: NmapTokenKind.target,
        step: NmapStep.target,
      ),
    ],
    segments: const [
      NmapCommandSegment(title: 'sudo -n', description: 'Eleva privilegios.'),
      NmapCommandSegment(
        title: '-sS',
        description: 'TCP SYN.',
        step: NmapStep.scan,
      ),
      NmapCommandSegment(
        title: '192.168.1.1',
        description: 'Objetivo.',
        step: NmapStep.target,
      ),
    ],
    summary: 'Escaneo TCP SYN sobre 192.168.1.1.',
    isSudo: sudo,
    targets: const ['192.168.1.1'],
  );
}

NmapSession fakeSession(
  FakeProcessHandle handle, {
  Future<String?>? reportXml,
}) {
  return NmapSession(
    stdoutLines: handle.stdoutLines,
    stderrLines: handle.stderrLines,
    exitCode: handle.exitCode,
    stop: handle.kill,
    interrupt: handle.interrupt,
    reportXml: reportXml ?? Future<String?>.value(),
  );
}

final class FakeNmapReportParser implements INmapReportParser {
  ParseNmapReportOutput output = const ParseNmapReportFailed(GenericError());
  int calls = 0;
  String? lastXml;

  @override
  ParseNmapReportOutput parse(ParseNmapReportInput input) {
    calls++;
    lastXml = input.xml;
    return output;
  }
}

final class FakeNmapXmlOutput implements INmapXmlOutput {
  FakeNmapXmlOutput({
    this.path = '/tmp/dry_devil_fake_report.xml',
    this.contents,
  });

  @override
  final String path;
  String? contents;
  Object? readError;
  int readCalls = 0;

  @override
  Future<String?> readAndDelete() async {
    readCalls++;
    if (readError != null) throw readError!;
    return contents;
  }
}

final class FakeNmapXmlOutputFactory implements INmapXmlOutputFactory {
  FakeNmapXmlOutput? output;
  Object? createError;
  int createCalls = 0;

  @override
  Future<INmapXmlOutput> create() async {
    createCalls++;
    if (createError != null) throw createError!;
    return output ??= FakeNmapXmlOutput();
  }
}

final class FakeNmapHistoryService implements INmapHistoryService {
  SaveNmapScanOutput saveOutput = const SaveNmapScanSuccess();
  GetNmapHistoryOutput historyOutput = const GetNmapHistorySuccess([]);
  Completer<SaveNmapScanOutput>? saveCompleter;
  Completer<GetNmapHistoryOutput>? historyCompleter;
  Object? saveError;
  int saveCalls = 0;
  int loadCalls = 0;
  NmapScanRecord? lastRecord;

  @override
  Future<SaveNmapScanOutput> save(SaveNmapScanInput input) {
    saveCalls++;
    lastRecord = input.record;
    final error = saveError;
    if (error != null) throw error;
    return saveCompleter?.future ?? Future.value(saveOutput);
  }

  @override
  Future<GetNmapHistoryOutput> load(GetNmapHistoryInput input) {
    loadCalls++;
    return historyCompleter?.future ?? Future.value(historyOutput);
  }
}

const CouldNotExecute fakeFailure = CouldNotExecute(
  'fake_failure',
  details: 'fallo simulado',
);
