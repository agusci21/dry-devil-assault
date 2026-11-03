import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/openvas/i_docker_compose_runtime.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/openvas/entities/docker_compose_status.dart';

/// Resuelve el directorio base de la aplicación. Inyectable para tests.
typedef OpenVasDirectoryResolver = Future<Directory> Function();

/// Controla el compose de OpenVAS extraído desde los assets de la app.
///
/// El directorio de trabajo es `<appSupport>/openvas`, con `bridge/` para los
/// archivos del bridge. Si [OpenVasDirectoryResolver] falla no se inventa una
/// ruta alternativa: se devuelve [UnexpectedError].
final class DockerComposeRuntime implements IDockerComposeRuntime {
  DockerComposeRuntime({
    required IProcessRunner processRunner,
    OpenVasDirectoryResolver? directoryResolver,
  }) : _processRunner = processRunner,
       _directoryResolver = directoryResolver ?? getApplicationSupportDirectory;

  static const String composeAsset =
      'deploy/openvas/openvas-docker-compose.yaml';
  static const String bridgeDockerfileAsset =
      'deploy/openvas/bridge/Dockerfile';
  static const String bridgeRequirementsAsset =
      'deploy/openvas/bridge/requirements.txt';
  static const String bridgeAppAsset = 'deploy/openvas/bridge/app.py';

  static const int bridgePort = 9391;
  static const int _maxTailLines = 40;

  final IProcessRunner _processRunner;
  final OpenVasDirectoryResolver _directoryResolver;

  @override
  Future<Result<DockerComposeStatus>> status() async {
    final prepared = await _prepareWorkspace();
    if (prepared.isFailure) return Failure(prepared.errorOrNull!);
    final workspace = prepared.valueOrNull!;

    try {
      final dockerInstalled = await _commandWorks('docker', const [
        '--version',
      ]);
      final composeInstalled =
          dockerInstalled &&
          await _commandWorks('docker', const ['compose', 'version']);

      var serviceCount = 0;
      var runningCount = 0;
      if (dockerInstalled && composeInstalled) {
        final result = await _processRunner.run(
          'docker',
          _composeArgs(workspace, 'ps', extra: const ['--format', 'json']),
        );
        if (result.isSuccess) {
          final entries = _parseComposePs(result.stdout);
          serviceCount = entries.length;
          runningCount = entries.where(_isRunningEntry).length;
        }
      }

      return Success(
        DockerComposeStatus(
          dockerInstalled: dockerInstalled,
          composeInstalled: composeInstalled,
          projectPresent: await workspace.composeFile.exists(),
          running: runningCount > 0,
          serviceCount: serviceCount,
          runningCount: runningCount,
        ),
      );
    } catch (error) {
      return Failure(UnexpectedError('openvas_compose_status_failed: $error'));
    }
  }

  @override
  Future<Result<void>> pull({void Function(String line)? onLog}) {
    return _streamCompose('pull', onLog: onLog);
  }

  @override
  Future<Result<void>> up({void Function(String line)? onLog}) {
    // `--detach` es imprescindible: en modo adjunto el proceso no termina y el
    // Future quedaría pendiente para siempre.
    return _streamCompose('up', extra: const ['--detach'], onLog: onLog);
  }

  @override
  Future<Result<void>> stop() => _runCompose('stop');

  @override
  Future<Result<void>> down() => _runCompose('down');

  @override
  Future<Result<String?>> publishedUrl() async {
    try {
      final result = await _processRunner.run('hostname', const ['-I']);
      final ip = result.isSuccess ? _firstNonLoopbackIpv4(result.stdout) : null;
      return Success<String?>(
        ip == null ? '127.0.0.1:$bridgePort' : '$ip:$bridgePort',
      );
    } catch (_) {
      return const Success<String?>('127.0.0.1:9391');
    }
  }

  Future<Result<void>> _streamCompose(
    String action, {
    List<String> extra = const [],
    void Function(String line)? onLog,
  }) async {
    final prepared = await _prepareWorkspace();
    if (prepared.isFailure) return Failure(prepared.errorOrNull!);
    final workspace = prepared.valueOrNull!;
    final tail = <String>[];

    try {
      final handle = await _processRunner.start(
        'docker',
        _composeArgs(workspace, action, extra: extra),
      );
      final stdoutDone = handle.stdoutLines.forEach(
        (line) => _recordLine(line, tail, onLog),
      );
      final stderrDone = handle.stderrLines.forEach(
        (line) => _recordLine(line, tail, onLog),
      );
      await Future.wait([stdoutDone, stderrDone]);
      final exitCode = await handle.exitCode;
      if (exitCode != 0) {
        return Failure(
          CouldNotExecute(
            'openvas_compose_${action}_failed',
            details: _tailDetails(tail, exitCode),
          ),
        );
      }
      return const Success<void>(null);
    } catch (error) {
      return Failure(
        CouldNotExecute('openvas_compose_${action}_failed', details: '$error'),
      );
    }
  }

  Future<Result<void>> _runCompose(
    String action, {
    List<String> extra = const [],
  }) async {
    final prepared = await _prepareWorkspace();
    if (prepared.isFailure) return Failure(prepared.errorOrNull!);
    final workspace = prepared.valueOrNull!;

    try {
      final result = await _processRunner.run(
        'docker',
        _composeArgs(workspace, action, extra: extra),
      );
      if (!result.isSuccess) {
        return Failure(
          CouldNotExecute(
            'openvas_compose_${action}_failed',
            details: _tailText(
              result.stderrTrimmed.isNotEmpty
                  ? result.stderrTrimmed
                  : result.stdoutTrimmed,
            ),
          ),
        );
      }
      return const Success<void>(null);
    } catch (error) {
      return Failure(
        CouldNotExecute('openvas_compose_${action}_failed', details: '$error'),
      );
    }
  }

