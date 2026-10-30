import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_arguments.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_hash_catalog.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_mode_detector.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_command.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

/// Fase de ejecución del asistente de hashcat.
///
/// [starting] cubre el alta del job (incluido el diccionario SSID) y
/// [running]/[paused] el poll de estado. [finished] y [failed] son terminales.
enum HashcatPhase { idle, loading, starting, running, paused, finished, failed }

/// Centinela para distinguir "no provisto" de `null` en [HashcatState.copyWith].
const Object _unset = Object();

/// Estado inmutable de `HashcatCubit`.
///
/// Mantiene dos cosas a la vez: el borrador del asistente (captura,
/// diccionario, reglas, dispositivo y avanzadas) y la vista del job activo o
/// seleccionado (progreso, temperatura, consola y hallazgos).
final class HashcatState extends Equatable {
  const HashcatState({
    required this.view,
    required this.step,
    required this.phase,
    required this.hashSources,
    required this.selectedHashIndex,
    required this.devices,
    required this.devicesLoading,
    required this.devicesError,
    required this.selectedDeviceIndex,
    required this.wordlists,
    required this.wordlistsLoading,
    required this.wordlistsError,
    required this.selectedWordlistIndex,
    required this.ssidCandidates,
    required this.useSsidDictionary,
    required this.selectedRuleIds,
    required this.profile,
    required this.rulesCustomized,
    required this.hashModeOverride,
    required this.autoPauseEnabled,
    required this.tempThresholdC,
    required this.force,
    required this.job,
    required this.jobs,
    required this.jobsLoading,
    required this.progressDone,
    required this.progressTotal,
    required this.speedHps,
    required this.etaSeconds,
    required this.recoveredHashes,
    required this.totalHashes,
    required this.findings,
    required this.temperatureC,
    required this.maxTemperatureC,
    required this.thermalLevel,
    required this.pausedByThermal,
    required this.thermalWarningShown,
    required this.consoleLines,
    required this.consoleTruncated,
    required this.nextLine,
    required this.error,
    required this.notice,
    required this.busy,
  });

  const HashcatState.initial()
    : view = HashcatPanelView.wizard,
      step = HashcatWizardStep.hashSource,
      phase = HashcatPhase.idle,
      hashSources = const [],
      selectedHashIndex = 0,
      devices = const [],
      devicesLoading = false,
      devicesError = null,
      selectedDeviceIndex = 0,
      wordlists = const [],
      wordlistsLoading = false,
      wordlistsError = null,
      selectedWordlistIndex = 0,
      ssidCandidates = const [],
      useSsidDictionary = false,
      selectedRuleIds = const ['basic'],
      profile = HashcatEffortProfile.balanced,
      rulesCustomized = false,
      hashModeOverride = null,
      autoPauseEnabled = false,
      tempThresholdC = 80,
      force = false,
      job = null,
      jobs = const [],
      jobsLoading = false,
      progressDone = 0,
      progressTotal = 0,
      speedHps = null,
      etaSeconds = null,
      recoveredHashes = 0,
      totalHashes = 0,
      findings = const [],
      temperatureC = null,
      maxTemperatureC = 0,
      thermalLevel = HashcatThermalLevel.normal,
      pausedByThermal = false,
      thermalWarningShown = false,
      consoleLines = const [],
      consoleTruncated = false,
      nextLine = 0,
      error = null,
      notice = null,
      busy = false;

  /// Ruta de borrador del diccionario SSID antes de escribirlo en disco.
  static const String ssidWordlistDraftPath = 'ssid_candidates.txt';

  /// Tope de líneas de consola retenidas en memoria.
  static const int maxConsoleLines = 2000;

  /// Directorio de reglas que muestra la previsualización.
  ///
  /// Es solo informativo: el repositorio copia las reglas a su directorio de
  /// recursos y resuelve las rutas reales al iniciar el job.
  static const String rulesPreviewDirectory = '<resources>/rules';

  /// Vista de primer nivel que muestra el panel (asistente, hashes o jobs).
  final HashcatPanelView view;
  final HashcatWizardStep step;
  final HashcatPhase phase;
  final List<HashcatHashSource> hashSources;
  final int selectedHashIndex;
  final List<HashcatDevice> devices;
  final bool devicesLoading;
  final AppError? devicesError;
  final int selectedDeviceIndex;
  final List<HashcatWordlist> wordlists;
  final bool wordlistsLoading;
  final AppError? wordlistsError;
  final int selectedWordlistIndex;
  final List<String> ssidCandidates;
  final bool useSsidDictionary;
  final List<String> selectedRuleIds;
  final HashcatEffortProfile profile;

