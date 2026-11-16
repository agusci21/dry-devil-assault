import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/dos_tools/i_dos_tool_probe.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Lists the entries of `/sys/class/net` (test seam for the `ip` fallback).
typedef SysfsInterfaceLister = List<String> Function();

/// `IDosToolProbe` implementation backed by `id`, `which` and `ip`.
///
/// A missing binary is a normal state, not a failure: it is reported as
/// [DosToolStatus.installed] `false` and logged. Only an unexpected error while
/// building the snapshot returns a [Failure].
///
/// Interface detection is strictly read-only: `ip -o link show` (or the
/// `/sys/class/net` fallback) never changes link state or monitor mode.
final class DosToolProbe implements IDosToolProbe {
  DosToolProbe({
    required IProcessRunner processRunner,
    IAppLogger? logger,
    SysfsInterfaceLister? sysfsInterfaces,
  }) : _processRunner = processRunner,
       _logger = logger ?? const NoopAppLogger(),
       _sysfsInterfaces = sysfsInterfaces ?? _listSysfsInterfaces;

  /// Tools probed by this step. The rest are reported as missing until their
  /// own probe is implemented.
  static const List<DosToolId> _probedTools = [
    DosToolId.hping3,
    DosToolId.nping,
    DosToolId.siege,
    DosToolId.slowhttptest,
    DosToolId.yersinia,
    DosToolId.arping,
    DosToolId.macof,
    DosToolId.mdk4,
    DosToolId.aireplayNg,
  ];

  /// Argumentos que cada binario usa para imprimir su versión. Sin entrada se
  /// prueban los genéricos `--version` y `-v`.
  static const Map<DosToolId, List<List<String>>> _versionArguments = {
    DosToolId.siege: [
      ['--version'],
    ],
    DosToolId.slowhttptest: [
      ['-h'],
    ],
  };

  /// Matches `ip -o link show` headers: `2: eth0: <…>` / `7: tap0@if9: <…>`.
  static final RegExp _linkPattern = RegExp(r'^\s*\d+:\s+([^:@\s]+)(?:@\S+)?:');

  final IProcessRunner _processRunner;
  final IAppLogger _logger;
  final SysfsInterfaceLister _sysfsInterfaces;

