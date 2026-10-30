import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';

/// Centinela para distinguir "no provisto" de `null` en [HashcatRunConfig.copyWith].
const Object _unset = Object();

/// Configuración completa de una ejecución de hashcat.
///
/// Es un objeto puro: el repositorio resuelve las rutas de reglas y el
/// directorio del job antes de construir la orden.
final class HashcatRunConfig extends Equatable {
  const HashcatRunConfig({
    required this.hashPath,
    required this.hashMode,
    required this.jobId,
    required this.sessionName,
    required this.targetLabel,
    required this.profile,
    required this.wordlistPath,
    required this.ruleIds,
    required this.resolvedRulePaths,
    required this.device,
    required this.workdir,
    required this.restoreFilePath,
    required this.potfilePath,
    required this.outfilePath,
    this.ssid,
    this.autoPauseEnabled = false,
    this.tempThresholdC = 80,
    this.force = false,
    this.statusTimerSeconds = 2,
  });

  final String hashPath;
  final int hashMode;
  final String jobId;
  final String sessionName;
  final String targetLabel;
  final String? ssid;
  final HashcatEffortProfile profile;
  final String wordlistPath;

  /// Ids de reglas elegidos en el asistente.
  final List<String> ruleIds;

  /// Rutas absolutas de las reglas ya copiadas al directorio del job.
  final List<String> resolvedRulePaths;

  final HashcatDevice device;
  final bool autoPauseEnabled;
  final int tempThresholdC;
  final bool force;
  final String workdir;
  final String restoreFilePath;
  final String potfilePath;
  final String outfilePath;
  final int statusTimerSeconds;

  /// Errores de validación en orden de presentación; vacío si es válida.
  List<String> get validationErrors {
    final errors = <String>[];
    if (hashPath.trim().isEmpty) errors.add('hash_path_required');
    if (wordlistPath.trim().isEmpty) errors.add('wordlist_required');
    if (workdir.trim().isEmpty) errors.add('workdir_required');
    if (device.deviceId < 0) errors.add('device_invalid');
    if (tempThresholdC < 40 || tempThresholdC > 100) {
      errors.add('temperature_threshold_invalid');
    }
    if (ruleIds.isNotEmpty && resolvedRulePaths.length < ruleIds.length) {
      errors.add('rules_unresolved');
    }
    if (hashMode <= 0) errors.add('hash_mode_invalid');
    return errors;
  }

  HashcatRunConfig copyWith({
    String? hashPath,
    int? hashMode,
    String? jobId,
    String? sessionName,
    String? targetLabel,
    Object? ssid = _unset,
    HashcatEffortProfile? profile,
    String? wordlistPath,
    List<String>? ruleIds,
    List<String>? resolvedRulePaths,
    HashcatDevice? device,
    bool? autoPauseEnabled,
    int? tempThresholdC,
    bool? force,
    String? workdir,
    String? restoreFilePath,
    String? potfilePath,
    String? outfilePath,
    int? statusTimerSeconds,
  }) {
    return HashcatRunConfig(
      hashPath: hashPath ?? this.hashPath,
      hashMode: hashMode ?? this.hashMode,
      jobId: jobId ?? this.jobId,
      sessionName: sessionName ?? this.sessionName,
      targetLabel: targetLabel ?? this.targetLabel,
      ssid: identical(ssid, _unset) ? this.ssid : ssid as String?,
      profile: profile ?? this.profile,
      wordlistPath: wordlistPath ?? this.wordlistPath,
      ruleIds: ruleIds ?? this.ruleIds,
      resolvedRulePaths: resolvedRulePaths ?? this.resolvedRulePaths,
      device: device ?? this.device,
      autoPauseEnabled: autoPauseEnabled ?? this.autoPauseEnabled,
      tempThresholdC: tempThresholdC ?? this.tempThresholdC,
      force: force ?? this.force,
      workdir: workdir ?? this.workdir,
      restoreFilePath: restoreFilePath ?? this.restoreFilePath,
      potfilePath: potfilePath ?? this.potfilePath,
      outfilePath: outfilePath ?? this.outfilePath,
      statusTimerSeconds: statusTimerSeconds ?? this.statusTimerSeconds,
    );
  }

  @override
  List<Object?> get props => [
    hashPath,
    hashMode,
    jobId,
    sessionName,
    targetLabel,
    ssid,
    profile,
    wordlistPath,
    ruleIds,
    resolvedRulePaths,
    device,
    autoPauseEnabled,
    tempThresholdC,
    force,
    workdir,
    restoreFilePath,
    potfilePath,
    outfilePath,
    statusTimerSeconds,
  ];
}
