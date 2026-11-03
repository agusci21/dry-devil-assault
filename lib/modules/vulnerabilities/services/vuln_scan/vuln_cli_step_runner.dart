import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_control.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_execution.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/i_vuln_command_builder.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_output_parser.dart';

/// Ejecuta Naabu, Nuclei, Nikto, Wapiti y Nmap en streaming.
///
/// Las herramientas que escriben reporte (Nmap, Nikto, Wapiti) usan un archivo
/// temporal; Naabu y Nuclei se parsean desde stdout. Nikto/Wapiti se ejecutan
/// una vez por URL descubierta.
final class VulnCliStepRunner {
  const VulnCliStepRunner({
    required IProcessRunner processRunner,
    required IVulnCommandBuilder commandBuilder,
    required VulnOutputParser parser,
  }) : _processRunner = processRunner,
       _commandBuilder = commandBuilder,
       _parser = parser;

  final IProcessRunner _processRunner;
  final IVulnCommandBuilder _commandBuilder;
  final VulnOutputParser _parser;

  Future<VulnStepExecution> run({
    required VulnDetectionTool tool,
    required VulnTarget target,
    required VulnScanContext context,
    required VulnStepControl control,
    required void Function(String line) onLog,
    void Function(double? progress)? onProgress,
  }) async {
    if (tool == VulnDetectionTool.webProbe ||
        tool == VulnDetectionTool.openVas) {
      return const VulnStepExecution(
        error: 'La herramienta no se ejecuta por CLI.',
      );
    }

    final urls = _urlsFor(tool, target, context);
    if (urls.length > 1) {
      onLog('${tool.label}: ${urls.length} objetivos web.');
    }

    var aggregate = VulnScanResult.empty;
    String? error;
    var cancelled = false;
    var timedOut = false;

    for (var index = 0; index < urls.length; index++) {
      if (control.isCancelled) {
        cancelled = true;
        break;
      }
      final webUrl = urls.length > 1 ? urls[index] : null;
      onProgress?.call(urls.length == 1 ? null : (index + 1) / urls.length);
      if (webUrl != null) {
        onLog('Ejecutando ${tool.label} contra $webUrl…');
      } else {
        onLog('Ejecutando ${tool.label}…');
      }

      final outcome = await _runOne(
        tool: tool,
        target: target,
        context: context,
        control: control,
        webUrl: webUrl,
        onLog: onLog,
      );
      aggregate = aggregate.merge(outcome.execution.result);
      if (outcome.execution.cancelled) {
        cancelled = true;
        break;
      }
      if (outcome.execution.timedOut) {
        timedOut = true;
        error ??= outcome.execution.error;
        break;
      }
      if (outcome.execution.error != null) {
        error ??= outcome.execution.error;
        onLog('Error: ${outcome.execution.error}');
      }
    }

    final result = aggregate;
    final summary = _summary(
      tool,
      result,
      cancelled: cancelled,
      timedOut: timedOut,
    );
    onLog(summary);
    return VulnStepExecution(
      result: result,
      summary: summary,
      error: error,
      cancelled: cancelled,
      timedOut: timedOut,
    );
  }

  List<String> _urlsFor(
    VulnDetectionTool tool,
    VulnTarget target,
    VulnScanContext context,
  ) {
    if (tool != VulnDetectionTool.nikto && tool != VulnDetectionTool.wapiti) {
      return const ['-'];
    }
    final urls = context.webUrlsFor(target);
    return urls.isEmpty ? ['http://${target.toNmapText()}/'] : urls;
  }

