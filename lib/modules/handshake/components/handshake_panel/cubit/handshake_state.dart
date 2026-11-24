import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

/// Lifecycle phase of the handshake feature.
enum HandshakePhase { configuring, capturing, finishing, finished }

/// Which pane is shown when the capture ends.
enum HandshakeResultView { events, summary }

const Object _unset = Object();

/// Immutable state of `HandshakeCubit`.
final class HandshakeState extends Equatable {
  const HandshakeState({
    required this.config,
    required this.step,
    required this.environmentKnown,
    required this.toolInfo,
    required this.backend,
    required this.isRoot,
    required this.environmentError,
    required this.managementMessage,
    required this.interfaceMode,
    required this.interfaces,
    required this.interfacesLoading,
    required this.interfacesError,
    required this.accessPoints,
    required this.newAccessPointBssids,
    required this.scanning,
    required this.scanError,
    required this.phase,
    required this.outcome,
    required this.autoStopped,
    required this.command,
    this.effectiveBand,
    required this.events,
    required this.eventsTruncated,
    required this.stats,
    required this.exitCode,
    required this.startedAt,
    required this.finishedAt,
    required this.elapsed,
    required this.conversion,
    required this.conversionError,
    required this.hashPath,
    required this.capturePath,
    required this.finishing,
    required this.view,
    required this.historySaved,
    required this.historyError,
    this.injectionStatus,
    this.networkActivity = const NetworkActivityIndex(),
  });

  const HandshakeState.initial()
    : config = const HandshakeConfig(),
      step = HandshakeStep.adapter,
      environmentKnown = false,
      toolInfo = null,
      backend = null,
      isRoot = false,
      environmentError = null,
      managementMessage = null,
      interfaceMode = WirelessInterfaceMode.unknown,
      interfaces = const [],
      interfacesLoading = false,
      interfacesError = null,
      accessPoints = const [],
      newAccessPointBssids = const {},
      scanning = false,
      scanError = null,
      phase = HandshakePhase.configuring,
      outcome = HandshakeOutcome.none,
      autoStopped = false,
      command = null,
      effectiveBand = null,
      events = const [],
      eventsTruncated = false,
      stats = const HandshakeStats(),
      exitCode = null,
      startedAt = null,
      finishedAt = null,
      elapsed = null,
      conversion = null,
      conversionError = null,
      hashPath = null,
      capturePath = null,
      finishing = false,
      view = HandshakeResultView.events,
      historySaved = false,
      historyError = null,
      injectionStatus = null,
      networkActivity = const NetworkActivityIndex();

  final HandshakeConfig config;
  final HandshakeStep step;
  final bool environmentKnown;
  final HandshakeToolInfo? toolInfo;
  final HandshakeBackend? backend;
  final bool isRoot;
  final String? environmentError;
  final String? managementMessage;
  final WirelessInterfaceMode interfaceMode;

  final List<WirelessInterface> interfaces;
  final bool interfacesLoading;
  final String? interfacesError;

  final List<WifiAccessPoint> accessPoints;
  final Set<String> newAccessPointBssids;
  final bool scanning;
  final String? scanError;

  final HandshakePhase phase;
  final HandshakeOutcome outcome;
  final bool autoStopped;
  final HcxCommand? command;

  /// Band actually used by the running capture, resolved from
  /// [HandshakeConfig.band] against the adapter capabilities.
  ///
  /// `null` before the capture starts and for backends that do not resolve the
  /// band (hcx).
  final HandshakeBand? effectiveBand;

  final List<HandshakeEvent> events;
  final bool eventsTruncated;
  final HandshakeStats stats;

  final int? exitCode;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final Duration? elapsed;

  final HandshakeConversion? conversion;
  final String? conversionError;
  final String? hashPath;

  /// Raw pcapng/cap path. It is known from capture start and is kept in the
  /// result even when the session is cancelled or conversion fails.
  final String? capturePath;
  final bool finishing;

  final HandshakeResultView view;
  final bool historySaved;
  final String? historyError;

  /// Estado observable de la inyección de deauth durante la captura.
  ///
  /// `null` antes de capturar, al terminar y en capturas que no inyectan.
  final HandshakeInjectionStatus? injectionStatus;

  /// Última captura/crackeo/fallo por red, calculado por el caso de uso.
  ///
  /// El cubit solo lo transporta; la presentación decide cómo mostrarlo.
  final NetworkActivityIndex networkActivity;

  bool get hasPrevious => step.index > 0;

  /// Raw dump path to show in the result.
  ///
  /// When the conversion produced hashes, the raw file only survives if the
  /// repository marked it with `conversion.capturePath`; otherwise it was
  /// deleted to save space and `capturePath` (known since start) is stale.
  String? get rawCapturePath {
    final result = conversion;
    if (result != null && result.hasHashes) return result.capturePath;
    return capturePath;
  }

  bool get _backendReady =>
      backend != null &&
      (!environmentKnown ||
          (toolInfo?.availableBackends.contains(backend) ?? false));

  bool get canGoNext {
    if (phase != HandshakePhase.configuring) return false;
    if (environmentKnown && toolInfo == null) return false;
    return switch (step) {
      HandshakeStep.adapter => _backendReady && config.hasInterface,
      HandshakeStep.target => _backendReady && config.hasInterface,
      HandshakeStep.options => true,
      HandshakeStep.confirm => false,
    };
  }

  bool get canExecute =>
      phase == HandshakePhase.configuring &&
      step == HandshakeStep.confirm &&
      command != null &&
      environmentKnown &&
      toolInfo != null &&
      _backendReady &&
      isRoot &&
      config.hasInterface &&
      !scanning;

