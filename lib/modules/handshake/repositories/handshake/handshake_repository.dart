import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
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
    this.liveHashProbeInterval = const Duration(seconds: 3),
    this.liveHashEmitInterval = const Duration(seconds: 15),
    this.deauthRetryInterval = const Duration(seconds: 15),
    this.deauthMaxDuration = const Duration(seconds: 8),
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

  /// How often the airmon live probe re-runs `hcxpcapngtool` on the growing
  /// `.cap` so the UI can notify a handshake before the capture ends.
  final Duration liveHashProbeInterval;

  /// Minimum time between `handshake.live_hash` emissions. The probe still
  /// runs at [liveHashProbeInterval] (needed for the auto-stop), but repeated
  /// detections inside this window are coalesced so the UI is not spammed.
  final Duration liveHashEmitInterval;

  /// How often an active airmon capture re-sends the deauth burst while it
  /// lasts. Each burst is one `aireplay-ng --deauth 5` per target.
  final Duration deauthRetryInterval;

  /// How long a single `aireplay-ng` burst may stay alive before the
  /// repository kills it. Some drivers keep `aireplay-ng --deauth 5` running
  /// for minutes, which would otherwise block every subsequent burst because
  /// the previous handle stays in the active-map.
  final Duration deauthMaxDuration;

  /// Dialect detected by the last [detectEnvironment] call. Command builders
  /// need it because 6.3.x still reports major version 6 but uses the new CLI.
  HcxVersion? _detectedVersion;

  /// `--exitoneapol` appeared in 6.3.2. Detect it once from `hcxdumptool -h`
  /// so 6.3.0/6.3.1 builds keep working instead of failing with an unknown
  /// option when "stop at first handshake" is enabled.
  bool? _exitOnEapolSupported;

  /// Fills [_detectedVersion] for headless callers that start a scan/capture
  /// without running the full environment check first.
  Future<void> _ensureVersion(HandshakeBackend? backend) async {
    if (_detectedVersion != null || backend != HandshakeBackend.hcx6) return;
    final dump = await _tryRun('hcxdumptool', const ['-v']);
    if (dump != null && dump.isSuccess) {
      _detectedVersion = _parser.parseVersion(dump.stdout);
    }
  }

  /// Adds `--exitoneapol=7` when the installed hcxdumptool supports it.
  ///
  /// The 7.x builder already adds the flag. 6.3.2+ also supports it, but
  /// 6.3.0/6.3.1 do not, so the repository checks the help output once.
  Future<HcxCommand> _withExitOnEapol(
    HcxCommand command,
    HandshakeConfig config,
  ) async {
    if (!config.stopAfterFirstHandshake ||
        config.targets.length != 1 ||
        command.arguments.any(
          (argument) => argument.startsWith('--exitoneapol'),
        )) {
      return command;
    }
    if (!await _supportsExitOnEapol()) return command;
    return HcxCommand(
      executable: command.executable,
      arguments: [...command.arguments, '--exitoneapol=7'],
      summary: command.summary,
    );
  }

  Future<bool> _supportsExitOnEapol() async {
    final cached = _exitOnEapolSupported;
    if (cached != null) return cached;
    final help = await _tryRun('hcxdumptool', const ['-h']);
    final text = '${help?.stdout ?? ''}\n${help?.stderr ?? ''}';
    final supported = text.contains('--exitoneapol');
    _exitOnEapolSupported = supported;
    return supported;
  }

  /// Wraps the native tool so a pipe gets line-buffered output. Without it,
  /// hcxdumptool block-buffers and the live console appears frozen.
  ///
  /// `airodump-ng` refreshes its table with `\r` instead of newlines, so
  /// line buffering still holds rows back; its capture runs fully unbuffered
  /// (`-o0 -e0`). The rest of the tools keep the line-buffered wrapper.
  static const String _lineBufferExecutable = 'stdbuf';

  @override
  Future<Result<HandshakeToolInfo>> detectEnvironment() async {
    try {
      final dump = await _tryRun('hcxdumptool', const ['-v']);
      final convert = await _tryRun('hcxpcapngtool', const ['-v']);
      final convertAvailable = convert != null && convert.isSuccess;
      final airmonAvailable = await _isInstalled('airmon-ng');
      final airodumpAvailable = await _isInstalled('airodump-ng');
      final hcxInfo = convertAvailable && dump != null && dump.isSuccess
          ? _parser.parseToolInfo(dump.stdout, convert.stdout)
          : null;
      _detectedVersion = hcxInfo?.version;
      final backends = <HandshakeBackend>[
        if (hcxInfo?.version == HcxVersion.v6 ||
            hcxInfo?.version == HcxVersion.v63)
          HandshakeBackend.hcx6,
        if (hcxInfo?.version == HcxVersion.v7) HandshakeBackend.hcx7,
        if (airmonAvailable && airodumpAvailable) HandshakeBackend.airmon,
      ];
      final info = HandshakeToolInfo(
        hcx: hcxInfo,
        convertToolVersion: convertAvailable
            ? _firstLine(convert.stdout)
            : null,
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
    await _ensureVersion(query.backend);
    final builder = _builderResolver.resolve(
      query.backend,
      version: _detectedVersion,
    )!;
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
    await _ensureVersion(query.backend);
    final builder = _builderResolver.resolve(
      query.backend,
      version: _detectedVersion,
    )!;
    HcxCaptureFilesPaths paths;
    try {
      paths = await _captureFiles.prepare(query.captureId);
    } catch (error) {
      return _failure(
        'handshake.output_prepare_failed',
        CouldNotExecute('hcx_output_prepare_failed', details: '$error'),
      );
    }
    final command = await _withExitOnEapol(
      builder.buildCapture(query.config, paths.pcapngPath),
      query.config,
    );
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
          'command': command.display,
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
    // Keep the raw dump when the user stopped the capture, the process
    // failed, conversion failed or no hash could be built. It is the only
    // recovery path after a power cut and the file is written by
    // hcxdumptool/airodump-ng while the capture runs.
    var keepRaw = query.keepRawCapture;
    try {
      final result = await _processRunner.run('hcxpcapngtool', [
        '-o',
        query.hashPath,
        query.pcapngPath,
      ]);
      if (!result.isSuccess) {
        keepRaw = true;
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
      var conversion = _parser.parseConversion(filtered);
      if (!conversion.hasHashes) {
        keepRaw = true;
        await _deleteQuietly(query.hashPath);
      }
      if (keepRaw) {
        conversion = conversion.copyWith(capturePath: query.pcapngPath);
      }
      _logger.info(
        'handshake.conversion_finished',
        conversion.hasHashes
            ? 'Handshake convertido a .22000.'
            : 'La captura no contenía hashes.',
        data: <String, Object?>{
          'hashCount': conversion.hashCount,
          'rawCaptureKept': keepRaw,
          'backend': query.backend.name,
        },
      );
      return Success(conversion);
    } catch (error) {
      keepRaw = true;
      await _deleteQuietly(query.hashPath);
      return _failure(
        'handshake.conversion_failed',
        CouldNotExecute(failureCode, details: '$error'),
      );
    } finally {
      if (!keepRaw) {
        await _deleteQuietly(query.pcapngPath);
      }
    }
  }

  Future<Result<HandshakeScanSession>> _startAirmonScan(
    StartHandshakeScanQuery query,
  ) async {
    try {
      final handle = await _start(
        HcxCommand(
          executable: 'sh',
          arguments: ['-c', airmonScanLoop(query.interfaceName)],
          summary:
              'Escucha de forma continua en modo gestionado y lista las '
              'redes cercanas sin detener NetworkManager.',
        ),
      );
      _logger.info(
        'handshake.scan_started',
        'Búsqueda continua de redes iniciada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'backend': query.backend.name,
          'continuous': true,
        },
      );
      return Success(
        HandshakeScanSession(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: handle.interrupt,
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
    final deauthHandles = <String, IProcessHandle>{};
    IProcessHandle? injectionHandle;
    Timer? deauthTimer;
    var deauthRunning = false;
    var deauthStopped = false;
    var deauthWarned = false;
    // Cancels the retry timer and interrupts every live `aireplay-ng`. Safe to
    // call more than once; the session calls it on stop, on airodump-ng exit
    // and on any startup failure.
    void stopDeauth() {
      deauthStopped = true;
      deauthTimer?.cancel();
      deauthTimer = null;
      injectionHandle?.interrupt();
      injectionHandle = null;
      for (final deauth in deauthHandles.values) {
        deauth.interrupt();
      }
      deauthHandles.clear();
    }

    try {
      await _releaseInterface(interfaceName);
      await _runQuietly('airmon-ng', const ['check', 'kill']);
      _logger.info(
        'handshake.airmon_starting',
        'Iniciando airmon-ng.',
        data: <String, Object?>{'interface': interfaceName},
      );
      final start = await _processRunner.run('airmon-ng', [
        'start',
        interfaceName,
      ]);
      var airmonStart = start;
      String? monitorName;
      if (!airmonStart.isSuccess) {
        // A previous run can leave `wlan0mon` behind. airmon-ng then refuses
        // to create another monitor interface with EOPNOTSUPP (-95). Reuse
        // the existing monitor instead of failing the whole capture.
        var existing = await _findExistingMonitor(interfaceName);
        _logger.warning(
          'handshake.airmon_start_failed',
          'airmon-ng no pudo crear el monitor; se buscará uno existente.',
          data: <String, Object?>{
            'exitCode': airmonStart.exitCode,
            'stdout': airmonStart.stdoutTrimmed,
            'stderr': airmonStart.stderrTrimmed,
            'existingMonitor': existing,
          },
        );

        // brcmfmac (Wi-Fi onboard de la Pi Zero 2 W) deja el monitor "colgado"
        // en el firmware después de `airmon-ng stop` aunque `iw dev` ya no lo
        // muestre. El driver devuelve EOPNOTSUPP al crear el siguiente. Se
        // recarga el módulo y se reintenta una vez.
        if (existing == null && _isStaleMonitorFailure(airmonStart)) {
          _logger.warning(
            'handshake.airmon_stale_monitor',
            'Monitor colgado en el driver; recargando el módulo Wi-Fi.',
            data: <String, Object?>{'interface': interfaceName},
          );
          if (await _reloadWirelessDriver(interfaceName)) {
            await _runQuietly('airmon-ng', const ['check', 'kill']);
            airmonStart = await _processRunner.run('airmon-ng', [
              'start',
              interfaceName,
            ]);
            if (airmonStart.isSuccess) {
              monitorName = await _resolveMonitorInterface(
                _parseMonitorInterface(airmonStart.stdout) ??
                    '${interfaceName}mon',
                interfaceName,
              );
            } else {
              existing = await _findExistingMonitor(interfaceName);
            }
          }
        }

        if (monitorName == null) {
          if (existing == null) {
            await _deleteQuietly(paths.hashPath);
            await _restoreNetworkManager(interfaceName);
            return _failure(
              'handshake.capture_start_failed',
              CouldNotExecute(
                'airmon_capture_start_failed',
                details: airmonStart.stderrTrimmed.isEmpty
                    ? airmonStart.stdoutTrimmed
                    : airmonStart.stderrTrimmed,
              ),
            );
          }
          monitorName = existing;
          _logger.warning(
            'handshake.monitor_reused',
            'Se reutiliza una interfaz monitor existente.',
            data: <String, Object?>{
              'interface': interfaceName,
              'monitor': existing,
            },
          );
        }
      } else {
        monitorName = await _resolveMonitorInterface(
          _parseMonitorInterface(airmonStart.stdout) ?? '${interfaceName}mon',
          interfaceName,
        );
      }
      monitor = monitorName;
      _logger.info(
        'handshake.monitor_ready',
        'Interfaz monitor lista para la captura.',
        data: <String, Object?>{
          'interface': interfaceName,
          'monitor': monitorName,
          'airmonStdout': airmonStart.stdoutTrimmed,
          'airmonStderr': airmonStart.stderrTrimmed,
        },
      );
      final builder =
          _builderResolver.resolve(HandshakeBackend.airmon)!
              as AirMonCommandBuilder;
      final resolvedBand = await _resolveAdapterBand(query.config, monitorName);
      final command = builder.buildCapture(
        query.config.copyWith(interfaceName: monitorName, band: resolvedBand),
        prefix,
      );
      final handle = await _start(command, unbuffered: true);
      // Active mode: `aireplay-ng` runs beside airodump-ng for the whole
      // capture. Check injection once and repeat one deauth burst per target
      // every [deauthRetryInterval] so the handshake keeps flowing.
      Future<void> runInjectionTest() async {
        final testCommand = builder.buildInjectionTest(
          query.config,
          monitorName!,
        );
        final output = <String>[];
        final subscriptions = <StreamSubscription<String>>[];
        IProcessHandle? testHandle;
        void onStreamError(Object error) {
          _logger.warning(
            'handshake.injection_stream_error',
            'Error en el stream de aireplay-ng --test.',
            data: <String, Object?>{'monitor': monitorName, 'error': '$error'},
          );
        }

        try {
          testHandle = await _start(testCommand);
          injectionHandle = testHandle;
          subscriptions
            ..add(
              testHandle.stdoutLines.listen(output.add, onError: onStreamError),
            )
            ..add(
              testHandle.stderrLines.listen(output.add, onError: onStreamError),
            );
          final finished = await Future.any<bool>([
            testHandle.exitCode.then((_) => true),
            Future<bool>.delayed(const Duration(seconds: 12), () => false),
          ]);
          if (!finished) testHandle.interrupt();
          final exit = finished ? await testHandle.exitCode : null;
          if (deauthStopped) return;
          final data = <String, Object?>{
            'monitor': monitorName,
            'exitCode': exit,
            'timedOut': !finished,
            'output': _truncateLog(output.join(' ')),
          };
          if (exit == 0) {
            _logger.info(
              'handshake.injection_test',
              'Inyección verificada con aireplay-ng --test.',
              data: data,
            );
          } else {
            _logger.warning(
              'handshake.injection_test',
              'La verificación de inyección no confirmó ACKs.',
              data: data,
            );
          }
        } catch (error) {
          testHandle?.interrupt();
          _logger.warning(
            'handshake.injection_test',
            'No se pudo ejecutar aireplay-ng --test.',
            data: <String, Object?>{'monitor': monitorName, 'error': '$error'},
          );
        } finally {
          if (identical(injectionHandle, testHandle)) injectionHandle = null;
          for (final subscription in subscriptions) {
            await subscription.cancel();
          }
        }
      }

      void inspectDeauthLine(String line) {
        if (deauthWarned) return;
        final ackMatch = RegExp(
          r'(\d+)\s+ACKs',
          caseSensitive: false,
        ).firstMatch(line);
        final zeroAcks = ackMatch?.group(1) == '0';
        final lower = line.toLowerCase();
        final injectionError =
            lower.contains('no such device') ||
            lower.contains('not on channel') ||
            lower.contains('injection is not working') ||
            lower.contains('monitor mode');
        if (!zeroAcks && !injectionError) return;
        deauthWarned = true;
        _logger.warning(
          'handshake.deauth_warning',
          'La desautenticación no está confirmando ACKs.',
          data: <String, Object?>{
            'line': _truncateLog(line),
            'zeroAcks': zeroAcks,
            'injectionError': injectionError,
          },
        );
      }

      Future<void> sendDeauthBurst() async {
        if (deauthStopped || deauthRunning) return;
        deauthRunning = true;
        try {
          for (final target in query.config.targets) {
            if (deauthStopped) break;
            if (deauthHandles.containsKey(target.bssid)) continue;
            final deauthCommand = builder.buildDeauth(
              query.config,
              monitorName!,
              target: target,
            );
            if (deauthCommand == null) continue;
            final deauthHandle = await _start(deauthCommand);
            if (deauthStopped) {
              deauthHandle.interrupt();
              continue;
            }
            deauthHandles[target.bssid] = deauthHandle;
            void onStreamError(Object error) {
              _logger.warning(
                'handshake.deauth_stream_error',
                'Error en el stream de desautenticación de aireplay-ng.',
                data: <String, Object?>{
                  'monitor': monitorName,
                  'target': target.bssid,
                  'error': '$error',
                },
              );
            }

            deauthHandle.stdoutLines.listen(
              inspectDeauthLine,
              onError: onStreamError,
            );
            deauthHandle.stderrLines.listen(
              inspectDeauthLine,
              onError: onStreamError,
            );
            unawaited(() async {
              try {
                await deauthHandle.exitCode.timeout(deauthMaxDuration);
              } on TimeoutException {
                deauthHandle.kill();
              } finally {
                if (identical(deauthHandles[target.bssid], deauthHandle)) {
                  deauthHandles.remove(target.bssid);
                }
              }
            }());
            _logger.info(
              'handshake.deauth_started',
              'Desautenticación activa iniciada.',
              data: <String, Object?>{
                'monitor': monitorName,
                'target': target.bssid,
              },
            );
          }
        } catch (error) {
          _logger.warning(
            'handshake.deauth_failed',
            'No se pudo iniciar la desautenticación de un objetivo.',
            data: <String, Object?>{'error': '$error'},
          );
        } finally {
          deauthRunning = false;
        }
      }

      if (!query.config.passive && query.config.targets.isNotEmpty) {
        unawaited(runInjectionTest());
        unawaited(sendDeauthBurst());
        deauthTimer = Timer.periodic(
          deauthRetryInterval,
          (_) => unawaited(sendDeauthBurst()),
        );
      }
      unawaited(handle.exitCode.then((_) => stopDeauth()));
      // Live probe: airodump-ng appends to the `.cap`, so a second
      // hcxpcapngtool pass on the growing file lets the UI notify a handshake
      // long before the capture ends. It is best-effort; the final conversion
      // remains the source of truth.
      StreamController<HandshakeConversion>? liveController;
      String? liveHashPath;
      Timer? liveTimer;
      var liveStopped = false;
      var liveProbing = false;
      var lastEapol = -1;
      var lastPmkid = -1;
      DateTime? lastEmit;
      Future<void> stopLive() async {
        if (liveStopped) return;
        liveStopped = true;
        liveTimer?.cancel();
        liveTimer = null;
        final path = liveHashPath;
        if (path != null) await _deleteQuietly(path);
        final controller = liveController;
        if (controller != null && !controller.isClosed) {
          await controller.close();
        }
      }

      if (await _isInstalled('hcxpcapngtool')) {
        final controller = StreamController<HandshakeConversion>();
        liveController = controller;
        final probePath = '${paths.hashPath}.live';
        liveHashPath = probePath;
        _logger.info(
          'handshake.live_probe_started',
          'Sonda de hashes en vivo iniciada.',
          data: <String, Object?>{
            'capture': capPath,
            'intervalMs': liveHashProbeInterval.inMilliseconds,
          },
        );
        final targetBssid = query.config.targets.length == 1
            ? query.config.targets.first.bssid
            : null;
        Future<void> probe() async {
          if (liveStopped || liveProbing) return;
          liveProbing = true;
          try {
            if (!await _captureFiles.exists(capPath)) return;
            final result = await _processRunner.run('hcxpcapngtool', [
              '-o',
              probePath,
              capPath,
            ]);
            if (!result.isSuccess) return;
            final lines = await _captureFiles.readLines(probePath);
            final filtered = _parser.filterHashLines(
              lines,
              targetBssid: targetBssid,
            );
            final conversion = _parser.parseConversion(filtered);
            if (!conversion.hasHashes) return;
            if (conversion.eapolCount == lastEapol &&
                conversion.pmkidCount == lastPmkid) {
              return;
            }
            final now = DateTime.now();
            final previousEmit = lastEmit;
            if (previousEmit != null &&
                now.difference(previousEmit) < liveHashEmitInterval) {
              // Keep `lastEapol`/`lastPmkid` untouched so the next probe past
              // the throttle window reports the accumulated counts.
              return;
            }
            lastEmit = now;
            lastEapol = conversion.eapolCount;
            lastPmkid = conversion.pmkidCount;
            _logger.info(
              'handshake.live_hash',
              'Hash detectado en vivo sobre el .cap en crecimiento.',
              data: <String, Object?>{
                'capture': capPath,
                'eapol': conversion.eapolCount,
                'pmkid': conversion.pmkidCount,
              },
            );
            if (!controller.isClosed) controller.add(conversion);
          } catch (_) {
            // Best-effort: a partial `.cap` can fail mid-write.
          } finally {
            liveProbing = false;
          }
        }

        liveTimer = Timer.periodic(
          liveHashProbeInterval,
          (_) => unawaited(probe()),
        );
        unawaited(handle.exitCode.then((_) => stopLive()));
      }
      _logger.info(
        'handshake.capture_started',
        'Captura de handshake iniciada.',
        data: <String, Object?>{
          'interface': interfaceName,
          'monitor': monitor,
          'target': query.config.target?.bssid,
          'targets': query.config.targets.length,
          'passive': query.config.passive,
          'backend': query.backend.name,
          'stopAfterFirstHandshake': query.config.stopAfterFirstHandshake,
          'band': resolvedBand.name,
          'durationMinutes': query.config.durationMinutes,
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
          liveHashes: liveController?.stream,
          effectiveBand: resolvedBand,
          stop: () {
            unawaited(stopLive());
            stopDeauth();
            _logger.info(
              'handshake.capture_stop_requested',
              'Detención de captura solicitada.',
              data: <String, Object?>{
                'monitor': monitor,
                'targets': query.config.targets.length,
                'backend': query.backend.name,
              },
            );
            handle.interrupt();
          },
        ),
      );
    } catch (error) {
      stopDeauth();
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
      _logger.info(
        'handshake.monitor_stopping',
        'Deteniendo la interfaz monitor.',
        data: <String, Object?>{'monitor': monitor},
      );
      await _runQuietly('airmon-ng', ['stop', monitor]);
      // airmon-ng can report success but leave wlan0mon behind; delete it
      // defensively so the next capture does not hit EOPNOTSUPP (-95).
      await _runQuietly('iw', ['dev', monitor, 'del']);
    }
    if (query.interfaceName.isNotEmpty) {
      await _restoreNetworkManager(query.interfaceName);
    }
    if (!query.canConvert) {
      _logger.warning(
        'handshake.conversion_skipped',
        'hcxpcapngtool no está instalado; se conserva el .cap.',
        data: <String, Object?>{'capture': query.pcapngPath},
      );
      return Success(HandshakeConversion.empty(capturePath: query.pcapngPath));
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

  /// Resolves [config]'s `auto` band against the real adapter capabilities.
  ///
  /// `airodump-ng --band abg` makes the BCM43430 of the Pi Zero 2 W fail to
  /// hop bands, so an `auto` request is narrowed with `iw` to `bg` (2.4 only)
  /// or `a` (5 only). Detection never aborts the capture: any failure keeps
  /// the legacy `abg` behaviour and is logged as a warning.
  Future<HandshakeBand> _resolveAdapterBand(
    HandshakeConfig config,
    String interfaceName,
  ) async {
    if (config.band != HandshakeBand.auto) return config.band;
    Set<int>? bands;
    try {
      final info = await _tryRun('iw', ['dev', interfaceName, 'info']);
      final phy = info == null || !info.isSuccess
          ? null
          : RegExp(r'wiphy\s+(\d+)').firstMatch(info.stdout)?.group(1);
      if (phy != null) {
        final phyInfo = await _tryRun('iw', ['phy', 'phy$phy', 'info']);
        if (phyInfo != null && phyInfo.isSuccess) {
          bands = _parser.parseSupportedBands(phyInfo.stdout);
        }
      }
    } catch (error) {
      _logger.warning(
        'handshake.band_detection_failed',
        'No se pudieron detectar las bandas del adaptador.',
        data: <String, Object?>{'interface': interfaceName, 'error': '$error'},
      );
      return HandshakeBand.auto;
    }
    if (bands == null || bands.isEmpty) {
      _logger.warning(
        'handshake.band_detection_failed',
        'No se pudieron detectar las bandas del adaptador.',
        data: <String, Object?>{'interface': interfaceName},
      );
      return HandshakeBand.auto;
    }
    final resolved = resolveBandForAdapter(config.band, bands);
    _logger.info(
      'handshake.band_resolved',
      'Banda de captura ajustada al adaptador.',
      data: <String, Object?>{
        'interface': interfaceName,
        'requested': config.band.name,
        'resolved': resolved.name,
        'bands': bands.toList()..sort(),
      },
    );
    return resolved;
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

  /// True when `airmon-ng start` failed because brcmfmac still believes a
  /// previous monitor interface exists (EOPNOTSUPP / "already a monitor").
  bool _isStaleMonitorFailure(CommandResult result) {
    final text = '${result.stdout} ${result.stderr}'.toLowerCase();
    return result.exitCode == 95 ||
        text.contains('eopnotsupp') ||
        text.contains('operation not supported') ||
        text.contains('already a monitor');
  }

  /// Reloads the onboard brcmfmac module to clear a stale monitor vif.
  ///
  /// Returns `true` only when the interface is visible again. On other
  /// drivers (e.g. an external USB adapter) it is a no-op so the caller can
  /// keep the original failure.
  Future<bool> _reloadWirelessDriver(String interfaceName) async {
    final sysfs = '/sys/class/net/$interfaceName/device/driver';
    final driver = await _tryRun('readlink', ['-f', sysfs]);
    if (driver == null ||
        !driver.isSuccess ||
        !driver.stdoutTrimmed.endsWith('brcmfmac')) {
      return false;
    }

    await _runQuietly('ip', ['link', 'set', interfaceName, 'down']);
    final removed = await _tryRun('modprobe', const ['-r', 'brcmfmac']);
    if (removed == null || !removed.isSuccess) return false;
    final loaded = await _tryRun('modprobe', const ['brcmfmac']);
    if (loaded == null || !loaded.isSuccess) return false;

    // The SDIO firmware takes a few seconds to re-enumerate wlan0.
    for (var attempt = 0; attempt < 40; attempt++) {
      final probe = await _tryRun('iw', ['dev', interfaceName, 'info']);
      if (probe != null && probe.isSuccess) return true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  /// Finds an already existing monitor interface, preferring `<iface>mon`.
  Future<String?> _findExistingMonitor(String interfaceName) async {
    final result = await _processRunner.run('iw', ['dev']);
    if (!result.isSuccess) return null;
    final preferred = '${interfaceName}mon';
    final monitors = <String>[];
    String? current;
    for (final line in result.stdout.split('\n')) {
      final iface = RegExp(r'^\s*Interface\s+(\S+)\s*$').firstMatch(line);
      if (iface != null) {
        current = iface.group(1);
        continue;
      }
      if (current != null && line.trim() == 'type monitor') {
        monitors.add(current);
        current = null;
      }
    }
    if (monitors.contains(preferred)) return preferred;
    return monitors.isEmpty ? null : monitors.first;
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

  /// Keeps log evidence short enough for a 3.5" console and the log file.
  String _truncateLog(String value, [int maxLength = 300]) {
    final clean = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length <= maxLength
        ? clean
        : '${clean.substring(0, maxLength)}…';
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

  Future<IProcessHandle> _start(HcxCommand command, {bool unbuffered = false}) {
    return _processRunner.start(_lineBufferExecutable, [
      if (unbuffered) ...['-o0', '-e0'] else ...['-oL', '-eL'],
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
