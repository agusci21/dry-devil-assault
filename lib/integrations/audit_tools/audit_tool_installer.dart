// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/audit_tools/audit_tool_platform.dart';
import 'package:dry_devil/integrations/audit_tools/i_audit_tool_installer.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';

/// Detecta y descarga Nuclei, Naabu, Nikto, Wapiti y SearchSploit.
///
/// Todo se instala con procesos sin shell (`ProcessRunner` recibe listas de
/// argumentos). La arquitectura se resuelve en runtime; no hay rutas de usuario
/// ni modelos de equipo hardcodeados.
final class AuditToolInstaller implements IAuditToolInstaller {
  AuditToolInstaller({
    required IProcessRunner processRunner,
    IAppLogger? logger,
    this.binDirectory = '/usr/local/bin',
    this.niktoDirectory = '/opt/nikto',
    this.exploitDbDirectory = '/opt/exploitdb',
    this.pipxHome = '/opt/pipx',
    this.platformResolver = const AuditToolPlatformResolver(),
    this.fallbackNucleiTag = 'v3.11.1',
    this.fallbackNaabuTag = 'v2.7.0',
    this.fallbackNiktoTag = '2.6.1',
  }) : _processRunner = processRunner,
       _logger = logger ?? const NoopAppLogger();

  static const String _githubApi = 'https://api.github.com/repos';

  final IProcessRunner _processRunner;
  final IAppLogger _logger;
  final String binDirectory;
  final String niktoDirectory;
  final String exploitDbDirectory;
  final String pipxHome;
  final AuditToolPlatformResolver platformResolver;

  /// Versiones de respaldo si la API de GitHub falla o limita la consulta.
  final String fallbackNucleiTag;
  final String fallbackNaabuTag;
  final String fallbackNiktoTag;

  @override
  Future<Result<List<AuditToolStatus>>> check() async {
    final statuses = <AuditToolStatus>[];
    for (final id in AuditToolId.values) {
      statuses.add(await _probe(id));
    }
    return Success(List<AuditToolStatus>.unmodifiable(statuses));
  }

  @override
  Future<Result<List<AuditToolStatus>>> install(List<AuditToolId> tools) async {
    final unique = <AuditToolId>[];
    for (final tool in tools) {
      if (!unique.contains(tool)) unique.add(tool);
    }
    if (unique.isEmpty) return check();

    try {
      final prefix = await _privilegePrefix();
      await _installDependencies(prefix, unique);
      for (final tool in unique) {
        switch (tool) {
          case AuditToolId.nuclei:
            await _installNuclei(prefix);
          case AuditToolId.naabu:
            await _installNaabu(prefix);
          case AuditToolId.nikto:
            await _installNikto(prefix);
          case AuditToolId.wapiti:
            await _installWapiti(prefix);
          case AuditToolId.searchsploit:
            await _installSearchSploit(prefix);
        }
      }
      return await check();
    } on _AuditInstallFailure catch (failure) {
      _logger.error(
        'software.audit_tool_install_failed',
        'Falló la instalación de herramientas de auditoría.',
        data: <String, Object?>{
          'code': failure.code,
          'detail': failure.details,
        },
      );
      return Failure<List<AuditToolStatus>>(
        CouldNotExecute(failure.code, details: failure.details),
      );
    } on Object catch (error, stackTrace) {
      _logger.error(
        'software.audit_tool_install_failed',
        'Error inesperado al instalar herramientas de auditoría.',
        data: <String, Object?>{'error': '$error', 'stack': '$stackTrace'},
      );
      return Failure<List<AuditToolStatus>>(
        CouldNotExecute('audit_tool_install_failed', details: '$error'),
      );
    }
  }