  Future<Result<_OpenVasWorkspace>> _prepareWorkspace() async {
    try {
      final Directory base;
      try {
        base = await _directoryResolver();
      } catch (error) {
        return Failure(
          UnexpectedError('openvas_support_directory_unavailable: $error'),
        );
      }

      final root = Directory('${base.path}/openvas');
      final bridge = Directory('${root.path}/bridge');
      await bridge.create(recursive: true);

      final composeFile = File('${root.path}/openvas-docker-compose.yaml');
      await _extractAsset(composeAsset, composeFile);
      await _extractAsset(
        bridgeDockerfileAsset,
        File('${bridge.path}/Dockerfile'),
      );
      await _extractAsset(
        bridgeRequirementsAsset,
        File('${bridge.path}/requirements.txt'),
      );
      await _extractAsset(bridgeAppAsset, File('${bridge.path}/app.py'));

      final envFile = File('${root.path}/.env');
      if (!await envFile.exists()) {
        final password = _generatePassword();
        await envFile.writeAsString(
          'GMP_PASSWORD=$password\nTZ=UTC\n',
          flush: true,
        );
      }
      // Se aplica siempre (no solo al crear): un `.env` restaurado sin
      // permisos debe quedar otra vez en 600 antes de contener el secreto.
      final chmod = await _processRunner.run('chmod', ['600', envFile.path]);
      if (!chmod.isSuccess) {
        return Failure(
          CouldNotExecute(
            'openvas_env_permissions_failed',
            details: _tailText(
              chmod.stderrTrimmed.isNotEmpty
                  ? chmod.stderrTrimmed
                  : chmod.stdoutTrimmed,
            ),
          ),
        );
      }

      return Success(
        _OpenVasWorkspace(composeFile: composeFile, envFile: envFile),
      );
    } catch (error) {
      return Failure(UnexpectedError('openvas_workspace_failed: $error'));
    }
  }

  /// Copia un asset solo si cambió, para no invalidar la caché de build de
  /// Docker en cada arranque.
  Future<void> _extractAsset(String assetKey, File target) async {
    final data = await rootBundle.load(assetKey);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (await target.exists()) {
      final existing = await target.readAsBytes();
      if (listEquals(existing, bytes)) return;
    }
    await target.parent.create(recursive: true);
    await target.writeAsBytes(bytes, flush: true);
  }

  List<String> _composeArgs(
    _OpenVasWorkspace workspace,
    String action, {
    List<String> extra = const [],
  }) {
    return <String>[
      'compose',
      '-f',
      workspace.composeFile.path,
      '--env-file',
      workspace.envFile.path,
      action,
      ...extra,
    ];
  }

  Future<bool> _commandWorks(String executable, List<String> arguments) async {
    try {
      final result = await _processRunner.run(executable, arguments);
      return result.isSuccess;
    } catch (_) {
      return false;
    }
  }

  List<Map<String, Object?>> _parseComposePs(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) return _asMaps(decoded);
      } on FormatException {
        return const [];
      }
      return const [];
    }

    final entries = <Map<String, Object?>>[];
    for (final line in const LineSplitter().convert(trimmed)) {
      final value = line.trim();
      if (value.isEmpty || !value.startsWith('{')) continue;
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) entries.add(decoded.cast<String, Object?>());
      } on FormatException {
        // Línea no JSON: se ignora y se sigue con el resto.
      }
    }
    return entries;
  }

  List<Map<String, Object?>> _asMaps(List<Object?> values) {
    final entries = <Map<String, Object?>>[];
    for (final value in values) {
      if (value is Map) entries.add(value.cast<String, Object?>());
    }
    return entries;
  }

  bool _isRunningEntry(Map<String, Object?> entry) {
    final state = (entry['State'] ?? entry['state'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (state.isNotEmpty) return state == 'running';
    final status = (entry['Status'] ?? entry['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    return status.startsWith('up') || status.contains('running');
  }

  void _recordLine(
    String line,
    List<String> tail,
    void Function(String line)? onLog,
  ) {
    final clean = line.trimRight();
    if (clean.isEmpty) return;
    onLog?.call(clean);
    tail.add(clean);
    if (tail.length > _maxTailLines) tail.removeAt(0);
  }

  String _tailDetails(List<String> lines, int exitCode) {
    if (lines.isEmpty) return 'exit code $exitCode';
    return lines.join('\n');
  }

  String _tailText(String text) {
    if (text.isEmpty) return text;
    final lines = const LineSplitter().convert(text);
    if (lines.length <= _maxTailLines) return text;
    return lines.sublist(lines.length - _maxTailLines).join('\n');
  }

  String? _firstNonLoopbackIpv4(String raw) {
    for (final token in raw.split(RegExp(r'\s+'))) {
      final candidate = token.trim();
      if (candidate.isEmpty || candidate.contains(':')) continue;
      if (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(candidate)) continue;
      if (candidate.startsWith('127.') || candidate == '0.0.0.0') continue;
      return candidate;
    }
    return null;
  }

  String _generatePassword() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final encoded = base64Url.encode(bytes).replaceAll('=', '');
    return encoded.substring(0, 32);
  }
}

final class _OpenVasWorkspace {
  const _OpenVasWorkspace({required this.composeFile, required this.envFile});

  final File composeFile;
  final File envFile;
}
