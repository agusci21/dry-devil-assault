import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/command_builder/dos_argv_support.dart';

/// Wizard phase of the DoS panel.
enum DosPhase {
  loadingCapabilities,
  selectingFamily,
  selectingTechnique,
  configuringTarget,
  configuringParams,
  confirming,
  running,
  finished,
  failed,
}

/// One line of the live execution console.
final class DosLogLine extends Equatable {
  const DosLogLine(this.text, {this.isError = false});

  final String text;
  final bool isError;

  @override
  List<Object?> get props => [text, isError];
}

const Object _unset = Object();

/// Immutable state of [DosCubit].
final class DosState extends Equatable {
  const DosState({
    required this.phase,
    required this.capabilities,
    required this.family,
    required this.technique,
    required this.target,
    required this.params,
    required this.logs,
    required this.elapsedSeconds,
    required this.exitCode,
    required this.outcome,
    required this.error,
    required this.history,
    required this.isStarting,
    required this.isStopping,
    required this.sessionId,
    required this.pid,
  });

  const DosState.initial()
    : phase = DosPhase.loadingCapabilities,
      capabilities = null,
      family = null,
      technique = null,
      target = '',
      params = const {},
      logs = const [],
      elapsedSeconds = 0,
      exitCode = null,
      outcome = DosOutcome.none,
      error = null,
      history = const [],
      isStarting = false,
      isStopping = false,
      sessionId = null,
      pid = null;

  final DosPhase phase;
  final DosCapabilities? capabilities;
  final DosFamily? family;
  final DosTechniqueSpec? technique;
  final String target;
  final Map<String, Object?> params;
  final List<DosLogLine> logs;
  final int elapsedSeconds;
  final int? exitCode;
  final DosOutcome outcome;
  final AppError? error;
  final List<DosRunRecord> history;
  final bool isStarting;
  final bool isStopping;
  final String? sessionId;
  final int? pid;

  /// Resolved configuration handed to the service.
  DosRunConfig get config => DosRunConfig(
    techniqueId: technique?.id ?? '',
    target: target,
    params: params,
  );

  bool get isHighRisk => technique?.risk == DosRisk.high;

  /// Whether the wizard can step back to the previous phase.
  bool get canGoBack => switch (phase) {
    DosPhase.selectingTechnique ||
    DosPhase.configuringTarget ||
    DosPhase.configuringParams ||
    DosPhase.confirming => true,
    _ => false,
  };

  /// Whether the wizard can advance to the next phase.
  bool get canGoNext =>
      (phase == DosPhase.configuringTarget ||
          phase == DosPhase.configuringParams) &&
      technique != null;

  /// Whether the confirmation step can launch the run from the app bar.
  bool get canStart =>
      phase == DosPhase.confirming &&
      technique != null &&
      missingReason == null &&
      !isStarting;

  /// Reason why the current configuration cannot be started, or `null` when
  /// every required field is valid.
  String? get missingReason {
    final spec = technique;
    if (spec == null) return null;
    if (_needsIp(spec) && !_isValidIp(target)) {
      return 'Completa la IP del objetivo antes de iniciar.';
    }
    if (spec.param('spoofSource') != null &&
        !_isValidIp(_textParam('spoofSource'))) {
      return 'Completa la IP de la víctima (fuente spoofeada).';
    }
    if (spec.family == DosFamily.wireless) {
      final caps = capabilities;
      final unavailable = caps?.wirelessUnavailableReason;
      if (unavailable != null) return unavailable;
    }
    if (spec.param('interface') != null &&
        _textParam('interface').trim().isEmpty) {
      return spec.family == DosFamily.wireless
          ? 'Selecciona la interfaz WiFi.'
          : 'Selecciona la interfaz de red.';
    }
    if (spec.family == DosFamily.wireless) {
      final caps = capabilities;
      final interfaceName = _textParam('interface').trim();
      if (caps != null &&
          interfaceName.isNotEmpty &&
          !caps.wirelessInterfaceOptions.contains(interfaceName)) {
        return 'Selecciona una interfaz WiFi válida.';
      }
    }
    final bssid = spec.param('bssid');
    if (bssid != null) {
      final value = _textParam('bssid').trim();
      if (bssid.required && !DosArgvSupport.isUsableMac(value)) {
        return 'Completa el BSSID del punto de acceso.';
      }
      if (!bssid.required &&
          value.isNotEmpty &&
          !DosArgvSupport.isUsableMac(value)) {
        return 'Completa el BSSID opcional o déjalo vacío.';
      }
    }
    final client = spec.param('client');
    final clientValue = _textParam('client').trim();
    if (client != null &&
        clientValue.isNotEmpty &&
        !DosArgvSupport.isUsableMac(clientValue)) {
      return 'Completa la MAC del cliente o déjala vacía.';
    }
    return null;
  }

