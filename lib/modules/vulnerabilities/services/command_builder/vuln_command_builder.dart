import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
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
        '-sV',
        '--script',
        script,
        target.toNmapText(),
      ]),
    );
  }
}