  /// `true` cuando el operador tocó una regla: el perfil ya no la reemplaza.
  final bool rulesCustomized;
  final int? hashModeOverride;
  final bool autoPauseEnabled;
  final int tempThresholdC;
  final bool force;

  /// Job activo o seleccionado en el historial.
  final HashcatJob? job;
  final List<HashcatJob> jobs;
  final bool jobsLoading;
  final int progressDone;
  final int progressTotal;
  final double? speedHps;
  final int? etaSeconds;
  final int recoveredHashes;
  final int totalHashes;
  final List<HashcatFinding> findings;
  final double? temperatureC;
  final double maxTemperatureC;
  final HashcatThermalLevel thermalLevel;
  final bool pausedByThermal;
  final bool thermalWarningShown;
  final List<HashcatConsoleLine> consoleLines;
  final bool consoleTruncated;
  final int nextLine;
  final AppError? error;
  final String? notice;
  final bool busy;

  HashcatHashSource? get selectedHash {
    if (hashSources.isEmpty) return null;
    return hashSources[_safeIndex(selectedHashIndex, hashSources.length)];
  }

  /// Jobs del catálogo: el job activo manda sobre su copia persistida.
  ///
  /// Así la vista "Hashes" refleja hallazgos y estado en vivo sin duplicar el
  /// intento cuando ya estaba en el historial.
  List<HashcatJob> get _catalogJobs {
    final active = job;
    if (active == null) return jobs;
    return [active, ...jobs.where((other) => other.id != active.id)];
  }

  /// Catálogo derivado de las capturas y el historial de trabajos.
  HashcatHashCatalog get hashCatalog =>
      HashcatHashCatalog.build(sources: hashSources, jobs: _catalogJobs);

  /// Capturas del catálogo, ordenadas para la vista "Hashes".
  List<HashcatCapturedHash> get capturedHashes => hashCatalog.captures;

  HashcatDevice? get selectedDevice {
    if (devices.isEmpty) return null;
    return devices[_safeIndex(selectedDeviceIndex, devices.length)];
  }

  HashcatWordlist? get selectedWordlist {
    if (wordlists.isEmpty) return null;
    return wordlists[_safeIndex(selectedWordlistIndex, wordlists.length)];
  }

  bool get hasDevice => selectedDevice != null;

  bool get isRunning =>
      phase == HashcatPhase.running || phase == HashcatPhase.starting;

  bool get isTerminal =>
      phase == HashcatPhase.finished || phase == HashcatPhase.failed;

  /// Etiqueta de estado para la cabecera del panel.
  ///
  /// [HashcatPhase.finished] delega en el estado persistido del job para
  /// distinguir completado, agotado o detenido.
  String get phaseLabel {
    return switch (phase) {
      HashcatPhase.idle => 'En espera',
      HashcatPhase.loading => 'Cargando',
      HashcatPhase.starting => 'Iniciando',
      HashcatPhase.running => 'Ejecutando',
      HashcatPhase.paused => 'Pausado',
      HashcatPhase.failed => 'Falló',
      HashcatPhase.finished => switch (job?.status) {
        HashcatJobStatus.completed || null => 'Completado',
        HashcatJobStatus.exhausted => 'Agotado',
        HashcatJobStatus.stopped => 'Detenido',
        HashcatJobStatus.failed => 'Falló',
        HashcatJobStatus.paused || HashcatJobStatus.pausedThermal => 'Pausado',
        HashcatJobStatus.queued => 'En cola',
        HashcatJobStatus.running => 'Ejecutando',
      },
    };
  }

  /// Objetivo visible: SSID de la captura, su etiqueta o el nombre del módulo.
  String get targetLabel {
    final hash = selectedHash;
    final ssid = hash?.ssid?.trim();
    if (ssid != null && ssid.isNotEmpty) return ssid;
    final label = hash?.label.trim();
    if (label != null && label.isNotEmpty) return label;
    return 'Hashcat';
  }

  /// Cantidad de hashes de la captura seleccionada, o vacío si no hay.
  String get hashesLabel {
    final hash = selectedHash;
    return hash == null ? '' : '${hash.hashCount} hashes';
  }

  /// Temperatura redondeada para la cabecera, o `null` si aún no se leyó.
  String? get temperatureLabel {
    final temperature = temperatureC;
    return temperature == null ? null : '${temperature.round()} °C';
  }

  /// Porcentaje del progreso cuando hay un job en curso o terminado.
  String get activeProgressLabel {
    if (job == null) return '';
    if (progressTotal <= 0 && progressDone <= 0) return '';
    return '${(progressFraction * 100).round()}%';
  }