  String _textParam(String name) => params[name]?.toString() ?? '';

  bool _needsIp(DosTechniqueSpec spec) =>
      spec.requiresTarget && spec.family != DosFamily.wireless;

  /// Strict IPv4 parser: exactly four octets in `0..255`, not all zero.
  static bool _isValidIp(String source) {
    final match = _ipPattern.firstMatch(source.trim());
    if (match == null) return false;
    final octets = [
      for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
    ];
    if (octets.any((octet) => octet < 0 || octet > 255)) return false;
    return octets.any((octet) => octet != 0);
  }

  static final RegExp _ipPattern = RegExp(
    r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
  );

  /// Label of the target step: techniques that run without a target show the
  /// interface (or a neutral label when they also lack one) instead of a
  /// misleading «Objetivo».
  String get _targetPhaseLabel {
    final spec = technique;
    if (spec == null) return 'Configuración';
    final label = spec.label;
    if (spec.family == DosFamily.wireless) {
      return spec.param('interface') != null
          ? 'Interfaz WiFi · $label'
          : 'Datos · $label';
    }
    if (spec.requiresTarget) return 'Objetivo · $label';
    if (spec.param('interface') != null) return 'Interfaz · $label';
    return 'Configuración · $label';
  }

  /// Short phase label rendered as the app bar subtitle.
  String get phaseLabel {
    if (isStarting) return 'Iniciando…';
    if (isStopping) return 'Deteniendo…';
    return switch (phase) {
      DosPhase.loadingCapabilities => 'Comprobando capacidades…',
      DosPhase.selectingFamily => 'Familia',
      DosPhase.selectingTechnique => 'Técnica',
      DosPhase.configuringTarget => _targetPhaseLabel,
      DosPhase.configuringParams => 'Parámetros · ${technique?.label ?? ''}',
      DosPhase.confirming => 'Confirmar · ${technique?.label ?? ''}',
      DosPhase.running => 'En ejecución',
      DosPhase.finished => 'Finalizada',
      DosPhase.failed => 'Error',
    };
  }

  DosState copyWith({
    DosPhase? phase,
    Object? capabilities = _unset,
    Object? family = _unset,
    Object? technique = _unset,
    String? target,
    Map<String, Object?>? params,
    List<DosLogLine>? logs,
    int? elapsedSeconds,
    Object? exitCode = _unset,
    DosOutcome? outcome,
    Object? error = _unset,
    List<DosRunRecord>? history,
    bool? isStarting,
    bool? isStopping,
    Object? sessionId = _unset,
    Object? pid = _unset,
  }) {
    return DosState(
      phase: phase ?? this.phase,
      capabilities: identical(capabilities, _unset)
          ? this.capabilities
          : capabilities as DosCapabilities?,
      family: identical(family, _unset) ? this.family : family as DosFamily?,
      technique: identical(technique, _unset)
          ? this.technique
          : technique as DosTechniqueSpec?,
      target: target ?? this.target,
      params: params ?? this.params,
      logs: logs ?? this.logs,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      exitCode: identical(exitCode, _unset) ? this.exitCode : exitCode as int?,
      outcome: outcome ?? this.outcome,
      error: identical(error, _unset) ? this.error : error as AppError?,
      history: history ?? this.history,
      isStarting: isStarting ?? this.isStarting,
      isStopping: isStopping ?? this.isStopping,
      sessionId: identical(sessionId, _unset)
          ? this.sessionId
          : sessionId as String?,
      pid: identical(pid, _unset) ? this.pid : pid as int?,
    );
  }

  @override
  List<Object?> get props => [
    phase,
    capabilities,
    family,
    technique,
    target,
    _paramsKey(params),
    Object.hashAll(logs.map((line) => '${line.isError}:${line.text}')),
    elapsedSeconds,
    exitCode,
    outcome,
    error,
    Object.hashAll(history.map((record) => record.id)),
    isStarting,
    isStopping,
    sessionId,
    pid,
  ];
}

String _paramsKey(Map<String, Object?> params) {
  final entries = params.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key}=${entry.value}').join('|');
}