  Future<AuditToolStatus> _probe(AuditToolId id) async {
    String? executablePath = _localExecutable(id);
    if (executablePath == null) {
      try {
        final which = await _processRunner.run('which', [id.executable]);
        final path = which.stdoutTrimmed;
        if (which.isSuccess && path.isNotEmpty) executablePath = path;
      } on Object {
        // La sonda de PATH es auxiliar: el comando de versión sigue mandando.
      }
    }

    if (id.versionArguments.isEmpty) {
      if (executablePath == null) {
        return AuditToolStatus.missing(id, detail: id.installHint);
      }
      return AuditToolStatus(
        id: id,
        installed: true,
        version: 'Instalado',
        executablePath: executablePath,
      );
    }

    try {
      final result = await _processRunner.run(
        executablePath ?? id.executable,
        id.versionArguments,
      );
      final output = result.stdoutTrimmed.isNotEmpty
          ? result.stdoutTrimmed
          : result.stderrTrimmed;
      final installed = result.isSuccess || output.isNotEmpty;
      return AuditToolStatus(
        id: id,
        installed: installed,
        version: installed && output.isNotEmpty ? _firstLine(output) : null,
        executablePath: installed ? (executablePath ?? id.executable) : null,
        detail: installed ? null : id.installHint,
      );
    } on Object {
      return AuditToolStatus.missing(id, detail: id.installHint);
    }
  }

  String? _localExecutable(AuditToolId id) {
    final candidate = '$binDirectory/${id.executable}';
    return File(candidate).existsSync() ? candidate : null;
  }

  Future<List<String>?> _privilegePrefix() async {
    final result = await _processRunner.run('id', const ['-u']);
    if (!result.isSuccess) {
      throw _AuditInstallFailure(
        'software_privilege_check_failed',
        _details(result),
      );
    }
    return result.stdoutTrimmed == '0' ? null : const ['sudo', '-n'];
  }

  Future<void> _installDependencies(
    List<String>? prefix,
    List<AuditToolId> tools,
  ) async {
    final packages = <String>{'curl', 'unzip', 'ca-certificates', 'tar'};
    if (tools.contains(AuditToolId.naabu)) packages.add('libcap2-bin');
    if (tools.contains(AuditToolId.nikto)) {
      packages
        ..add('perl')
        ..add('libnet-ssleay-perl')
        ..add('libio-socket-ssl-perl');
    }
    if (tools.contains(AuditToolId.wapiti)) packages.add('pipx');
    if (tools.contains(AuditToolId.searchsploit)) packages.add('git');

    final sorted = packages.toList()..sort();
    // Un índice viejo no debe impedir el intento de instalar.
    await _runApt(prefix, const ['update', '-qq'], allowFailure: true);
    await _runApt(prefix, [
      'install',
      '-y',
      '--no-install-recommends',
      ...sorted,
    ]);
  }

  Future<void> _installNuclei(List<String>? prefix) async {
    final platform = await _detectPlatform();
    final url = await _resolveReleaseAsset(
      repository: 'projectdiscovery/nuclei',
      fallbackTag: fallbackNucleiTag,
      matches: (name) =>
          name.endsWith('_linux_${platform.nucleiAssetSuffix}.zip') &&
          !name.contains('musl'),
      fallbackUrl: (tag) {
        final version = tag.startsWith('v') ? tag.substring(1) : tag;
        return 'https://github.com/projectdiscovery/nuclei/releases/download/'
            '$tag/nuclei_${version}_linux_${platform.nucleiAssetSuffix}.zip';
      },
    );
    await _installZipBinary(prefix, url: url, binary: 'nuclei');
    await _updateNucleiTemplates();
  }

  Future<void> _installNaabu(List<String>? prefix) async {
    final platform = await _detectPlatform();
    final url = await _resolveReleaseAsset(
      repository: 'projectdiscovery/naabu',
      fallbackTag: fallbackNaabuTag,
      matches: (name) =>
          name.endsWith('_linux_${platform.naabuAssetSuffix}.zip'),
      fallbackUrl: (tag) {
        final version = tag.startsWith('v') ? tag.substring(1) : tag;
        return 'https://github.com/projectdiscovery/naabu/releases/download/'
            '$tag/naabu_${version}_linux_${platform.naabuAssetSuffix}.zip';
      },
    );
    await _installZipBinary(prefix, url: url, binary: 'naabu');
    // Best-effort: si el sistema de archivos no admite capabilities, Naabu
    // sigue instalado y el operador puede correrlo como root.
    try {
      await _runPrivileged(prefix, 'setcap', [
        'cap_net_raw,cap_net_admin+eip',
        '$binDirectory/naabu',
      ]);
    } on Object catch (error) {
      _logger.warning(
        'software.naabu_setcap_failed',
        'Naabu se instaló sin capabilities; puede requerir root.',
        data: <String, Object?>{'error': '$error'},
      );
    }
  }

