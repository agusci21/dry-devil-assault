import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_control.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/vuln_command_builder.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_cli_step_runner.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_output_parser.dart';

void main() {
  const target = VulnTarget([192, 168, 1, 10]);
  const context = VulnScanContext(
    scanPortsText: '8082',
    webPortsText: '8082',
    scanPorts: [8082],
    webPorts: [8082],
    webUrls: ['http://192.168.1.10:8082/'],
  );

  test('Naabu ejecuta y parsea puertos', () async {
    final runner = VulnCliStepRunner(
      processRunner: _FakeProcessRunner(
        stdout: '{"host":"192.168.1.10","port":8082}\n',
      ),
      commandBuilder: const VulnCommandBuilder(),
      parser: const VulnOutputParser(nmapParser: NmapReportParser()),
    );
    final execution = await runner.run(
      tool: VulnDetectionTool.naabu,
      target: target,
      context: context,
      control: VulnStepControl(),
      onLog: (_) {},
    );
    expect(execution.error, isNull);
    expect(execution.result.openPorts, [8082]);
  });

  test('Nikto lee el JSON temporal y mapea el hallazgo', () async {
    final runner = VulnCliStepRunner(
      processRunner: _FakeProcessRunner(
        writeJson: true,
        json:
            '{"host":"192.168.1.10","port":8082,"banner":"Apache/2.2.8",'
            '"items":[{"id":"999957","msg":"X-Frame-Options header is not '
            'present.","uri":"/"}]}',
      ),
      commandBuilder: const VulnCommandBuilder(),
      parser: const VulnOutputParser(nmapParser: NmapReportParser()),
    );
    final execution = await runner.run(
      tool: VulnDetectionTool.nikto,
      target: target,
      context: context,
      control: VulnStepControl(),
      onLog: (_) {},
    );
    expect(execution.error, isNull);
    expect(execution.result.findings, hasLength(1));
    expect(execution.result.webPages, hasLength(1));
  });
}

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner({
    this.stdout = '',
    this.writeJson = false,
    this.json = '',
  });

  final String stdout;
  final bool writeJson;
  final String json;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    return const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    if (writeJson) {
      final index = arguments.indexOf('-output');
      final path = index >= 0 ? arguments[index + 1] : null;
      if (path != null) {
        File(path).writeAsStringSync(json);
      }
    }
    return _FakeHandle(stdout);
  }
}

final class _FakeHandle implements IProcessHandle {
  _FakeHandle(String output)
    : stdoutLines = output.isEmpty
          ? const Stream<String>.empty()
          : Stream<String>.fromIterable(output.split('\n'));

  @override
  final Stream<String> stdoutLines;

  @override
  Stream<String> get stderrLines => const Stream<String>.empty();

  @override
  Future<int> get exitCode => Future<int>.value(0);

  @override
  int? get pid => null;

  @override
  void interrupt() {}

  @override
  void kill() {}

  @override
  void forceKill() {}

  @override
  void pause() {}

  @override
  void resume() {}
}
