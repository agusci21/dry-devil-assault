import 'package:dry_devil/modules/hashcat/entities/hashcat_command.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';

/// Construye la orden de hashcat a partir de una configuración validada.
///
/// Es lógica pura: no comprueba rutas ni lanza procesos.
abstract final class HashcatArguments {
  static const String executable = 'hashcat';

  /// Argumentos del arranque normal (wordlist + reglas).
  static List<String> build(HashcatRunConfig config) {
    final backendFlag = config.device.backendFlag;
    return [
      '-m',
      '${config.hashMode}',
      '-a',
      '0',
      '-w',
      '${config.profile.workloadProfile}',
      if (config.profile.optimizedKernel) '-O',
      '-d',
      '${config.device.deviceId}',
      if (backendFlag != null) ...['-D', '$backendFlag'],
      if (config.force) '--force',
      for (final rulePath in config.resolvedRulePaths) ...['-r', rulePath],
      '--session',
      config.sessionName,
      '--restore-file-path',
      config.restoreFilePath,
      '--potfile-path',
      config.potfilePath,
      '--outfile',
      config.outfilePath,
      '--outfile-format=2',
      '--status',
      '--status-timer=${config.statusTimerSeconds}',
      if (config.autoPauseEnabled)
        '--hwmon-temp-abort=${config.tempThresholdC}',
      config.hashPath,
      config.wordlistPath,
    ];
  }

  /// Argumentos para reanudar desde el restore nativo.
  static List<String> buildRestore(HashcatRunConfig config) {
    return [
      '--restore',
      '--session',
      config.sessionName,
      '--restore-file-path',
      config.restoreFilePath,
      '--potfile-path',
      config.potfilePath,
      '--outfile',
      config.outfilePath,
      '--outfile-format=2',
      '--status',
      '--status-timer=${config.statusTimerSeconds}',
    ];
  }

  static HashcatCommand command(HashcatRunConfig config) {
    return HashcatCommand(
      executable: executable,
      arguments: build(config),
      workingDirectory: config.workdir,
    );
  }

  static HashcatCommand restoreCommand(HashcatRunConfig config) {
    return HashcatCommand(
      executable: executable,
      arguments: buildRestore(config),
      workingDirectory: config.workdir,
    );
  }
}
