import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_command_spec.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/i_vuln_command_builder.dart';

/// Implementación por defecto de [IVulnCommandBuilder].
final class VulnCommandBuilder implements IVulnCommandBuilder {
  const VulnCommandBuilder();

  @override
  Result<List<String>> buildDetection(
    VulnDetectionTool tool,
    VulnTarget target,
  ) {
    if (tool == VulnDetectionTool.openVas) {
      return const Failure<List<String>>(
        InvalidOperation('openvas_not_configured'),
      );
    }
    if (tool != VulnDetectionTool.nmapVuln &&
        tool != VulnDetectionTool.nmapVulners) {
      return const Failure<List<String>>(
        InvalidOperation('vuln_tool_not_legacy'),
      );
    }
    if (!target.isValid) {
      return const Failure<List<String>>(
        CouldNotExecute(
          'vuln_target_invalid',
          details: 'El objetivo debe ser una IPv4 válida (a.b.c.d).',
        ),
      );
    }
    final script = tool == VulnDetectionTool.nmapVulners ? 'vulners' : 'vuln';
    return Success<List<String>>(
      List<String>.unmodifiable(<String>[
        '-Pn',
        '-sV',
        '--script',
        script,
        target.toNmapText(),
      ]),
    );
  }

  @override
  Result<VulnCommandSpec> buildStep(
    VulnDetectionTool tool,
    VulnTarget target, {
    required VulnScanContext context,
    String? outputPath,
    String? webUrl,
  }) {
    if (!target.isValid) {
      return const Failure<VulnCommandSpec>(
        CouldNotExecute(
          'vuln_target_invalid',
          details: 'El objetivo debe ser una IPv4 válida (a.b.c.d).',
        ),
      );
    }

    return switch (tool) {
      VulnDetectionTool.naabu => _buildNaabu(target, context),
      VulnDetectionTool.nuclei => _buildNuclei(target, context),
      VulnDetectionTool.nikto => _buildNikto(
        target,
        context,
        outputPath: outputPath,
        webUrl: webUrl,
      ),
      VulnDetectionTool.wapiti => _buildWapiti(
        target,
        context,
        outputPath: outputPath,
        webUrl: webUrl,
      ),
      VulnDetectionTool.nmapVuln || VulnDetectionTool.nmapVulners => _buildNmap(
        tool,
        target,
        context,
        outputPath: outputPath,
      ),
      VulnDetectionTool.webProbe || VulnDetectionTool.openVas =>
        const Failure<VulnCommandSpec>(InvalidOperation('vuln_tool_not_cli')),
    };
  }

  Result<VulnCommandSpec> _buildNaabu(
    VulnTarget target,
    VulnScanContext context,
  ) {
    final ports = normalizePortsText(context.scanPortsText);
    return Success(
      VulnCommandSpec(
        executable: 'naabu',
        arguments: List<String>.unmodifiable(<String>[
          '-host',
          target.toNmapText(),
          if (ports.isEmpty) ...['-top-ports', '1000'] else ...['-p', ports],
          '-json',
          '-silent',
          '-no-color',
          '-rate',
          '500',
          '-timeout',
          '3',
          '-retries',
          '1',
        ]),
        outputFormat: VulnReportFormat.naabuJsonl,
      ),
    );
  }

  Result<VulnCommandSpec> _buildNuclei(
    VulnTarget target,
    VulnScanContext context,
  ) {
    final urls = _effectiveUrls(target, context);
    return Success(
      VulnCommandSpec(
        executable: 'nuclei',
        arguments: List<String>.unmodifiable(<String>[
          '-jsonl',
          '-silent',
          '-no-color',
          '-disable-update-check',
          '-timeout',
          '10',
          '-retries',
          '1',
          '-severity',
          context.deepScan
              ? 'critical,high,medium,low,info'
              : 'critical,high,medium',
          if (context.deepScan) ...['-rate-limit', '150', '-bulk-size', '25'],
          for (final url in urls) ...['-u', url],
        ]),
        outputFormat: VulnReportFormat.nucleiJsonl,
      ),
    );
  }

  Result<VulnCommandSpec> _buildNikto(
    VulnTarget target,
    VulnScanContext context, {
    String? outputPath,
    String? webUrl,
  }) {
    if (outputPath == null || outputPath.trim().isEmpty) {
      return const Failure<VulnCommandSpec>(
        InvalidOperation('vuln_output_path_missing'),
      );
    }
    final url = _resolveWebUrl(target, context, webUrl);
    return Success(
      VulnCommandSpec(
        executable: 'nikto',
        arguments: List<String>.unmodifiable(<String>[
          '-h',
          url,
          '-Format',
          'json',
          '-output',
          outputPath,
          '-nointeractive',
          '-ask',
          'no',
        ]),
        outputFormat: VulnReportFormat.niktoJson,
      ),
    );
  }

  Result<VulnCommandSpec> _buildWapiti(
    VulnTarget target,
    VulnScanContext context, {
    String? outputPath,
    String? webUrl,
  }) {
    if (outputPath == null || outputPath.trim().isEmpty) {
      return const Failure<VulnCommandSpec>(
        InvalidOperation('vuln_output_path_missing'),
      );
    }
    final url = _resolveWebUrl(target, context, webUrl);
    return Success(
      VulnCommandSpec(
        executable: 'wapiti',
        arguments: List<String>.unmodifiable(<String>[
          '-u',
          url,
          '-f',
          'json',
          '-o',
          outputPath,
          '--flush-session',
        ]),
        outputFormat: VulnReportFormat.wapitiJson,
      ),
    );
  }

  Result<VulnCommandSpec> _buildNmap(
    VulnDetectionTool tool,
    VulnTarget target,
    VulnScanContext context, {
    String? outputPath,
  }) {
    if (outputPath == null || outputPath.trim().isEmpty) {
      return const Failure<VulnCommandSpec>(
        InvalidOperation('vuln_output_path_missing'),
      );
    }
    final ports = normalizePortsText(context.scanPortsText);
    final script = context.deepScan
        ? 'vuln,vulners'
        : tool == VulnDetectionTool.nmapVulners
        ? 'vulners'
        : 'vuln';
    return Success(
      VulnCommandSpec(
        executable: 'nmap',
        arguments: List<String>.unmodifiable(<String>[
          '-Pn',
          '-sV',
          '--script',
          script,
          if (ports.isNotEmpty) ...['-p', ports],
          '-oX',
          outputPath,
          target.toNmapText(),
        ]),
        outputFormat: VulnReportFormat.nmapXml,
      ),
    );
  }

  String _resolveWebUrl(
    VulnTarget target,
    VulnScanContext context,
    String? webUrl,
  ) {
    final explicit = webUrl?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final urls = _effectiveUrls(target, context);
    return urls.isEmpty ? 'http://${target.toNmapText()}/' : urls.first;
  }

  List<String> _effectiveUrls(VulnTarget target, VulnScanContext context) {
    return context.webUrlsFor(target);
  }
}