  Future<void> _installNikto(List<String>? prefix) async {
    final tag = await _latestTag(
      repository: 'sullo/nikto',
      fallback: fallbackNiktoTag,
    );
    final temp = await Directory.systemTemp.createTemp('dry_devil_nikto_');
    try {
      final archive = '${temp.path}/nikto.tar.gz';
      await _runChecked('curl', [
        '-fL',
        'https://github.com/sullo/nikto/archive/refs/tags/$tag.tar.gz',
        '-o',
        archive,
      ]);
      await _runPrivileged(prefix, 'rm', ['-rf', niktoDirectory]);
      await _runPrivileged(prefix, 'mkdir', ['-p', niktoDirectory]);
      await _runPrivileged(prefix, 'tar', [
        '-xzf',
        archive,
        '-C',
        niktoDirectory,
        '--strip-components=1',
      ]);
      await _runPrivileged(prefix, 'chmod', [
        '+x',
        '$niktoDirectory/program/nikto.pl',
      ]);
      await _runPrivileged(prefix, 'ln', [
        '-sf',
        '$niktoDirectory/program/nikto.pl',
        '$binDirectory/nikto',
      ]);
    } finally {
      await _deleteQuietly(temp);
    }
  }

  Future<void> _installWapiti(List<String>? prefix) async {
    await _runPrivileged(prefix, 'env', [
      'PIPX_HOME=$pipxHome',
      'PIPX_BIN_DIR=$binDirectory',
      'pipx',
      'install',
      '--force',
      'wapiti3',
    ]);
  }

  Future<void> _installSearchSploit(List<String>? prefix) async {
    await _runPrivileged(prefix, 'rm', ['-rf', exploitDbDirectory]);
    await _runPrivileged(prefix, 'git', [
      'clone',
      '--depth',
      '1',
      'https://gitlab.com/exploit-database/exploitdb.git',
      exploitDbDirectory,
    ]);
    await _runPrivileged(prefix, 'chmod', [
      '+x',
      '$exploitDbDirectory/searchsploit',
    ]);
    await _runPrivileged(prefix, 'ln', [
      '-sf',
      '$exploitDbDirectory/searchsploit',
      '$binDirectory/searchsploit',
    ]);
  }

  Future<AuditToolPlatform> _detectPlatform() async {
    final result = await _runChecked('uname', const [
      '-m',
    ], code: 'audit_tool_platform_failed');
    final platform = platformResolver.fromUnameMachine(result.stdoutTrimmed);
    if (platform == null) {
      throw _AuditInstallFailure(
        'audit_tool_platform_unsupported',
        result.stdoutTrimmed,
      );
    }
    return platform;
  }

  Future<void> _installZipBinary(
    List<String>? prefix, {
    required String url,
    required String binary,
  }) async {
    final temp = await Directory.systemTemp.createTemp('dry_devil_${binary}_');
    try {
      final archive = '${temp.path}/$binary.zip';
      await _runChecked('curl', ['-fL', url, '-o', archive]);
      await _runChecked('unzip', ['-q', '-o', archive, '-d', temp.path]);
      final source = '${temp.path}/$binary';
      if (!await File(source).exists()) {
        throw _AuditInstallFailure(
          'audit_tool_install_failed',
          'El archivo descargado no contiene el binario $binary.',
        );
      }
      await _runPrivileged(prefix, 'install', [
        '-m',
        '0755',
        source,
        '$binDirectory/$binary',
      ]);
    } finally {
      await _deleteQuietly(temp);
    }
  }