  /// Progreso acotado a `0..1`; cae al del job si aún no hay snapshot.
  double get progressFraction {
    if (progressTotal > 0) {
      return (progressDone / progressTotal).clamp(0.0, 1.0).toDouble();
    }
    return job?.progressFraction ?? 0;
  }

  /// Motivos, en orden de presentación, por los que no se puede iniciar.
  List<String> get startBlockers {
    final blockers = <String>[];
    final hash = selectedHash;
    if (hash == null || !hash.isAvailable) {
      blockers.add('Seleccioná una captura con hashes.');
    }
    if (useSsidDictionary) {
      if (ssidCandidates.isEmpty) {
        blockers.add('No hay candidatos para el diccionario SSID.');
      }
    } else if (selectedWordlist == null) {
      blockers.add('Seleccioná un diccionario.');
    }
    if (selectedDevice == null) {
      blockers.add('Seleccioná un dispositivo.');
    }
    final draft = draftConfig;
    if (draft != null && _invalidConfig(draft)) {
      blockers.add('La configuración tiene valores inválidos.');
    }
    return blockers;
  }

  bool get canStart =>
      startBlockers.isEmpty && !busy && phase != HashcatPhase.running;

  /// Borrador para previsualizar la orden y validar el formulario.
  ///
  /// Las rutas de trabajo, el id y el nombre de sesión quedan vacíos: el
  /// servicio y el repositorio los completan al iniciar. Devuelve `null` si
  /// falta la captura, el diccionario o el dispositivo.
  HashcatRunConfig? get draftConfig {
    final hash = selectedHash;
    final device = selectedDevice;
    if (hash == null || !hash.isAvailable || device == null) return null;
    final hashPath = hash.hashPath!.trim();
    final wordlistPath = useSsidDictionary
        ? ssidWordlistDraftPath
        : (selectedWordlist?.path ?? '');
    if (wordlistPath.trim().isEmpty) return null;

    return HashcatRunConfig(
      hashPath: hashPath,
      hashMode: HashcatModeDetector.detect(hashPath, forced: hashModeOverride),
      jobId: '',
      sessionName: '',
      targetLabel: hash.label,
      ssid: hash.ssid,
      profile: profile,
      wordlistPath: wordlistPath,
      ruleIds: selectedRuleIds,
      resolvedRulePaths: const [],
      device: device,
      autoPauseEnabled: autoPauseEnabled,
      tempThresholdC: tempThresholdC,
      force: force,
      workdir: '',
      restoreFilePath: '',
      potfilePath: '',
      outfilePath: '',
      statusTimerSeconds: profile.statusTimerSeconds,
    );
  }

  HashcatCommand? get previewCommand {
    final config = draftConfig;
    if (config == null) return null;
    // El borrador no conoce el directorio real de recursos: la preview usa un
    // placeholder y el mismo orden de reglas que `resolvedRulePaths` resuelve.
    return HashcatArguments.command(
      config.copyWith(resolvedRulePaths: previewRulePaths),
    );
  }

  /// Rutas de reglas de la previsualización, en el orden de [selectedRuleIds].
  List<String> get previewRulePaths {
    final paths = <String>[];
    for (final id in selectedRuleIds) {
      final rule = HashcatRuleCatalog.byId(id);
      if (rule != null) {
        paths.add('$rulesPreviewDirectory/${rule.fileName}');
      }
    }
    return paths;
  }