  Future<_RunOutcome> _runOne({
    required VulnDetectionTool tool,
    required VulnTarget target,
    required VulnScanContext context,
    required VulnStepControl control,
    required String? webUrl,
    required void Function(String line) onLog,
  }) async {
    Directory? tempDir;
    try {
      tempDir = await Directory.systemTemp.createTemp(
        'dry_devil_${tool.name}_',
      );
      final outputPath = _outputPath(tool, tempDir);
      final built = _commandBuilder.buildStep(
        tool,
        target,
        context: context,
        outputPath: outputPath,
        webUrl: webUrl,
      );
      final spec = built.valueOrNull;
      if (spec == null) {
        return _RunOutcome(
          execution: VulnStepExecution(
            error:
                built.errorOrNull?.message ??
                'No se pudo construir el comando.',
          ),
        );
      }

      final handle = await _processRunner.start(
        spec.executable,
        spec.arguments,
      );
      control.attach(handle.interrupt);

      var timedOut = false;
      final timer = Timer(tool.timeout, () {
        timedOut = true;
        handle.interrupt();
      });

      final stdoutBuffer = StringBuffer();
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();
      final subscriptions = <StreamSubscription<String>>[
        handle.stdoutLines.listen(
          (line) {
            stdoutBuffer.writeln(line);
            onLog(_formatOutputLine(tool, line));
          },
          onDone: () {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
          onError: (Object _) {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
        ),
        handle.stderrLines.listen(
          (line) => onLog(line),
          onDone: () {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
          onError: (Object _) {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
        ),
      ];

      int exitCode;
      try {
        exitCode = await handle.exitCode;
        await Future.wait([
          stdoutDone.future,
          stderrDone.future,
        ]).timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
      } finally {
        timer.cancel();
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
        control.detach();
      }

      if (control.isCancelled) {
        return const _RunOutcome(execution: VulnStepExecution(cancelled: true));
      }
      if (timedOut) {
        return _RunOutcome(
          execution: VulnStepExecution(
            error: '${tool.label} superó el tiempo máximo y se detuvo.',
            timedOut: true,
          ),
        );
      }

      final reportText = await _readOutput(
        outputPath: outputPath,
        stdout: stdoutBuffer.toString(),
      );
      final parsed = _parser.parse(
        spec.outputFormat,
        reportText,
        hostHint: target.toNmapText(),
        portHint: _portFromUrl(webUrl),
      );
      final executionError = exitCode == 0 || !parsed.isEmpty
          ? null
          : '${tool.label} terminó con código $exitCode.';
      return _RunOutcome(
        execution: VulnStepExecution(result: parsed, error: executionError),
      );
    } on Object catch (error) {
      return _RunOutcome(
        execution: VulnStepExecution(
          error: 'No se pudo ejecutar ${tool.label}: $error',
        ),
      );
    } finally {
      if (tempDir != null) {
        try {
          await tempDir.delete(recursive: true);
        } on Object {
          // El reporte ya se leyó; un temporal huérfano no debe romper el paso.
        }
      }
    }
  }

  String? _outputPath(VulnDetectionTool tool, Directory dir) {
    return switch (tool) {
      VulnDetectionTool.nmapVuln ||
      VulnDetectionTool.nmapVulners => '${dir.path}/report.xml',
      VulnDetectionTool.nikto => '${dir.path}/report.json',
      VulnDetectionTool.wapiti => '${dir.path}/report.json',
      VulnDetectionTool.naabu || VulnDetectionTool.nuclei => null,
      VulnDetectionTool.webProbe || VulnDetectionTool.openVas => null,
    };
  }

  Future<String> _readOutput({
    required String? outputPath,
    required String stdout,
  }) async {
    if (outputPath == null) return stdout;
    try {
      final file = File(outputPath);
      if (await file.exists()) return await file.readAsString();
      final dir = Directory(outputPath);
      if (await dir.exists()) {
        await for (final entry in dir.list(recursive: true)) {
          if (entry is File && entry.path.toLowerCase().endsWith('.json')) {
            return await entry.readAsString();
          }
        }
      }
    } on Object {
      // Fallback al stdout: el reporte no era legible.
    }
    return stdout;
  }

  String _formatOutputLine(VulnDetectionTool tool, String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return line;
    if (tool != VulnDetectionTool.nuclei && tool != VulnDetectionTool.naabu) {
      return line;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return line;
      if (tool == VulnDetectionTool.naabu) {
        final host = decoded['host'] ?? decoded['ip'] ?? '';
        final port = decoded['port'] ?? '';
        return '$host:$port';
      }
      final info = decoded['info'];
      if (info is! Map) return line;
      final severity = info['severity'] ?? 'info';
      final name = info['name'] ?? decoded['template-id'] ?? 'hallazgo';
      final matched = decoded['matched-at'] ?? decoded['host'] ?? '';
      return '[$severity] $name${matched.toString().isEmpty ? '' : ' · $matched'}';
    } on FormatException {
      return line;
    }
  }

  int? _portFromUrl(String? url) {
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.hasPort) return uri.port;
    return uri.scheme == 'https' ? 443 : 80;
  }

  String _summary(
    VulnDetectionTool tool,
    VulnScanResult result, {
    required bool cancelled,
    required bool timedOut,
  }) {
    if (cancelled) return '${tool.label}: cancelado.';
    if (timedOut) return '${tool.label}: tiempo máximo alcanzado.';
    final parts = <String>[
      '${result.findings.length} hallazgo(s)',
      '${result.webPages.length} web(s)',
      if (result.openPorts.isNotEmpty) '${result.openPorts.length} puerto(s)',
    ];
    return '${tool.label}: ${parts.join(' · ')}.';
  }
}

final class _RunOutcome {
  const _RunOutcome({required this.execution});

  final VulnStepExecution execution;
}