  @override
  Future<Result<DosCapabilities>> probe() async {
    try {
      final isRoot = await _isRoot();
      final tools = <DosToolId, DosToolStatus>{};
      for (final toolId in _probedTools) {
        tools[toolId] = await _probeTool(toolId);
      }
      final interfaces = await _probeInterfaces();
      return Success(
        DosCapabilities(
          isRoot: isRoot,
          tools: Map<DosToolId, DosToolStatus>.unmodifiable(tools),
          interfaces: interfaces,
          monitorInterfaces: const [],
          activeSessionId: null,
        ),
      );
    } catch (error) {
      _logger.error(
        'dos.probe_failed',
        'No se pudo construir la snapshot de capacidades DoS.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure(UnexpectedError('$error'));
    }
  }

  Future<bool> _isRoot() async {
    try {
      final result = await _processRunner.run('id', const ['-u']);
      return result.isSuccess && result.stdoutTrimmed == '0';
    } catch (error) {
      _logger.warning(
        'dos.probe_root_failed',
        'No se pudo comprobar si el proceso corre como root.',
        data: <String, Object?>{'error': '$error'},
      );
      return false;
    }
  }

  /// Detects the available network interfaces without touching their state.
  ///
  /// Uses `ip -o link show`; when that command fails it falls back to reading
  /// `/sys/class/net`. Any failure yields an empty list instead of throwing.
  Future<List<String>> _probeInterfaces() async {
    try {
      final result = await _processRunner.run('ip', const [
        '-o',
        'link',
        'show',
      ]);
      if (result.isSuccess) {
        return _parseInterfaceNames(result.stdout);
      }
      _logger.debug(
        'dos.probe_interfaces_ip_failed',
        'ip -o link show falló; se usa /sys/class/net.',
        data: <String, Object?>{'exit': result.exitCode},
      );
    } catch (error) {
      _logger.warning(
        'dos.probe_interfaces_ip_error',
        'No se pudo ejecutar ip -o link show; se usa /sys/class/net.',
        data: <String, Object?>{'error': '$error'},
      );
    }
    return _probeSysfsInterfaces();
  }

  List<String> _probeSysfsInterfaces() {
    try {
      return _normalizeInterfaces(_sysfsInterfaces());
    } catch (error) {
      _logger.warning(
        'dos.probe_interfaces_failed',
        'No se pudieron detectar interfaces de red.',
        data: <String, Object?>{'error': '$error'},
      );
      return const <String>[];
    }
  }

  /// Tolerant parser: skips malformed lines, drops `lo` and `@peer` suffixes.
  List<String> _parseInterfaceNames(String stdout) {
    final names = <String>[];
    for (final line in const LineSplitter().convert(stdout)) {
      final match = _linkPattern.firstMatch(line);
      if (match == null) continue;
      names.add(match.group(1)!);
    }
    return _normalizeInterfaces(names);
  }

  List<String> _normalizeInterfaces(Iterable<String> rawNames) {
    final names = <String>[];
    for (final rawName in rawNames) {
      final name = rawName.trim().split('@').first.trim();
      if (name.isEmpty || name == 'lo' || names.contains(name)) continue;
      names.add(name);
    }
    return List<String>.unmodifiable(names);
  }

  static List<String> _listSysfsInterfaces() {
    try {
      return [
        for (final entity in Directory('/sys/class/net').listSync())
          entity.uri.pathSegments.where((segment) => segment.isNotEmpty).last,
      ];
    } on FileSystemException {
      return const <String>[];
    }
  }

  Future<DosToolStatus> _probeTool(DosToolId toolId) async {
    try {
      final which = await _processRunner.run('which', <String>[toolId.binary]);
      final path = which.stdoutTrimmed;
      if (!which.isSuccess || path.isEmpty) {
        _logger.debug(
          'dos.probe_tool',
          '${toolId.binary} no está instalado.',
          data: <String, Object?>{'tool': toolId.name, 'installed': false},
        );
        return DosToolStatus(toolId: toolId, installed: false);
      }
      final version = await _probeVersion(toolId);
      _logger.debug(
        'dos.probe_tool',
        '${toolId.binary} disponible en $path.',
        data: <String, Object?>{
          'tool': toolId.name,
          'installed': true,
          'version': ?version,
        },
      );
      return DosToolStatus(toolId: toolId, installed: true, version: version);
    } catch (error) {
      _logger.warning(
        'dos.probe_tool_failed',
        'No se pudo comprobar ${toolId.binary}.',
        data: <String, Object?>{'tool': toolId.name, 'error': '$error'},
      );
      return DosToolStatus(toolId: toolId, installed: false);
    }
  }

  Future<String?> _probeVersion(DosToolId toolId) async {
    final attempts =
        _versionArguments[toolId] ??
        const <List<String>>[
          ['--version'],
          ['-v'],
        ];
    for (final arguments in attempts) {
      final line = await _runVersion(toolId.binary, arguments);
      if (line != null) return line;
    }
    return null;
  }

  Future<String?> _runVersion(String binary, List<String> arguments) async {
    try {
      final result = await _processRunner.run(binary, arguments);
      final output = result.stdoutTrimmed.isNotEmpty
          ? result.stdoutTrimmed
          : result.stderrTrimmed;
      return _firstNonEmptyLine(output);
    } catch (error) {
      _logger.debug(
        'dos.probe_version_failed',
        'No se pudo obtener la versión de $binary.',
        data: <String, Object?>{
          'binary': binary,
          'arguments': arguments,
          'error': '$error',
        },
      );
      return null;
    }
  }

  String? _firstNonEmptyLine(String output) {
    for (final line in output.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }
}
