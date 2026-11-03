import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/integrations/openvas/i_openvas_requirements_probe.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirement.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_requirements.dart';

/// Comprueba si el host puede ejecutar el compose de OpenVAS.
///
/// Todos los chequeos son tolerantes a fallos: una lectura que falla se
/// reporta como [OpenVasRequirementLevel.warn] o
/// [OpenVasRequirementLevel.block], nunca como excepción.
final class OpenVasRequirementsProbe implements IOpenVasRequirementsProbe {
  OpenVasRequirementsProbe({
    required IProcessRunner processRunner,
    Future<Directory> Function()? directoryResolver,
    Future<bool> Function(int port)? portIsAvailable,
  }) : _processRunner = processRunner,
       _directoryResolver = directoryResolver ?? getApplicationSupportDirectory,
       _portIsAvailable = portIsAvailable ?? _defaultPortIsAvailable;

  static const int bridgePort = 9391;
  static const int _minRamKb = 4096 * 1024;
  static const int _recommendedRamKb = 8192 * 1024;
  static const int _minDiskGb = 10;
  static const int _recommendedDiskGb = 30;

  final IProcessRunner _processRunner;
  final Future<Directory> Function() _directoryResolver;
  final Future<bool> Function(int port) _portIsAvailable;

  @override
  Future<OpenVasRequirements> probe() async {
    final items = <OpenVasRequirement>[
      await _probeDocker(),
      await _probeCompose(),
      await _probeArch(),
      await _probeRam(),
      await _probeDisk(),
      await _probePort(),
    ];
    return OpenVasRequirements(items: items);
  }

  Future<OpenVasRequirement> _probeDocker() async {
    final result = await _run('docker', const ['--version']);
    if (result == null || !result.isSuccess) {
      return const OpenVasRequirement(
        id: 'docker',
        label: 'Docker',
        level: OpenVasRequirementLevel.block,
        detail:
            'Docker no está instalado o no responde. Instalá docker.io y el '
            'plugin de Docker Compose.',
      );
    }
    final output = result.stdoutTrimmed.isNotEmpty
        ? result.stdoutTrimmed
        : result.stderrTrimmed;
    return OpenVasRequirement(
      id: 'docker',
      label: 'Docker',
      level: OpenVasRequirementLevel.ok,
      detail: output.isEmpty
          ? 'Docker disponible.'
          : output.split('\n').first.trim(),
    );
  }

  Future<OpenVasRequirement> _probeCompose() async {
    final result = await _run('docker', const ['compose', 'version']);
    if (result == null || !result.isSuccess) {
      return const OpenVasRequirement(
        id: 'compose',
        label: 'Docker Compose',
        level: OpenVasRequirementLevel.block,
        detail:
            'El plugin Docker Compose no está disponible. Instalá '
            'docker-compose-plugin.',
      );
    }
    final output = result.stdoutTrimmed.isNotEmpty
        ? result.stdoutTrimmed
        : result.stderrTrimmed;
    return OpenVasRequirement(
      id: 'compose',
      label: 'Docker Compose',
      level: OpenVasRequirementLevel.ok,
      detail: output.isEmpty
          ? 'Docker Compose disponible.'
          : output.split('\n').first.trim(),
    );
  }

  Future<OpenVasRequirement> _probeArch() async {
    final result = await _run('uname', const ['-m']);
    final arch = result != null && result.isSuccess
        ? result.stdoutTrimmed.toLowerCase()
        : '';

    if (arch == 'x86_64' || arch == 'amd64') {
      return const OpenVasRequirement(
        id: 'arch',
        label: 'Arquitectura',
        level: OpenVasRequirementLevel.ok,
        detail: 'Arquitectura x86_64 compatible.',
      );
    }
    if (arch == 'aarch64' || arch == 'arm64') {
      return const OpenVasRequirement(
        id: 'arch',
        label: 'Arquitectura',
        level: OpenVasRequirementLevel.warn,
        detail: 'Arquitectura ARM64: posible pero lento.',
      );
    }
    return OpenVasRequirement(
      id: 'arch',
      label: 'Arquitectura',
      level: OpenVasRequirementLevel.block,
      detail: arch.isEmpty
          ? 'No se pudo determinar la arquitectura (uname -m falló).'
          : 'Arquitectura "$arch" no soportada.',
    );
  }

