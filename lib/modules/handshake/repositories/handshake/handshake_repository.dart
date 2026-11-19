import 'dart:async';
import 'dart:math';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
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
    this.deauthRetryInterval = const Duration(seconds: 10),
    this.deauthMaxDuration = const Duration(seconds: 8),
    this.deauthFailureBackoffMax = const Duration(seconds: 20),
    this.injectionRetryDelay = const Duration(seconds: 2),
    this.injectionMaxAttempts = 3,
    this.injectionTestTimeout = const Duration(seconds: 12),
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

  /// How long the deauth worker waits after a burst that injected correctly
  /// before sending the next one. Each burst is one `aireplay-ng --deauth 10`
  /// per target.
  final Duration deauthRetryInterval;

  /// How long a single `aireplay-ng` burst may stay alive before the
  /// repository kills it. Some drivers keep `aireplay-ng --deauth 10` running
  /// for minutes, which would otherwise block the worker. A timed-out burst is
  /// retried; the capture is never stopped for it.
  final Duration deauthMaxDuration;

  /// Upper bound for the exponential backoff applied after failed deauth
  /// bursts. The worker keeps retrying forever; this only caps the wait.
  final Duration deauthFailureBackoffMax;

  /// Base delay of the exponential backoff applied after failed deauth bursts:
  /// `injectionRetryDelay * 2^(failures - 1)`, capped by
  /// [deauthFailureBackoffMax].
  final Duration injectionRetryDelay;

  /// Legacy: the old injection-test flow capped retries and fell back to
  /// passive after this many attempts. The deauth worker keeps retrying
  /// forever and ignores it; kept so existing callers/tests still compile.
  final int injectionMaxAttempts;

  /// Legacy: timeout of the removed `aireplay-ng --test` step. Ignored by the
  /// deauth worker; kept so existing callers/tests still compile.
  final Duration injectionTestTimeout;

  /// Last output of the `iw dev <name> info` probe used by
  /// [_resolveMonitorInterface], for the recovery diagnostics.
  String _lastMonitorProbeOutput = '';

  /// NetworkManager profile that was active on each interface before
  /// [_releaseInterface] stopped the service, so it can be brought back up
  /// by name instead of guessing with `nmcli device connect`.
  final Map<String, String> _savedConnections = <String, String>{};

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

  /// Adds `--exitoneapol=15` when the installed hcxdumptool supports it.
  ///
  /// Bits: 1 = PMKID, 2 = M1M2M3, 4 = M1M2, 8 = M1M2ROGUE, so 15 = 1+2+4+8
  /// covers every usable handshake form (active captures usually produce
  /// M1M2ROGUE). The 7.x builder already adds the flag. 6.3.2+ also supports
  /// it, but 6.3.0/6.3.1 do not, so the repository checks the help output
  /// once.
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
      arguments: [...command.arguments, '--exitoneapol=15'],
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
    await _detachForScan(query.interfaceName);
    try {
      final handle = await _start(command);
      _logger.info(
        'handshake.scan_started',
        'Búsqueda de redes iniciada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'backend': query.backend.name,
          'windowSeconds': query.scanWindow.inSeconds,
        },
      );
      return Success(
        _scanSession(
          handle,
          interfaceName: query.interfaceName,
          scanWindow: query.scanWindow,
        ),
      );
    } catch (error) {
      await _reattachToNetworkManager(query.interfaceName);
      return _failure(
        'handshake.scan_start_failed',
        CouldNotExecute('hcx_scan_start_failed', details: '$error'),
      );
    }
  }

  /// Wraps a discovery process as the scan session for one scan window.
  ///
  /// [mode] is the interface mode the discovery runs in (managed for the
  /// airmon `nmcli` loop, monitor for the hcx rcascan). Discovery never stops
  /// NetworkManager, but it does take the interface away from it, so the
  /// repository restores it as soon as the process exits. The window and an
  /// operator stop both interrupt the process; a fallback timer reattaches the
  /// interface when the process ignores SIGINT.
  HandshakeScanSession _scanSession(
    IProcessHandle handle, {
    required String interfaceName,
    required Duration scanWindow,
    WirelessInterfaceMode mode = WirelessInterfaceMode.monitor,
  }) {
    var restored = false;
    Future<void> restoreOnce() async {
      if (restored) return;
      restored = true;
      await _reattachToNetworkManager(interfaceName);
    }

    Timer? windowTimer;
    Timer? stopFallbackTimer;

    // Created before awaiting the exit code so a process that exits
    // immediately can cancel it in the `finally` below.
    windowTimer = Timer(scanWindow, () {
      _logger.info(
        'handshake.scan_window_elapsed',
        'La ventana de búsqueda de redes terminó; se detiene el escaneo.',
        data: <String, Object?>{
          'interface': interfaceName,
          'windowSeconds': scanWindow.inSeconds,
        },
      );
      handle.interrupt();
    });

    unawaited(() async {
      try {
        await handle.exitCode;
      } catch (error) {
        _logger.warning(
          'handshake.scan_exit_failed',
          'El escaneo terminó con un error al leer el código de salida.',
          data: <String, Object?>{
            'interface': interfaceName,
            'error': '$error',
          },
        );
      } finally {
        windowTimer?.cancel();
        stopFallbackTimer?.cancel();
        await restoreOnce();
      }
    }());

    void stop() {
      windowTimer?.cancel();
      windowTimer = null;
      handle.interrupt();
      stopFallbackTimer?.cancel();
      stopFallbackTimer = Timer(const Duration(seconds: 3), () {
        unawaited(restoreOnce());
      });
    }

    return HandshakeScanSession(
      stdoutLines: handle.stdoutLines,
      stderrLines: handle.stderrLines,
      exitCode: handle.exitCode,
      stop: stop,
      mode: mode,
    );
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
          'targets': query.config.targets.length,
          'targetList': [
            for (final target in query.config.targets) target.bssid,
          ],
          'stopAfterFirstHandshake': query.config.stopAfterFirstHandshake,
          'passive': query.config.passive,
          'backend': query.backend.name,
          'command': command.display,
        },
      );
      var restored = false;
      Timer? stopFallback;
      // The capture takes the adapter away from NetworkManager, so a managed
      // interface is restored once the process exits. A single call, in
      // parallel with the conversion, and a fallback timer when the process
      // ignores SIGINT keep the WiFi from staying down.
      Future<void> restoreOnce() async {
        if (restored) return;
        restored = true;
        await _restoreNetworkManager(query.config.interfaceName);
      }

      unawaited(() async {
        try {
          await handle.exitCode;
        } catch (error) {
          _logger.warning(
            'handshake.capture_exit_failed',
            'La captura terminó con un error al leer el código de salida.',
            data: <String, Object?>{
              'interface': query.config.interfaceName,
              'error': '$error',
            },
          );
        } finally {
          stopFallback?.cancel();
          await restoreOnce();
        }
      }());

      void stop() {
        handle.interrupt();
        stopFallback?.cancel();
        stopFallback = Timer(const Duration(seconds: 3), () {
          unawaited(restoreOnce());
        });
      }

      return Success(
        HandshakeSession(
          pcapngPath: paths.pcapngPath,
          hashPath: paths.hashPath,
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: stop,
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
      if (!await _ensureNetworkManagerForScan(query.interfaceName)) {
        return _failure(
          'handshake.scan_start_failed',
          const CouldNotExecute(
            'airmon_network_unavailable',
            details:
                'NetworkManager no está disponible. Iniciá el servicio '
                'NetworkManager e intentá de nuevo.',
          ),
        );
      }
      final handle = await _start(
        HcxCommand(
          executable: 'sh',
          arguments: ['-c', airmonScanLoop(query.interfaceName)],
          summary:
              'Escucha en modo gestionado durante la ventana de búsqueda y '
              'lista las redes cercanas sin detener NetworkManager.',
        ),
      );
      _logger.info(
        'handshake.scan_started',
        'Búsqueda continua de redes iniciada.',
        data: <String, Object?>{
          'interface': query.interfaceName,
          'backend': query.backend.name,
          'windowSeconds': query.scanWindow.inSeconds,
        },
      );
      return Success(
        _scanSession(
          handle,
          interfaceName: query.interfaceName,
          scanWindow: query.scanWindow,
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
    var config = query.config;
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
    final builder =
        _builderResolver.resolve(HandshakeBackend.airmon)!
            as AirMonCommandBuilder;
    String? monitor;
    HandshakeInjectionStatusNotifier? injectionStatus;
    IProcessHandle? currentDeauthHandle;
    var deauthStopped = false;
    Timer? deauthSleepTimer;
    Completer<void>? deauthSleepCompleter;

    void publishInjection(HandshakeInjectionStatus status) {
      try {
        injectionStatus?.value = status;
      } catch (error) {
        _logger.warning(
          'handshake.injection_status_failed',
          'No se pudo publicar el estado de deauth; la captura sigue.',
          data: <String, Object?>{'error': '$error'},
        );
      }
    }

    /// Cancels the current backoff wait so the worker re-checks
    /// [deauthStopped] immediately. Safe to call when nothing is sleeping.
    void wakeDeauthSleep() {
      deauthSleepTimer?.cancel();
      deauthSleepTimer = null;
      final completer = deauthSleepCompleter;
      deauthSleepCompleter = null;
      if (completer != null && !completer.isCompleted) completer.complete();
    }

    /// Cancellable delay used between deauth bursts. [stopDeauth] wakes it.
    Future<void> deauthSleep(Duration delay) {
      if (deauthStopped) return Future<void>.value();
      final completer = Completer<void>();
      deauthSleepCompleter = completer;
      deauthSleepTimer = Timer(delay, () {
        deauthSleepTimer = null;
        if (identical(deauthSleepCompleter, completer)) {
          deauthSleepCompleter = null;
        }
        if (!completer.isCompleted) completer.complete();
      });
      return completer.future;
    }

    /// Stops the worker and its live `aireplay-ng`. Safe to call more than
    /// once; the session calls it on operator stop, on airodump-ng exit and on
    /// any startup failure. A failed burst never calls it, so the capture is
    /// never stopped, cancelled or frozen by an injection failure.
    void stopDeauth() {
      deauthStopped = true;
      wakeDeauthSleep();
      final handle = currentDeauthHandle;
      currentDeauthHandle = null;
      if (handle == null) return;
      try {
        handle.interrupt();
        handle.kill();
      } catch (_) {
        // The process can already be gone; stopping must never fail.
      }
    }

    /// Exponential backoff after failed bursts, capped by
    /// [deauthFailureBackoffMax]. Clamped before shifting to avoid overflow.
    Duration deauthBackoff(int failures) {
      final cap = deauthFailureBackoffMax.inMilliseconds;
      final safeFailures = failures < 1 ? 1 : failures;
      final exponent = safeFailures > 10 ? 10 : safeFailures - 1;
      final scaled = injectionRetryDelay.inMilliseconds * (1 << exponent);
      return Duration(milliseconds: min(scaled, cap));
    }

    /// Runs one deauth burst against [target] and never throws: a failure is
    /// reported through the returned record so the worker can retry.
    Future<({bool ok, int? exitCode, bool timedOut, String output})>
    runDeauthBurst(WifiAccessPoint target, int failureCount) async {
      final command = builder.buildDeauth(config, monitor!, target: target);
      if (command == null) {
        return (ok: true, exitCode: 0, timedOut: false, output: '');
      }
      _logger.info(
        'handshake.deauth_attempt',
        'Enviando ráfaga de desautenticación.',
        data: <String, Object?>{
          'monitor': monitor,
          'target': target.bssid,
          'command': command.executable,
          'args': command.arguments,
          'failureCount': failureCount,
        },
      );
      final output = <String>[];
      final subscriptions = <StreamSubscription<String>>[];
      IProcessHandle? handle;
      var timedOut = false;
      int? exitCode;
      try {
        final burst = await _start(command);
        handle = burst;
        currentDeauthHandle = burst;
        void onStreamError(Object error) {
          _logger.warning(
            'handshake.deauth_stream_error',
            'Error en el stream de desautenticación de aireplay-ng.',
            data: <String, Object?>{
              'monitor': monitor,
              'target': target.bssid,
              'error': '$error',
            },
          );
        }

        void collect(String line) {
          if (output.length < 100) output.add(line);
        }

        subscriptions
          ..add(burst.stdoutLines.listen(collect, onError: onStreamError))
          ..add(burst.stderrLines.listen(collect, onError: onStreamError));
        try {
          exitCode = await burst.exitCode.timeout(deauthMaxDuration);
        } on TimeoutException {
          timedOut = true;
          try {
            burst.interrupt();
            burst.kill();
          } catch (_) {
            // The burst is already being torn down.
          }
        }
        final text = output.join(' ');
        final lower = text.toLowerCase();
        final outputError =
            lower.contains('0 acks') ||
            lower.contains('injection is not working') ||
            lower.contains('not on channel') ||
            lower.contains('no such device');
        final ok = !timedOut && exitCode == 0 && !outputError;
        final data = <String, Object?>{
          'monitor': monitor,
          'target': target.bssid,
          'exitCode': exitCode,
          'timedOut': timedOut,
          'output': _truncateLog(text),
          'failureCount': failureCount,
          'ok': ok,
        };
        if (ok) {
          _logger.info(
            'handshake.deauth_burst',
            'Ráfaga de desautenticación completada.',
            data: data,
          );
        } else {
          _logger.warning(
            'handshake.deauth_failed',
            'La ráfaga de desautenticación no confirmó inyección.',
            data: data,
          );
        }
        return (ok: ok, exitCode: exitCode, timedOut: timedOut, output: text);
      } catch (error) {
        _logger.warning(
          'handshake.deauth_failed',
          'No se pudo iniciar la ráfaga de desautenticación.',
          data: <String, Object?>{
            'monitor': monitor,
            'target': target.bssid,
            'error': '$error',
            'failureCount': failureCount,
          },
        );
        return (ok: false, exitCode: null, timedOut: false, output: '$error');
      } finally {
        for (final subscription in subscriptions) {
          try {
            await subscription.cancel();
          } catch (_) {
            // La captura no debe caerse por una suscripción ya cerrada.
          }
        }
        if (identical(currentDeauthHandle, handle)) {
          currentDeauthHandle = null;
        }
      }
    }

    /// Single deauth worker: sends one burst per target, then waits. A failed
    /// burst is logged and retried with exponential backoff forever; the worker
    /// only exits on [deauthStopped] (operator stop or airodump-ng ending).
    Future<void> deauthWorker() async {
      if (deauthStopped || config.passive || config.targets.isEmpty) return;
      var failures = 0;
      try {
        while (!deauthStopped) {
          var anySuccess = false;
          var attempted = false;
          for (final target in config.targets) {
            if (deauthStopped) break;
            attempted = true;
            final result = await runDeauthBurst(target, failures);
            if (deauthStopped) break;
            if (result.ok) anySuccess = true;
          }
          if (deauthStopped || !attempted) break;
          if (anySuccess) {
            final recovered = failures > 0;
            failures = 0;
            if (recovered) {
              _logger.info(
                'handshake.deauth_recovered',
                'La deauth volvió a inyectar.',
                data: <String, Object?>{'monitor': monitor},
              );
            }
            publishInjection(
              const HandshakeInjectionStatus(
                phase: HandshakeInjectionPhase.active,
                message: 'Deauth activo.',
              ),
            );
            await deauthSleep(deauthRetryInterval);
          } else {
            failures++;
            final delay = deauthBackoff(failures);
            publishInjection(
              HandshakeInjectionStatus(
                phase: HandshakeInjectionPhase.retrying,
                message:
                    'Deauth falló ($failures). Reintento en '
                    '${delay.inSeconds} s; la captura sigue.',
                attempt: failures,
                nextRetry: delay,
              ),
            );
            _logger.warning(
              'handshake.deauth_failed',
              'La deauth falló; se reintenta manteniendo la captura.',
              data: <String, Object?>{
                'monitor': monitor,
                'failures': failures,
                'retryInMs': delay.inMilliseconds,
                'targets': config.targets
                    .map((target) => target.bssid)
                    .toList(),
              },
            );
            _logger.info(
              'handshake.deauth_retry_scheduled',
              'Se reintentará la deauth.',
              data: <String, Object?>{
                'monitor': monitor,
                'failures': failures,
                'retryInMs': delay.inMilliseconds,
              },
            );
            await deauthSleep(delay);
          }
        }
      } catch (error) {
        _logger.warning(
          'handshake.deauth_worker_failed',
          'El worker de deauth se detuvo por un error inesperado.',
          data: <String, Object?>{'error': '$error'},
        );
      }
    }

    try {
      // Revalidate the channel of every selected BSSID with a fresh scan while
      // the interface is still managed by NetworkManager. A stale channel makes
      // airodump-ng miss the handshake for the whole capture.
      config = await _refreshTargetChannels(config);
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
      String? resolved;
      var reused = false;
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
              resolved = await _resolveMonitorInterface(
                _parseMonitorInterface(airmonStart.stdout) ??
                    '${interfaceName}mon',
                interfaceName,
              );
            } else {
              existing = await _findExistingMonitor(interfaceName);
            }
          }
        }

        if (resolved == null) {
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
          reused = true;
          resolved = existing;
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
        resolved = await _resolveMonitorInterface(
          _parseMonitorInterface(airmonStart.stdout) ?? '${interfaceName}mon',
          interfaceName,
        );
      }

      // The `-524` in brcmfmac stderr is only a warning: monitor mode is
      // confirmed with `iw`, never assumed from the airmon-ng exit code.
      final monitorReady =
          resolved != null &&
          (reused ? await _isMonitorInterface(resolved) : true);
      if (!monitorReady) {
        _logger.warning(
          'handshake.monitor_verify_failed',
          'La interfaz no quedó confirmada en modo monitor; se intenta '
              'recuperar.',
          data: <String, Object?>{
            'interface': interfaceName,
            'monitor': resolved,
            'output': _truncateLog(_lastMonitorProbeOutput),
          },
        );
        if (resolved != null) {
          await _runQuietly('airmon-ng', ['stop', resolved]);
        }
        await _reloadWirelessDriver(interfaceName);
        await _runQuietly('airmon-ng', const ['check', 'kill']);
        final restarted = await _processRunner.run('airmon-ng', [
          'start',
          interfaceName,
        ]);
        resolved = await _resolveMonitorInterface(
          restarted.isSuccess
              ? _parseMonitorInterface(restarted.stdout) ??
                    '${interfaceName}mon'
              : '${interfaceName}mon',
          interfaceName,
        );
        if (resolved == null) {
          await _runQuietly('airmon-ng', ['stop', '${interfaceName}mon']);
          await _deleteQuietly(capPath);
          await _deleteQuietly(paths.pcapngPath);
          await _deleteQuietly(paths.hashPath);
          await _restoreNetworkManager(interfaceName);
          return _failure(
            'handshake.capture_start_failed',
            CouldNotExecute(
              'airmon_monitor_not_ready',
              details: _lastMonitorProbeOutput.isEmpty
                  ? 'La interfaz no quedó en modo monitor.'
                  : _truncateLog(_lastMonitorProbeOutput),
            ),
          );
        }
        _logger.info(
          'handshake.monitor_recovered',
          'La interfaz monitor se recuperó tras reintentar airmon-ng.',
          data: <String, Object?>{
            'interface': interfaceName,
            'monitor': resolved,
          },
        );
      }
      monitor = resolved;
      _logger.info(
        'handshake.monitor_ready',
        'Interfaz monitor lista para la captura.',
        data: <String, Object?>{
          'interface': interfaceName,
          'monitor': monitor,
          'airmonStdout': airmonStart.stdoutTrimmed,
          'airmonStderr': airmonStart.stderrTrimmed,
        },
      );
      final resolvedBand = await _resolveAdapterBand(config, monitor);
      final command = builder.buildCapture(
        config.copyWith(interfaceName: monitor, band: resolvedBand),
        prefix,
      );
      final handle = await _start(command, unbuffered: true);
      // Active mode: airodump-ng keeps capturing while a single deauth worker
      // injects bursts. A failed burst is only logged and retried with
      // backoff; it never stops, cancels or freezes the capture. Only the
      // operator stop or airodump-ng ending stops the worker.
      if (!config.passive && config.targets.isNotEmpty) {
        injectionStatus = HandshakeInjectionStatusNotifier(
          const HandshakeInjectionStatus(
            phase: HandshakeInjectionPhase.active,
            message: 'Deauth activo.',
          ),
        );
        unawaited(deauthWorker());
      }
      unawaited(
        handle.exitCode.then((_) {
          stopDeauth();
        }),
      );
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
        final targetBssid = config.targets.length == 1
            ? config.targets.first.bssid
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
          'target': config.target?.bssid,
          'targets': config.targets.length,
          'passive': config.passive,
          'backend': query.backend.name,
          'stopAfterFirstHandshake': config.stopAfterFirstHandshake,
          'band': resolvedBand.name,
          'durationMinutes': config.durationMinutes,
          'command': command.executable,
          'args': command.arguments,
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
          injectionStatus: injectionStatus,
          stop: () {
            unawaited(stopLive());
            stopDeauth();
            _logger.info(
              'handshake.capture_stop_requested',
              'Detención de captura solicitada.',
              data: <String, Object?>{
                'monitor': monitor,
                'targets': config.targets.length,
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

  /// Revalidates the channel of every selected target with a fresh `nmcli`
  /// scan taken before NetworkManager is released.
  ///
  /// Access points roam between channels, so a channel cached from the
  /// discovery step can be stale by the time airodump-ng locks onto it. When
  /// the scan fails or the BSSID does not appear, the previous channel is kept
  /// and the capture proceeds: this is an optimization, never a gate.
  Future<HandshakeConfig> _refreshTargetChannels(HandshakeConfig config) async {
    if (config.targets.isEmpty || !config.hasInterface) return config;
    final interfaceName = config.interfaceName;
    CommandResult? scan;
    String? error;
    try {
      scan = await _tryRun('nmcli', <String>[
        '-t',
        '-f',
        'BSSID,SSID,CHAN,SIGNAL,SECURITY',
        'device',
        'wifi',
        'list',
        'ifname',
        interfaceName,
        '--rescan',
        'yes',
      ]).timeout(const Duration(seconds: 10));
    } on TimeoutException {
      error = 'timeout';
    }
    if (scan == null) {
      error ??= 'nmcli_no_disponible';
    } else if (!scan.isSuccess) {
      error = scan.stderrTrimmed.isEmpty
          ? 'exit_${scan.exitCode}'
          : scan.stderrTrimmed;
    } else if (scan.stdoutTrimmed.isEmpty) {
      error = 'sin_resultados';
    }
    if (error != null) {
      _logger.warning(
        'handshake.channel_refresh_failed',
        'No se pudo revalidar el canal; se conserva el anterior.',
        data: <String, Object?>{
          'interface': interfaceName,
          'error': _truncateLog(error),
        },
      );
      return config;
    }

    final fresh = <String, WifiAccessPoint>{};
    for (final line in scan!.stdout.split('\n')) {
      final accessPoint = _parser.parseNmcliScanLine(line);
      if (accessPoint != null) fresh[accessPoint.compactBssid] = accessPoint;
    }
    if (fresh.isEmpty) {
      _logger.warning(
        'handshake.channel_refresh_failed',
        'No se pudo revalidar el canal; se conserva el anterior.',
        data: <String, Object?>{
          'interface': interfaceName,
          'error': 'sin_resultados',
        },
      );
      return config;
    }

    var changed = false;
    final targets = <WifiAccessPoint>[];
    for (final target in config.targets) {
      final accessPoint = fresh[target.compactBssid];
      if (accessPoint == null ||
          (accessPoint.channel == target.channel &&
              accessPoint.frequencyMhz == target.frequencyMhz)) {
        targets.add(target);
        continue;
      }
      changed = true;
      targets.add(
        target.copyWith(
          channel: accessPoint.channel,
          frequencyMhz: accessPoint.frequencyMhz,
        ),
      );
      _logger.info(
        'handshake.channel_refreshed',
        'Canal del objetivo actualizado con un scan fresco.',
        data: <String, Object?>{
          'interface': interfaceName,
          'bssid': target.bssid,
          'oldChannel': target.channel,
          'newChannel': accessPoint.channel,
        },
      );
    }
    return changed ? config.copyWith(targets: targets) : config;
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

  /// Remembers the NetworkManager profile currently active on [interfaceName].
  ///
  /// `nmcli device connect` picks a profile again, which can reconnect to a
  /// different network than the operator was using. Reading the active
  /// connection before stopping NetworkManager lets the restore step bring up
  /// the same profile by name.
  Future<String?> _activeConnectionName(String interfaceName) async {
    CommandResult? result;
    try {
      result = await _tryRun('nmcli', <String>[
        '-t',
        '-f',
        'GENERAL.CONNECTION',
        'device',
        'show',
        interfaceName,
      ]).timeout(const Duration(seconds: 5));
    } on TimeoutException {
      result = null;
    }
    if (result == null || !result.isSuccess) return null;
    for (final line in result.stdout.split('\n')) {
      final clean = line.trim();
      if (!clean.startsWith('GENERAL.CONNECTION:')) continue;
      final raw = clean.substring('GENERAL.CONNECTION:'.length).trim();
      if (raw.isEmpty || raw == '--') return null;
      final name = _unescapeNmcli(raw);
      if (name.isEmpty) return null;
      _logger.info(
        'handshake.connection_saved',
        'Conexión activa recordada para restaurarla al terminar.',
        data: <String, Object?>{'interface': interfaceName, 'connection': name},
      );
      return name;
    }
    return null;
  }

  /// Undoes the `nmcli -t` escaping (`\:` and `\\`).
  String _unescapeNmcli(String value) {
    final buffer = StringBuffer();
    var escaped = false;
    for (final code in value.codeUnits) {
      if (escaped) {
        buffer.writeCharCode(code);
        escaped = false;
      } else if (code == 0x5c) {
        escaped = true;
      } else {
        buffer.writeCharCode(code);
      }
    }
    if (escaped) buffer.writeCharCode(0x5c);
    return buffer.toString();
  }

  /// Detaches [interfaceName] from NetworkManager for a discovery only.
  ///
  /// A scan must never stop NetworkManager: the airmon backend discovers with
  /// `nmcli`, so stopping the service would leave the next scan without a
  /// manager (and without networks). Only the device is disconnected and left
  /// unmanaged; [_reattachToNetworkManager] restores it when the scan ends.
  Future<void> _detachForScan(String interfaceName) async {
    await _runQuietly('nmcli', ['device', 'disconnect', interfaceName]);
    await _runQuietly('nmcli', [
      'device',
      'set',
      interfaceName,
      'managed',
      'no',
    ]);
    _logger.info(
      'handshake.scan_interface_detached',
      'Interfaz liberada de NetworkManager para el escaneo.',
      data: <String, Object?>{'interface': interfaceName},
    );
  }

  /// Gives the interface back to NetworkManager after a discovery.
  ///
  /// Idempotent and limited to `managed yes`: the capture restore path keeps
  /// the service/profile handling in [_restoreNetworkManager].
  Future<void> _reattachToNetworkManager(String interfaceName) async {
    final restored = await _runQuietly('nmcli', [
      'device',
      'set',
      interfaceName,
      'managed',
      'yes',
    ]);
    if (restored) {
      _logger.info(
        'handshake.scan_network_restored',
        'Interfaz devuelta a NetworkManager tras el escaneo.',
        data: <String, Object?>{'interface': interfaceName},
      );
      return;
    }
    _logger.warning(
      'handshake.scan_network_restore_failed',
      'No se pudo devolver la interfaz a NetworkManager; quedó fuera del '
      'gestor de red. Revisá `nmcli device set $interfaceName managed yes`.',
      data: <String, Object?>{'interface': interfaceName},
    );
  }

  /// Makes sure NetworkManager runs before the airmon `nmcli` discovery loop.
  ///
  /// A previous capture may have stopped the service; starting it again is the
  /// only way the loop can see networks. The wait is bounded so a broken unit
  /// fails fast with an actionable error instead of streaming zero networks.
  Future<bool> _ensureNetworkManagerForScan(String interfaceName) async {
    if (await _networkManagerActive()) return true;
    _logger.warning(
      'handshake.network_unavailable',
      'NetworkManager no está activo; se intenta iniciar para escanear.',
      data: <String, Object?>{'interface': interfaceName},
    );
    await _runQuietly('systemctl', ['start', 'NetworkManager']);
    if (!await _waitForNetworkManager()) {
      _logger.error(
        'handshake.network_recovery_failed',
        'NetworkManager no se pudo recuperar; el escaneo no arranca.',
        data: <String, Object?>{'interface': interfaceName},
      );
      return false;
    }
    await _runQuietly('nmcli', [
      'device',
      'set',
      interfaceName,
      'managed',
      'yes',
    ]);
    _logger.info(
      'handshake.network_recovered',
      'NetworkManager recuperado para el escaneo.',
      data: <String, Object?>{'interface': interfaceName},
    );
    return true;
  }

  Future<bool> _networkManagerActive() async {
    final result = await _tryRun('systemctl', [
      'is-active',
      '--quiet',
      'NetworkManager',
    ]);
    return result != null && result.isSuccess;
  }

  /// Polls `systemctl is-active` for at most two seconds.
  Future<bool> _waitForNetworkManager() async {
    const pollInterval = Duration(milliseconds: 250);
    const deadline = Duration(seconds: 2);
    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < deadline) {
      if (await _networkManagerActive()) return true;
      await Future<void>.delayed(pollInterval);
    }
    return _networkManagerActive();
  }

  /// Releases the interface from NetworkManager before hcxdumptool takes it.
  ///
  /// `nmcli` is not enough on some systems: NetworkManager can re-manage the
  /// interface while rcascan/capture is running. The service is stopped while
  /// the module owns the adapter and restarted from the reconnect action.
  Future<void> _releaseInterface(String interfaceName) async {
    final name = await _activeConnectionName(interfaceName);
    if (name != null) _savedConnections[interfaceName] = name;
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
    final connection = _savedConnections.remove(interfaceName);
    var connected = false;
    String? stderr;
    if (connection != null) {
      const attempts = 3;
      for (var attempt = 1; attempt <= attempts; attempt++) {
        final result = await _tryRun('nmcli', [
          'connection',
          'up',
          'id',
          connection,
        ]);
        final exitCode = result?.exitCode;
        final attemptStderr = result != null && result.stderrTrimmed.isNotEmpty
            ? result.stderrTrimmed
            : null;
        if (attemptStderr != null) stderr = attemptStderr;
        _logger.info(
          'handshake.network_restore',
          'Restaurando la conexión WiFi guardada.',
          data: <String, Object?>{
            'interface': interfaceName,
            'connection': connection,
            'exitCode': exitCode,
            'stderr': attemptStderr,
            'attempt': attempt,
          },
        );
        if (result != null && result.isSuccess) {
          connected = true;
          break;
        }
        if (attempt < attempts) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
    }
    if (!connected) {
      // No saved profile or `connection up` failed: fall back to letting
      // NetworkManager pick a profile for the device.
      final fallback = await _tryRun('nmcli', [
        'device',
        'connect',
        interfaceName,
      ]);
      if (fallback != null && fallback.stderrTrimmed.isNotEmpty) {
        stderr = fallback.stderrTrimmed;
      }
      _logger.info(
        'handshake.network_restore',
        'Reconectando la interfaz sin perfil guardado.',
        data: <String, Object?>{
          'interface': interfaceName,
          'connection': connection,
          'exitCode': fallback?.exitCode,
          'stderr': fallback?.stderrTrimmed,
          'attempt': null,
          'fallback': true,
        },
      );
    }
    final state = await _tryRun('nmcli', [
      '-t',
      '-f',
      'GENERAL.STATE',
      'device',
      'show',
      interfaceName,
    ]);
    final stateText = state == null
        ? ''
        : state.stdoutTrimmed.isNotEmpty
        ? state.stdoutTrimmed
        : state.stderrTrimmed;
    final isConnected = RegExp(
      r'\bconnected\b',
      caseSensitive: false,
    ).hasMatch(stateText);
    final logData = <String, Object?>{
      'interface': interfaceName,
      'connection': connection,
      'state': _truncateLog(stateText),
      'stderr': stderr,
    };
    if (isConnected) {
      _logger.info(
        'handshake.network_restore_ok',
        'La interfaz WiFi volvió a estar conectada.',
        data: logData,
      );
    } else {
      _logger.warning(
        'handshake.network_restore_failed',
        'La interfaz WiFi no quedó conectada.',
        data: logData,
      );
    }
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

  /// True when `iw dev <name> info` reports `type monitor` (any whitespace).
  bool _isMonitorInfo(String output) =>
      RegExp(r'type\s+monitor', caseSensitive: false).hasMatch(output);

  /// Confirms with `iw` that [name] really is a monitor interface.
  Future<bool> _isMonitorInterface(String name) async {
    final info = await _tryRun('iw', ['dev', name, 'info']);
    _lastMonitorProbeOutput = info == null
        ? 'iw dev $name info no disponible'
        : '${info.stdout}\n${info.stderr}';
    return info != null && info.isSuccess && _isMonitorInfo(info.stdout);
  }

  /// Verifies the monitor interface with `iw`, falling back to `<iface>mon`.
  ///
  /// Returns `null` when no candidate reports `type monitor`; the caller then
  /// tries one recovery instead of capturing on an interface in managed mode.
  Future<String?> _resolveMonitorInterface(
    String candidate,
    String interfaceName,
  ) async {
    final fallback = '${interfaceName}mon';
    final candidates = <String>[candidate, if (candidate != fallback) fallback];
    for (final name in candidates) {
      if (await _isMonitorInterface(name)) return name;
    }
    _logger.warning(
      'handshake.monitor_unverified',
      'Ninguna interfaz candidata está confirmada en modo monitor.',
      data: <String, Object?>{
        'candidate': candidate,
        'fallback': fallback,
        'output': _truncateLog(_lastMonitorProbeOutput),
      },
    );
    return null;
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