  HashcatState copyWith({
    HashcatPanelView? view,
    HashcatWizardStep? step,
    HashcatPhase? phase,
    List<HashcatHashSource>? hashSources,
    int? selectedHashIndex,
    List<HashcatDevice>? devices,
    bool? devicesLoading,
    Object? devicesError = _unset,
    int? selectedDeviceIndex,
    List<HashcatWordlist>? wordlists,
    bool? wordlistsLoading,
    Object? wordlistsError = _unset,
    int? selectedWordlistIndex,
    List<String>? ssidCandidates,
    bool? useSsidDictionary,
    List<String>? selectedRuleIds,
    HashcatEffortProfile? profile,
    bool? rulesCustomized,
    Object? hashModeOverride = _unset,
    bool? autoPauseEnabled,
    int? tempThresholdC,
    bool? force,
    Object? job = _unset,
    List<HashcatJob>? jobs,
    bool? jobsLoading,
    int? progressDone,
    int? progressTotal,
    Object? speedHps = _unset,
    Object? etaSeconds = _unset,
    int? recoveredHashes,
    int? totalHashes,
    List<HashcatFinding>? findings,
    Object? temperatureC = _unset,
    double? maxTemperatureC,
    HashcatThermalLevel? thermalLevel,
    bool? pausedByThermal,
    bool? thermalWarningShown,
    List<HashcatConsoleLine>? consoleLines,
    bool? consoleTruncated,
    int? nextLine,
    Object? error = _unset,
    Object? notice = _unset,
    bool? busy,
  }) {
    return HashcatState(
      view: view ?? this.view,
      step: step ?? this.step,
      phase: phase ?? this.phase,
      hashSources: hashSources ?? this.hashSources,
      selectedHashIndex: selectedHashIndex ?? this.selectedHashIndex,
      devices: devices ?? this.devices,
      devicesLoading: devicesLoading ?? this.devicesLoading,
      devicesError: identical(devicesError, _unset)
          ? this.devicesError
          : devicesError as AppError?,
      selectedDeviceIndex: selectedDeviceIndex ?? this.selectedDeviceIndex,
      wordlists: wordlists ?? this.wordlists,
      wordlistsLoading: wordlistsLoading ?? this.wordlistsLoading,
      wordlistsError: identical(wordlistsError, _unset)
          ? this.wordlistsError
          : wordlistsError as AppError?,
      selectedWordlistIndex:
          selectedWordlistIndex ?? this.selectedWordlistIndex,
      ssidCandidates: ssidCandidates ?? this.ssidCandidates,
      useSsidDictionary: useSsidDictionary ?? this.useSsidDictionary,
      selectedRuleIds: selectedRuleIds ?? this.selectedRuleIds,
      profile: profile ?? this.profile,
      rulesCustomized: rulesCustomized ?? this.rulesCustomized,
      hashModeOverride: identical(hashModeOverride, _unset)
          ? this.hashModeOverride
          : hashModeOverride as int?,
      autoPauseEnabled: autoPauseEnabled ?? this.autoPauseEnabled,
      tempThresholdC: tempThresholdC ?? this.tempThresholdC,
      force: force ?? this.force,
      job: identical(job, _unset) ? this.job : job as HashcatJob?,
      jobs: jobs ?? this.jobs,
      jobsLoading: jobsLoading ?? this.jobsLoading,
      progressDone: progressDone ?? this.progressDone,
      progressTotal: progressTotal ?? this.progressTotal,
      speedHps: identical(speedHps, _unset)
          ? this.speedHps
          : speedHps as double?,
      etaSeconds: identical(etaSeconds, _unset)
          ? this.etaSeconds
          : etaSeconds as int?,
      recoveredHashes: recoveredHashes ?? this.recoveredHashes,
      totalHashes: totalHashes ?? this.totalHashes,
      findings: findings ?? this.findings,
      temperatureC: identical(temperatureC, _unset)
          ? this.temperatureC
          : temperatureC as double?,
      maxTemperatureC: maxTemperatureC ?? this.maxTemperatureC,
      thermalLevel: thermalLevel ?? this.thermalLevel,
      pausedByThermal: pausedByThermal ?? this.pausedByThermal,
      thermalWarningShown: thermalWarningShown ?? this.thermalWarningShown,
      consoleLines: consoleLines ?? this.consoleLines,
      consoleTruncated: consoleTruncated ?? this.consoleTruncated,
      nextLine: nextLine ?? this.nextLine,
      error: identical(error, _unset) ? this.error : error as AppError?,
      notice: identical(notice, _unset) ? this.notice : notice as String?,
      busy: busy ?? this.busy,
    );
  }

  @override
  List<Object?> get props => [
    view,
    step,
    phase,
    hashSources,
    selectedHashIndex,
    devices,
    devicesLoading,
    devicesError,
    selectedDeviceIndex,
    wordlists,
    wordlistsLoading,
    wordlistsError,
    selectedWordlistIndex,
    ssidCandidates,
    useSsidDictionary,
    selectedRuleIds,
    profile,
    rulesCustomized,
    hashModeOverride,
    autoPauseEnabled,
    tempThresholdC,
    force,
    job,
    jobs,
    jobsLoading,
    progressDone,
    progressTotal,
    speedHps,
    etaSeconds,
    recoveredHashes,
    totalHashes,
    findings,
    temperatureC,
    maxTemperatureC,
    thermalLevel,
    pausedByThermal,
    thermalWarningShown,
    Object.hashAll(consoleLines),
    consoleTruncated,
    nextLine,
    error,
    notice,
    busy,
  ];

  static bool _invalidConfig(HashcatRunConfig config) {
    return config.validationErrors.any(
      (issue) => issue != 'workdir_required' && issue != 'rules_unresolved',
    );
  }

  static int _safeIndex(int index, int length) => index < 0
      ? 0
      : index >= length
      ? length - 1
      : index;
}
