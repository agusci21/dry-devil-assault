import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/i_handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/capture_command_builder.dart';
import 'package:dry_devil/modules/handshake/services/parser/i_handshake_parser.dart';

/// `IHandshakeRepository` implementation over [IProcessRunner].
///
/// The repository only knows about process output and files; it does not emit
/// UI state or persist history.
final class HandshakeRepository implements IHandshakeRepository {
  HandshakeRepository({
    required IProcessRunner processRunner,
    required IHcxCaptureFiles captureFiles,
    required IHandshakeParser parser,
    CaptureCommandBuilderResolver builderResolver =
        const CaptureCommandBuilderResolver(),
    IAppLogger? logger,
  }) : _processRunner = processRunner,
       _captureFiles = captureFiles,
       _parser = parser,
       _builderResolver = builderResolver,
       _logger = logger ?? const NoopAppLogger();

  final IProcessRunner _processRunner;
  final IHcxCaptureFiles _captureFiles;
  final IHandshakeParser _parser;
  final CaptureCommandBuilderResolver _builderResolver;
  final IAppLogger _logger;

  /// Wraps the native tool so a pipe gets line-buffered output. Without it,
  /// hcxdumptool block-buffers and the live console appears frozen.
  static const String _lineBufferExecutable = 'stdbuf';