  /// Non-blocking warning shown on the confirmation step.
  String? get privilegeWarning => environmentKnown && !isRoot
      ? 'La captura necesita root. Ejecutá la app como root en el servidor; '
            'sin privilegios el escaneo y la captura fallarán.'
      : null;

  HandshakeState copyWith({
    HandshakeConfig? config,
    HandshakeStep? step,
    bool? environmentKnown,
    Object? toolInfo = _unset,
    Object? backend = _unset,
    bool? isRoot,
    Object? environmentError = _unset,
    Object? managementMessage = _unset,
    WirelessInterfaceMode? interfaceMode,
    List<WirelessInterface>? interfaces,
    bool? interfacesLoading,
    Object? interfacesError = _unset,
    List<WifiAccessPoint>? accessPoints,
    Set<String>? newAccessPointBssids,
    bool? scanning,
    Object? scanError = _unset,
    HandshakePhase? phase,
    HandshakeOutcome? outcome,
    bool? autoStopped,
    Object? command = _unset,
    Object? effectiveBand = _unset,
    List<HandshakeEvent>? events,
    bool? eventsTruncated,
    HandshakeStats? stats,
    Object? exitCode = _unset,
    Object? startedAt = _unset,
    Object? finishedAt = _unset,
    Object? elapsed = _unset,
    Object? conversion = _unset,
    Object? conversionError = _unset,
    Object? hashPath = _unset,
    Object? capturePath = _unset,
    bool? finishing,
    HandshakeResultView? view,
    bool? historySaved,
    Object? historyError = _unset,
    Object? injectionStatus = _unset,
    NetworkActivityIndex? networkActivity,
  }) {
    return HandshakeState(
      config: config ?? this.config,
      step: step ?? this.step,
      environmentKnown: environmentKnown ?? this.environmentKnown,
      toolInfo: identical(toolInfo, _unset)
          ? this.toolInfo
          : toolInfo as HandshakeToolInfo?,
      backend: identical(backend, _unset)
          ? this.backend
          : backend as HandshakeBackend?,
      isRoot: isRoot ?? this.isRoot,
      environmentError: identical(environmentError, _unset)
          ? this.environmentError
          : environmentError as String?,
      managementMessage: identical(managementMessage, _unset)
          ? this.managementMessage
          : managementMessage as String?,
      interfaceMode: interfaceMode ?? this.interfaceMode,
      interfaces: interfaces ?? this.interfaces,
      interfacesLoading: interfacesLoading ?? this.interfacesLoading,
      interfacesError: identical(interfacesError, _unset)
          ? this.interfacesError
          : interfacesError as String?,
      accessPoints: accessPoints ?? this.accessPoints,
      newAccessPointBssids: newAccessPointBssids ?? this.newAccessPointBssids,
      scanning: scanning ?? this.scanning,
      scanError: identical(scanError, _unset)
          ? this.scanError
          : scanError as String?,
      phase: phase ?? this.phase,
      outcome: outcome ?? this.outcome,
      autoStopped: autoStopped ?? this.autoStopped,
      command: identical(command, _unset)
          ? this.command
          : command as HcxCommand?,
      effectiveBand: identical(effectiveBand, _unset)
          ? this.effectiveBand
          : effectiveBand as HandshakeBand?,
      events: events ?? this.events,
      eventsTruncated: eventsTruncated ?? this.eventsTruncated,
      stats: stats ?? this.stats,
      exitCode: identical(exitCode, _unset) ? this.exitCode : exitCode as int?,
      startedAt: identical(startedAt, _unset)
          ? this.startedAt
          : startedAt as DateTime?,
      finishedAt: identical(finishedAt, _unset)
          ? this.finishedAt
          : finishedAt as DateTime?,
      elapsed: identical(elapsed, _unset) ? this.elapsed : elapsed as Duration?,
      conversion: identical(conversion, _unset)
          ? this.conversion
          : conversion as HandshakeConversion?,
      conversionError: identical(conversionError, _unset)
          ? this.conversionError
          : conversionError as String?,
      hashPath: identical(hashPath, _unset)
          ? this.hashPath
          : hashPath as String?,
      capturePath: identical(capturePath, _unset)
          ? this.capturePath
          : capturePath as String?,
      finishing: finishing ?? this.finishing,
      view: view ?? this.view,
      historySaved: historySaved ?? this.historySaved,
      historyError: identical(historyError, _unset)
          ? this.historyError
          : historyError as String?,
      injectionStatus: identical(injectionStatus, _unset)
          ? this.injectionStatus
          : injectionStatus as HandshakeInjectionStatus?,
      networkActivity: networkActivity ?? this.networkActivity,
    );
  }

  @override
  List<Object?> get props => [
    config,
    step,
    environmentKnown,
    toolInfo,
    backend,
    isRoot,
    environmentError,
    managementMessage,
    interfaceMode,
    interfaces,
    interfacesLoading,
    interfacesError,
    accessPoints,
    newAccessPointBssids,
    scanning,
    scanError,
    phase,
    outcome,
    autoStopped,
    command,
    effectiveBand,
    Object.hashAll(events),
    eventsTruncated,
    stats,
    exitCode,
    startedAt,
    finishedAt,
    elapsed,
    conversion,
    conversionError,
    hashPath,
    capturePath,
    finishing,
    view,
    historySaved,
    historyError,
    injectionStatus,
    networkActivity,
  ];
}