  Future<String> _resolveReleaseAsset({
    required String repository,
    required String fallbackTag,
    required bool Function(String name) matches,
    required String Function(String tag) fallbackUrl,
  }) async {
    try {
      final result = await _processRunner.run('curl', [
        '-fsSL',
        '$_githubApi/$repository/releases/latest',
      ]);
      if (result.isSuccess) {
        final decoded = jsonDecode(result.stdout);
        if (decoded is Map) {
          final assets = decoded['assets'];
          if (assets is List) {
            for (final asset in assets) {
              if (asset is! Map) continue;
              final name = asset['name'];
              final url = asset['browser_download_url'];
              if (name is String && url is String && matches(name)) {
                return url;
              }
            }
          }
        }
      }
    } on Object {
      // La API es una comodidad: si falla se usa la versión de respaldo.
    }
    return fallbackUrl(fallbackTag);
  }

  Future<String> _latestTag({
    required String repository,
    required String fallback,
  }) async {
    try {
      final result = await _processRunner.run('curl', [
        '-fsSL',
        '$_githubApi/$repository/releases/latest',
      ]);
      if (result.isSuccess) {
        final decoded = jsonDecode(result.stdout);
        if (decoded is Map) {
          final tag = decoded['tag_name'];
          if (tag is String && tag.trim().isNotEmpty) return tag.trim();
        }
      }
    } on Object {
      // Se usa el tag fijo de respaldo.
    }
    return fallback;
  }

  Future<void> _updateNucleiTemplates() async {
    try {
      final executable = File('$binDirectory/nuclei').existsSync()
          ? '$binDirectory/nuclei'
          : 'nuclei';
      final result = await _processRunner.run(executable, const [
        '-update-templates',
      ]);
      if (!result.isSuccess) {
        _logger.warning(
          'software.nuclei_templates_failed',
          'Nuclei se instaló, pero no se pudieron actualizar los templates.',
          data: <String, Object?>{'detail': _details(result)},
        );
      }
    } on Object catch (error) {
      _logger.warning(
        'software.nuclei_templates_failed',
        'Nuclei se instaló, pero no se pudieron actualizar los templates.',
        data: <String, Object?>{'error': '$error'},
      );
    }
  }

  Future<CommandResult> _runApt(
    List<String>? prefix,
    List<String> arguments, {
    bool allowFailure = false,
  }) async {
    final CommandResult result;
    if (prefix == null) {
      result = await _processRunner.run('apt-get', arguments);
    } else {
      result = await _processRunner.run(prefix.first, [
        ...prefix.skip(1),
        'apt-get',
        ...arguments,
      ]);
    }
    if (!allowFailure && !result.isSuccess) {
      throw _AuditInstallFailure(
        'audit_tool_dependencies_failed',
        _details(result),
      );
    }
    return result;
  }

  Future<CommandResult> _runChecked(
    String executable,
    List<String> arguments, {
    String code = 'audit_tool_install_failed',
  }) async {
    final result = await _processRunner.run(executable, arguments);
    if (!result.isSuccess) {
      throw _AuditInstallFailure(code, _details(result));
    }
    return result;
  }

  Future<CommandResult> _runPrivileged(
    List<String>? prefix,
    String executable,
    List<String> arguments, {
    String code = 'audit_tool_install_failed',
  }) async {
    if (prefix == null) {
      return _runChecked(executable, arguments, code: code);
    }
    return _runChecked(prefix.first, [
      ...prefix.skip(1),
      executable,
      ...arguments,
    ], code: code);
  }

  String _firstLine(String output) {
    for (final line in const LineSplitter().convert(output)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      return trimmed.length <= 160 ? trimmed : trimmed.substring(0, 160);
    }
    return output.trim();
  }

  String _details(CommandResult result) {
    final raw = result.stderrTrimmed.isNotEmpty
        ? result.stderrTrimmed
        : result.stdoutTrimmed;
    if (raw.length <= 400) return raw;
    return raw.substring(raw.length - 400);
  }

  Future<void> _deleteQuietly(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on Object {
      // Un temporal huérfano no debe ocultar el resultado de la instalación.
    }
  }
}

final class _AuditInstallFailure implements Exception {
  const _AuditInstallFailure(this.code, this.details);

  final String code;
  final String details;

  @override
  String toString() => '_AuditInstallFailure($code): $details';
}
