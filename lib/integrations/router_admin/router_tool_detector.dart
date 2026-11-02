import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/entities/router_tool_availability.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';

/// Detecta herramientas con `which` a través de [IProcessRunner].
final class RouterToolDetector implements IRouterToolDetector {
  RouterToolDetector({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  final IProcessRunner _processRunner;

  @override
  Future<Map<RouterAuditTool, RouterToolAvailability>> detectAll() async {
    final entries = await Future.wait([
      for (final tool in RouterAuditTool.values) _detect(tool),
    ]);
    return Map.unmodifiable(Map.fromEntries(entries));
  }

  Future<MapEntry<RouterAuditTool, RouterToolAvailability>> _detect(
    RouterAuditTool tool,
  ) async {
    if (!tool.requiresSoftware) {
      return MapEntry(tool, const RouterToolAvailability(installed: true));
    }

    final paths = <String?>[];
    for (final executable in tool.executables) {
      paths.add(await _which(executable));
    }
    final found = paths.whereType<String>();
    final installed = tool.requiresAllExecutables
        ? found.length == tool.executables.length
        : found.isNotEmpty;

    return MapEntry(
      tool,
      RouterToolAvailability(
        installed: installed,
        executablePath: found.isEmpty ? null : found.first,
        detail: installed ? null : tool.installHint,
      ),
    );
  }

  Future<String?> _which(String executable) async {
    try {
      final result = await _processRunner.run('which', [executable]);
      if (!result.isSuccess) return null;
      final path = result.stdoutTrimmed;
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }
}