  Future<OpenVasRequirement> _probeRam() async {
    final result = await _run('cat', const ['/proc/meminfo']);
    if (result == null || !result.isSuccess) {
      return const OpenVasRequirement(
        id: 'ram',
        label: 'Memoria RAM',
        level: OpenVasRequirementLevel.warn,
        detail: 'No se pudo leer /proc/meminfo.',
      );
    }

    final totalKb = _extractMemTotalKb(result.stdout);
    if (totalKb <= 0) {
      return const OpenVasRequirement(
        id: 'ram',
        label: 'Memoria RAM',
        level: OpenVasRequirementLevel.warn,
        detail: 'No se pudo interpretar MemTotal de /proc/meminfo.',
      );
    }

    final totalMb = (totalKb / 1024).round();
    if (totalKb < _minRamKb) {
      return OpenVasRequirement(
        id: 'ram',
        label: 'Memoria RAM',
        level: OpenVasRequirementLevel.block,
        detail: 'RAM total: $totalMb MB. OpenVAS necesita al menos 4 GB.',
      );
    }
    if (totalKb < _recommendedRamKb) {
      return OpenVasRequirement(
        id: 'ram',
        label: 'Memoria RAM',
        level: OpenVasRequirementLevel.warn,
        detail:
            'RAM total: $totalMb MB. Funciona, pero se recomiendan 8 GB o más.',
      );
    }
    return OpenVasRequirement(
      id: 'ram',
      label: 'Memoria RAM',
      level: OpenVasRequirementLevel.ok,
      detail: 'RAM total: $totalMb MB.',
    );
  }

  Future<OpenVasRequirement> _probeDisk() async {
    final path = await _diskPath();
    final result = await _run('df', ['-Pk', path]);
    if (result == null || !result.isSuccess) {
      return const OpenVasRequirement(
        id: 'disk',
        label: 'Espacio en disco',
        level: OpenVasRequirementLevel.warn,
        detail: 'No se pudo determinar el espacio libre en disco.',
      );
    }

    final availableKb = _parseDfAvailableKb(result.stdout);
    if (availableKb == null) {
      return const OpenVasRequirement(
        id: 'disk',
        label: 'Espacio en disco',
        level: OpenVasRequirementLevel.warn,
        detail: 'No se pudo interpretar la salida de df.',
      );
    }

    final availableGb = availableKb / (1024 * 1024);
    final detail = 'Espacio libre: ${availableGb.toStringAsFixed(1)} GB.';
    if (availableGb < _minDiskGb) {
      return OpenVasRequirement(
        id: 'disk',
        label: 'Espacio en disco',
        level: OpenVasRequirementLevel.block,
        detail: '$detail Se recomiendan al menos 30 GB.',
      );
    }
    if (availableGb < _recommendedDiskGb) {
      return OpenVasRequirement(
        id: 'disk',
        label: 'Espacio en disco',
        level: OpenVasRequirementLevel.warn,
        detail: '$detail Se recomiendan 30 GB para feeds e imágenes.',
      );
    }
    return OpenVasRequirement(
      id: 'disk',
      label: 'Espacio en disco',
      level: OpenVasRequirementLevel.ok,
      detail: detail,
    );
  }

  Future<OpenVasRequirement> _probePort() async {
    var available = false;
    try {
      available = await _portIsAvailable(bridgePort);
    } catch (_) {
      available = false;
    }
    if (available) {
      return const OpenVasRequirement(
        id: 'port',
        label: 'Puerto 9391',
        level: OpenVasRequirementLevel.ok,
        detail: 'Puerto 9391 libre.',
      );
    }
    return const OpenVasRequirement(
      id: 'port',
      label: 'Puerto 9391',
      level: OpenVasRequirementLevel.warn,
      detail: 'Puerto 9391 en uso (¿servicio ya levantado?).',
    );
  }

  Future<String> _diskPath() async {
    try {
      final base = await _directoryResolver();
      final workspace = Directory('${base.path}/openvas');
      if (await workspace.exists()) return workspace.path;
      return base.path;
    } catch (_) {
      // Medir `/` es solo un chequeo informativo; no se usa para extraer ni
      // escribir nada.
      return '/';
    }
  }

  Future<CommandResult?> _run(String executable, List<String> arguments) async {
    try {
      return await _processRunner.run(executable, arguments);
    } catch (_) {
      return null;
    }
  }

  int _extractMemTotalKb(String meminfo) {
    for (final line in const LineSplitter().convert(meminfo)) {
      if (!line.startsWith('MemTotal:')) continue;
      final tokens = line.split(RegExp(r'\s+'));
      if (tokens.length < 2) return 0;
      return int.tryParse(tokens[1]) ?? 0;
    }
    return 0;
  }

  int? _parseDfAvailableKb(String output) {
    final lines = const LineSplitter()
        .convert(output)
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    final tokens = lines.last.trim().split(RegExp(r'\s+'));
    if (tokens.length < 4) return null;
    return int.tryParse(tokens[3]);
  }

  static Future<bool> _defaultPortIsAvailable(int port) async {
    try {
      final socket = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }
}