  @override
  Future<Result<HandshakeToolInfo>> detectEnvironment() async {
    try {
      final dump = await _tryRun('hcxdumptool', const ['-v']);
      final convert = await _tryRun('hcxpcapngtool', const ['-v']);
      if (convert == null || !convert.isSuccess) {
        final details = convert == null
            ? 'No se encontró hcxpcapngtool.'
            : convert.stderrTrimmed.isEmpty
            ? 'No se encontró hcxpcapngtool.'
            : convert.stderrTrimmed;
        return _failure(
          'handshake.tools_missing',
          CouldNotExecute('hcxpcapngtool_not_found', details: details),
        );
      }
      final airmonAvailable = await _isInstalled('airmon-ng');
      final airodumpAvailable = await _isInstalled('airodump-ng');
      final hcxInfo = dump != null && dump.isSuccess
          ? _parser.parseToolInfo(dump.stdout, convert.stdout)
          : null;
      final backends = <HandshakeBackend>[
        if (hcxInfo?.version == HcxVersion.v6) HandshakeBackend.hcx6,
        if (hcxInfo?.version == HcxVersion.v7) HandshakeBackend.hcx7,
        if (airmonAvailable && airodumpAvailable) HandshakeBackend.airmon,
      ];
      final info = HandshakeToolInfo(
        hcx: hcxInfo,
        convertToolVersion: _firstLine(convert.stdout),
        airmonAvailable: airmonAvailable,
        airodumpAvailable: airodumpAvailable,
        availableBackends: List<HandshakeBackend>.unmodifiable(backends),
      );
      if (!info.hasAny) {
        return _failure(
          'handshake.tools_missing',
          CouldNotExecute(
            'no_capture_backend',
            details: 'No hay ningún backend de captura instalado.',
          ),
        );
      }
      _logger.info(
        'handshake.tools_ready',
        'Herramientas de captura disponibles.',
        data: <String, Object?>{
          'backends': backends.map((backend) => backend.name).join(','),
          if (hcxInfo != null) 'hcxVersion': hcxInfo.version.name,
        },
      );
      return Success(info);
    } catch (error) {
      return _failure(
        'handshake.environment_failed',
        CouldNotExecute('hcx_environment_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<bool>> isRoot() async {
    try {
      final result = await _processRunner.run('id', const ['-u']);
      if (!result.isSuccess) {
        return _failure(
          'handshake.privilege_check_failed',
          CouldNotExecute(
            'hcx_privilege_check_failed',
            details: result.stderrTrimmed.isEmpty
                ? 'No se pudo comprobar el usuario.'
                : result.stderrTrimmed,
          ),
        );
      }
      return Success(result.stdoutTrimmed == '0');
    } catch (error) {
      return _failure(
        'handshake.privilege_check_failed',
        CouldNotExecute('hcx_privilege_check_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<List<WirelessInterface>>> listInterfaces() async {
    try {
      final devices = await _processRunner.run('iw', const ['dev']);
      if (!devices.isSuccess) {
        return _failure(
          'handshake.interfaces_failed',
          CouldNotExecute(
            'wireless_interfaces_failed',
            details: devices.stderrTrimmed.isEmpty
                ? 'No se pudieron listar las interfaces WiFi.'
                : devices.stderrTrimmed,
          ),
        );
      }
      final list = await _processRunner.run('iw', const ['list']);
      return Success(
        _parser.parseInterfaces(
          devicesOutput: devices.stdout,
          listOutput: list.isSuccess ? list.stdout : '',
        ),
      );
    } catch (error) {
      return _failure(
        'handshake.interfaces_failed',
        CouldNotExecute('wireless_interfaces_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<HandshakeScanSession>> startScan(
    StartHandshakeScanQuery query,
  ) async {
    if (query.backend == HandshakeBackend.airmon) {
      return _startAirmonScan(query);
    }
    final builder = _builderResolver.resolve(query.backend)!;
    final command = builder.buildScan(
      HandshakeConfig(interfaceName: query.interfaceName),
    );
    await _releaseInterface(query.interfaceName);
    try {
      final handle = await _start(command);
      _logger.info(
        'handshake.scan_started',
        'Búsqueda de redes iniciada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'backend': query.backend.name,
        },
      );
      return Success(
        HandshakeScanSession(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: handle.interrupt,
          mode: WirelessInterfaceMode.monitor,
        ),
      );
    } catch (error) {
      await _restoreNetworkManager(query.interfaceName);
      return _failure(
        'handshake.scan_start_failed',
        CouldNotExecute('hcx_scan_start_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<HandshakeSession>> startCapture(
    StartHandshakeCaptureQuery query,
  ) async {
    if (query.backend == HandshakeBackend.airmon) {
      return _startAirmonCapture(query);
    }
    final builder = _builderResolver.resolve(query.backend)!;
    HcxCaptureFilesPaths paths;
    try {
      paths = await _captureFiles.prepare(query.captureId);
    } catch (error) {
      return _failure(
        'handshake.output_prepare_failed',
        CouldNotExecute('hcx_output_prepare_failed', details: '$error'),
      );
    }
    final command = builder.buildCapture(query.config, paths.pcapngPath);
    await _releaseInterface(query.config.interfaceName);
    try {
      final handle = await _start(command);
      _logger.info(
        'handshake.capture_started',
        'Captura de handshake iniciada.',
        data: <String, Object?>{
          'interface': query.config.interfaceName,
          'target': query.config.target?.bssid,
          'passive': query.config.passive,
          'backend': query.backend.name,
        },
      );
      return Success(
        HandshakeSession(
          pcapngPath: paths.pcapngPath,
          hashPath: paths.hashPath,
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: handle.interrupt,
        ),
      );
    } catch (error) {
      await _deleteQuietly(paths.pcapngPath);
      await _deleteQuietly(paths.hashPath);
      await _restoreNetworkManager(query.config.interfaceName);
      return _failure(
        'handshake.capture_start_failed',
        CouldNotExecute('hcx_capture_start_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<HandshakeConversion>> finishCapture(
    FinishHandshakeCaptureQuery query,
  ) async {
    if (query.backend == HandshakeBackend.airmon) {
      return _finishAirmonCapture(query);
    }
    return _convertCapture(query, failureCode: 'hcx_conversion_failed');
  }

  Future<Result<HandshakeConversion>> _convertCapture(
    FinishHandshakeCaptureQuery query, {
    required String failureCode,
  }) async {
    try {
      final result = await _processRunner.run('hcxpcapngtool', [
        '-o',
        query.hashPath,
        query.pcapngPath,
      ]);
      if (!result.isSuccess) {
        await _deleteQuietly(query.hashPath);
        return _failure(
          'handshake.conversion_failed',
          CouldNotExecute(
            failureCode,
            details: result.stderrTrimmed.isEmpty
                ? result.stdoutTrimmed
                : result.stderrTrimmed,
          ),
        );
      }
      final lines = await _captureFiles.readLines(query.hashPath);
      final filtered = _parser.filterHashLines(
        lines,
        targetBssid: query.targetBssid,
      );
      if (query.targetBssid != null) {
        await _captureFiles.writeLines(query.hashPath, filtered);
      }
      final conversion = _parser.parseConversion(filtered);
      if (!conversion.hasHashes) {
        await _deleteQuietly(query.hashPath);
      }
      _logger.info(
        'handshake.conversion_finished',
        conversion.hasHashes
            ? 'Handshake convertido a .22000.'
            : 'La captura no contenía hashes.',
        data: <String, Object?>{
          'hashCount': conversion.hashCount,
          'backend': query.backend.name,
        },
      );
      return Success(conversion);
    } catch (error) {
      await _deleteQuietly(query.hashPath);
      return _failure(
        'handshake.conversion_failed',
        CouldNotExecute(failureCode, details: '$error'),
      );
    } finally {
      await _deleteQuietly(query.pcapngPath);
    }
  }

  Future<Result<HandshakeScanSession>> _startAirmonScan(
    StartHandshakeScanQuery query,
  ) async {
    try {
      final result = await _processRunner.run('iw', [
        'dev',
        query.interfaceName,
        'scan',
      ]);
      if (!result.isSuccess) {
        return _failure(
          'handshake.scan_start_failed',
          CouldNotExecute(
            'airmon_scan_failed',
            details: result.stderrTrimmed.isEmpty
                ? result.stdoutTrimmed
                : result.stderrTrimmed,
          ),
        );
      }
      final accessPoints = _parser.parseIwScan(result.stdout);
      _logger.info(
        'handshake.scan_started',
        'Búsqueda de redes iniciada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'backend': query.backend.name,
          'accessPoints': accessPoints.length,
        },
      );
      return Success(
        HandshakeScanSession(
          stdoutLines: Stream<String>.empty(),
          stderrLines: Stream<String>.empty(),
          exitCode: Future<int>.value(0),
          stop: _noop,
          accessPoints: accessPoints,
          mode: WirelessInterfaceMode.managed,
        ),
      );
    } catch (error) {
      return _failure(
        'handshake.scan_start_failed',
        CouldNotExecute('airmon_scan_failed', details: '$error'),
      );
    }
  }

  Future<Result<HandshakeSession>> _startAirmonCapture(
    StartHandshakeCaptureQuery query,
  ) async {
    final interfaceName = query.config.interfaceName;
    HcxCaptureFilesPaths paths;
    try {
      paths = await _captureFiles.prepare(query.captureId);
    } catch (error) {
      return _failure(
        'handshake.output_prepare_failed',
        CouldNotExecute('hcx_output_prepare_failed', details: '$error'),
      );
    }
    final prefix = _stripExtension(paths.pcapngPath, '.pcapng');
    final capPath = '$prefix-01.cap';
    String? monitor;
    try {
      await _releaseInterface(interfaceName);
      await _runQuietly('airmon-ng', const ['check', 'kill']);
      final start = await _processRunner.run('airmon-ng', [
        'start',
        interfaceName,
      ]);
      if (!start.isSuccess) {
        await _deleteQuietly(paths.hashPath);
        await _restoreNetworkManager(interfaceName);
        return _failure(
          'handshake.capture_start_failed',
          CouldNotExecute(
            'airmon_capture_start_failed',
            details: start.stderrTrimmed.isEmpty
                ? start.stdoutTrimmed
                : start.stderrTrimmed,
          ),
        );
      }
      final monitorName = await _resolveMonitorInterface(
        _parseMonitorInterface(start.stdout) ?? '${interfaceName}mon',
        interfaceName,
      );
      monitor = monitorName;
      final builder = _builderResolver.resolve(HandshakeBackend.airmon)!;
      final command = builder.buildCapture(
        query.config.copyWith(interfaceName: monitorName),
        prefix,
      );
      final handle = await _start(command);
      IProcessHandle? deauthHandle;
      final deauthCommand = const AirMonCommandBuilder().buildDeauth(
        query.config,
        monitorName,
      );
      if (deauthCommand != null) {
        try {
          deauthHandle = await _start(deauthCommand);
          deauthHandle.stdoutLines.listen((_) {});
          deauthHandle.stderrLines.listen((_) {});
        } catch (_) {
          handle.kill();
          rethrow;
        }
      }
      _logger.info(
        'handshake.capture_started',
        'Captura de handshake iniciada.',
        data: <String, Object?>{
          'interface': interfaceName,
          'monitor': monitor,
          'target': query.config.target?.bssid,
          'passive': query.config.passive,
          'backend': query.backend.name,
        },
      );
      return Success(
        HandshakeSession(
          pcapngPath: capPath,
          hashPath: paths.hashPath,
          monitorInterface: monitor,
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: () {
            handle.interrupt();
            deauthHandle?.interrupt();
          },
        ),
      );
    } catch (error) {
      final activeMonitor = monitor;
      if (activeMonitor != null) {
        await _runQuietly('airmon-ng', ['stop', activeMonitor]);
      }
      await _deleteQuietly(capPath);
      await _deleteQuietly(paths.pcapngPath);
      await _deleteQuietly(paths.hashPath);
      await _restoreNetworkManager(interfaceName);
      return _failure(
        'handshake.capture_start_failed',
        CouldNotExecute('airmon_capture_start_failed', details: '$error'),
      );
    }
  }

  Future<Result<HandshakeConversion>> _finishAirmonCapture(
    FinishHandshakeCaptureQuery query,
  ) async {
    final monitor = query.monitorInterface;
    if (monitor != null && monitor.isNotEmpty) {
      final stopped = await _runQuietly('airmon-ng', ['stop', monitor]);
      if (!stopped) {
        await _runQuietly('iw', ['dev', monitor, 'del']);
      }
    }
    if (query.interfaceName.isNotEmpty) {
      await _restoreNetworkManager(query.interfaceName);
    }
    return _convertCapture(query, failureCode: 'airmon_conversion_failed');
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await _captureFiles.deleteFile(path);
    } catch (_) {
      // Best-effort cleanup: a failed delete must not hide the capture result.
    }
  }

  /// Releases the interface from NetworkManager before hcxdumptool takes it.
  ///
  /// `nmcli` is not enough on some systems: NetworkManager can re-manage the
  /// interface while rcascan/capture is running. The service is stopped while
  /// the module owns the adapter and restarted from the reconnect action.
  Future<void> _releaseInterface(String interfaceName) async {
    await _runQuietly('nmcli', ['device', 'disconnect', interfaceName]);
    await _runQuietly('nmcli', [
      'device',
      'set',
      interfaceName,
      'managed',
      'no',
    ]);
    await _runQuietly('systemctl', ['stop', 'NetworkManager']);
    await _runQuietly('systemctl', ['stop', 'wpa_supplicant']);
  }

  Future<void> _restoreNetworkManager(String interfaceName) async {
    await _runQuietly('systemctl', ['start', 'NetworkManager']);
    await _runQuietly('systemctl', ['start', 'wpa_supplicant']);
    await _runQuietly('systemctl', ['start', 'avahi-daemon']);
    await _runQuietly('nmcli', [
      'device',
      'set',
      interfaceName,
      'managed',
      'yes',
    ]);
    await _runQuietly('nmcli', ['device', 'connect', interfaceName]);
  }

  @override
  Future<Result<InterfaceRestoreResult>> restoreManagedInterface(
    RestoreManagedInterfaceQuery query,
  ) async {
    try {
      final info = await _processRunner.run('iw', [
        'dev',
        query.interfaceName,
        'info',
      ]);
      if (!info.isSuccess) {
        return _failure(
          'handshake.interface_mode_unknown',
          CouldNotExecute(
            'interface_mode_unknown',
            details: info.stderrTrimmed.isEmpty
                ? 'No se pudo leer el modo de la interfaz.'
                : info.stderrTrimmed,
          ),
        );
      }
      final mode = _parser.parseInterfaceMode(info.stdout);
      if (mode == WirelessInterfaceMode.unknown) {
        return _failure(
          'handshake.interface_mode_unknown',
          const CouldNotExecute('interface_mode_unknown'),
        );
      }
      final wasMonitor = mode == WirelessInterfaceMode.monitor;
      if (wasMonitor) {
        await _releaseInterface(query.interfaceName);
        await _runQuietly('ip', ['link', 'set', query.interfaceName, 'down']);
        final managed = await _processRunner.run('iw', [
          'dev',
          query.interfaceName,
          'set',
          'type',
          'managed',
        ]);
        await _runQuietly('ip', ['link', 'set', query.interfaceName, 'up']);
        if (!managed.isSuccess) {
          return _failure(
            'handshake.interface_restore_failed',
            CouldNotExecute(
              'interface_restore_failed',
              details: managed.stderrTrimmed.isEmpty
                  ? 'No se pudo cambiar la interfaz a modo gestionado.'
                  : managed.stderrTrimmed,
            ),
          );
        }
      }
      await _restoreNetworkManager(query.interfaceName);
      _logger.info(
        'handshake.interface_restored',
        'Interfaz WiFi restaurada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'wasMonitor': wasMonitor,
        },
      );
      return Success(InterfaceRestoreResult(wasMonitor: wasMonitor));
    } catch (error) {
      return _failure(
        'handshake.interface_restore_failed',
        CouldNotExecute('interface_restore_failed', details: '$error'),
      );
    }
  }

  Future<bool> _runQuietly(String executable, List<String> arguments) async {
    try {
      final result = await _processRunner.run(executable, arguments);
      if (!result.isSuccess) {
        _logger.warning(
          'handshake.optional_command_failed',
          '$executable no completó la operación; se continúa.',
          data: <String, Object?>{
            'executable': executable,
            'args': arguments,
            'exitCode': result.exitCode,
            if (result.stderrTrimmed.isNotEmpty) 'stderr': result.stderrTrimmed,
          },
        );
        return false;
      }
      return true;
    } catch (error) {
      _logger.warning(
        'handshake.optional_command_failed',
        '$executable no está disponible; se continúa.',
        data: <String, Object?>{
          'executable': executable,
          'args': arguments,
          'error': '$error',
        },
      );
      return false;
    }
  }

  Future<bool> _isInstalled(String executable) async {
    try {
      final result = await _processRunner.run('which', [executable]);
      return result.isSuccess;
    } catch (_) {
      return false;
    }
  }

  Future<CommandResult?> _tryRun(
    String executable,
    List<String> arguments,
  ) async {
    try {
      return await _processRunner.run(executable, arguments);
    } catch (_) {
      return null;
    }
  }

  /// Extracts the monitor interface reported by `airmon-ng start`.
  String? _parseMonitorInterface(String output) {
    const patterns = <String>[
      r'on\s+\[phy\d+\]([A-Za-z0-9_]+)',
      r'monitor mode vif enabled.*?\[phy\d+\]([A-Za-z0-9_]+)',
      r'\(monitor mode enabled on ([A-Za-z0-9_]+)\)',
    ];
    for (final pattern in patterns) {
      final match = RegExp(pattern).firstMatch(output);
      if (match != null) return match.group(1);
    }
    return null;
  }

  /// Verifies the monitor interface with `iw`, falling back to `<iface>mon`.
  Future<String> _resolveMonitorInterface(
    String candidate,
    String interfaceName,
  ) async {
    final fallback = '${interfaceName}mon';
    final candidates = <String>[candidate, if (candidate != fallback) fallback];
    for (final name in candidates) {
      final info = await _processRunner.run('iw', ['dev', name, 'info']);
      if (info.isSuccess) return name;
    }
    _logger.warning(
      'handshake.monitor_unverified',
      'No se pudo verificar la interfaz monitor; se usa $candidate.',
    );
    return candidate;
  }

  String _firstLine(String output) {
    for (final line in output.split('\n')) {
      final clean = line.trim();
      if (clean.isNotEmpty) return clean;
    }
    return '';
  }

  String _stripExtension(String path, String extension) {
    return path.endsWith(extension)
        ? path.substring(0, path.length - extension.length)
        : path;
  }

  static void _noop() {}

  Future<IProcessHandle> _start(HcxCommand command) {
    return _processRunner.start(_lineBufferExecutable, [
      '-oL',
      '-eL',
      command.executable,
      ...command.arguments,
    ]);
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
