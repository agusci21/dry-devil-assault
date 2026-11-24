import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';

/// Default `INmapCommandBuilder` implementation.
///
/// All validation happens here, before any process is started. Arguments are
/// passed to `Process.start` as a list, never interpolated into a shell.
final class NmapCommandBuilder implements INmapCommandBuilder {
  const NmapCommandBuilder();

  static const _targetPattern = r'^[A-Za-z0-9._:/%*,\[\]-]+$';
  static const _portPattern = r'^(?:[TUSP]:)?(\d{1,5})(?:-(\d{1,5}))?$';
  static const _timePattern = r'^\d+(\.\d+)?(ms|s|m|h)?$';
  static const _scriptNamePattern = r'^[A-Za-z0-9_.*-]+$';
  static const _scriptArgKeyPattern = r'^[A-Za-z0-9_.-]+$';
  static const _simpleTokenPattern = r'^[A-Za-z0-9._:/@,%+=*-]+$';

  @override
  BuildNmapCommandOutput build(BuildNmapCommandInput input) {
    final config = input.config;
    final targets = _parseTargets(config.targets);
    final exclude = _parseExclude(config.excludeTargets);
    final error = _validate(config, targets, exclude);
    if (error != null) return BuildNmapCommandFailed(error);

    final draft = _Draft(useSudo: input.useSudo);
    final scripts = _scriptNames(config);

    _addTechnique(draft, config);
    _addPorts(draft, config);
    _addDiscovery(draft, config);
    _addDetection(draft, config, scripts);
    _addTiming(draft, config);
    _addAdvanced(draft, config);

    if (exclude.isNotEmpty) {
      draft.valueFlag(
        '--exclude',
        exclude.join(','),
        description: 'Excluye estos objetivos del escaneo.',
        step: NmapStep.target,
        kind: NmapTokenKind.target,
      );
    }
    for (final target in targets) {
      draft.target(target);
    }

    return BuildNmapCommandSuccess(
      draft.build(
        summary: _summary(config, targets, scripts),
        targets: targets,
      ),
    );
  }

  AppError? _validate(
    NmapScanConfig config,
    List<String> targets,
    List<String> exclude,
  ) {
    if (targets.isEmpty) {
      return _fail(
        'nmap_target_required',
        'Introduce al menos un objetivo (IP, CIDR, rango o nombre).',
      );
    }
    for (final target in [...targets, ...exclude]) {
      if (!_validTarget(target)) {
        return _fail('nmap_target_invalid', 'Objetivo no válido: $target');
      }
    }
    if (config.technique.requiresZombie) {
      final zombie = config.idleZombie.trim();
      if (zombie.isEmpty) {
        return _fail(
          'nmap_zombie_required',
          'El escaneo Idle necesita un host zombie.',
        );
      }
      if (!_validTarget(zombie)) {
        return _fail('nmap_zombie_invalid', 'Host zombie no válido: $zombie');
      }
    }

    switch (config.portPreset) {
      case NmapPortPreset.topPorts:
        if (!_validInt(config.topPorts, min: 1, max: 65535)) {
          return _fail(
            'nmap_top_ports_invalid',
            'El número de puertos top debe estar entre 1 y 65535.',
          );
        }
      case NmapPortPreset.custom:
        if (!_validPortSpec(config.customPorts)) {
          return _fail(
            'nmap_ports_invalid',
            'Especificación de puertos no válida.',
          );
        }
      case NmapPortPreset.defaultPorts:
      case NmapPortPreset.fast:
      case NmapPortPreset.all:
        break;
    }

    if (config.excludePorts.trim().isNotEmpty &&
        !_validPortSpec(config.excludePorts)) {
      return _fail(
        'nmap_exclude_ports_invalid',
        'Especificación de puertos a excluir no válida.',
      );
    }

    final needsDiscoveryPorts = config.discoveryFlags.any(
      (flag) => flag.needsPorts,
    );
    if (needsDiscoveryPorts &&
        config.discoveryPorts.trim().isNotEmpty &&
        !_validPortSpec(config.discoveryPorts)) {
      return _fail(
        'nmap_discovery_ports_invalid',
        'Puertos de descubrimiento no válidos.',
      );
    }

    if (!_validInt(config.versionIntensity, min: 0, max: 9)) {
      return _fail(
        'nmap_version_intensity_invalid',
        'La intensidad de versión debe estar entre 0 y 9.',
      );
    }
    if (config.maxOsTries.trim().isNotEmpty &&
        !_validInt(config.maxOsTries, min: 1, max: 1000)) {
      return _fail(
        'nmap_os_tries_invalid',
        'El número máximo de intentos de SO no es válido.',
      );
    }

    final numericFields = <String, String>{
      '--min-rate': config.minRate,
      '--max-rate': config.maxRate,
      '--min-parallelism': config.minParallelism,
      '--max-parallelism': config.maxParallelism,
      '--min-hostgroup': config.minHostgroup,
      '--max-hostgroup': config.maxHostgroup,
      '--max-retries': config.maxRetries,
      '--data-length': config.dataLength,
      '--mtu': config.mtu,
    };
    for (final entry in numericFields.entries) {
      if (entry.value.trim().isNotEmpty &&
          !_validInt(entry.value, min: 0, max: 1000000000)) {
        return _fail(
          'nmap_numeric_invalid',
          'Valor no válido para ${entry.key}.',
        );
      }
    }

    final timeFields = <String, String>{
      '--host-timeout': config.hostTimeout,
      '--scan-delay': config.scanDelay,
      '--max-rtt-timeout': config.maxRttTimeout,
      '--initial-rtt-timeout': config.initialRttTimeout,
      '--stats-every': config.statsEvery,
      '--script-timeout': config.scriptTimeout,
    };
    for (final entry in timeFields.entries) {
      if (entry.value.trim().isNotEmpty && !_validTime(entry.value)) {
        return _fail(
          'nmap_time_invalid',
          'Tiempo no válido para ${entry.key}. Usa 10s, 1m o 500ms.',
        );
      }
    }

    if (config.sourcePort.trim().isNotEmpty &&
        !_validInt(config.sourcePort, min: 1, max: 65535)) {
      return _fail(
        'nmap_source_port_invalid',
        'El puerto de origen debe estar entre 1 y 65535.',
      );
    }
    if (config.ttl.trim().isNotEmpty &&
        !_validInt(config.ttl, min: 0, max: 255)) {
      return _fail('nmap_ttl_invalid', 'El TTL debe estar entre 0 y 255.');
    }

    for (final value in config.customScripts) {
      final script = value.trim();
      if (script.isEmpty) continue;
      if (!RegExp(_scriptNamePattern).hasMatch(script) ||
          script.contains(',')) {
        return _fail(
          'nmap_script_invalid',
          'Nombre de script NSE no válido: $script',
        );
      }
    }
    final scriptArgs = _effectiveScriptArgs(config);
    for (final arg in scriptArgs) {
      if (!RegExp(_scriptArgKeyPattern).hasMatch(arg.key.trim())) {
        return _fail(
          'nmap_script_arg_invalid',
          'Clave de argumento NSE no válida: ${arg.key}',
        );
      }
      if (arg.value.contains(',') || arg.value.contains('\n')) {
        return _fail(
          'nmap_script_arg_value_invalid',
          'El valor de ${arg.key} no puede contener comas.',
        );
      }
    }
    if (scriptArgs.isNotEmpty && _scriptNames(config).isEmpty) {
      return _fail(
        'nmap_script_args_without_scripts',
        'Añade al menos un script NSE para usar argumentos.',
      );
    }

    final simpleFields = <String, String>{
      '--dns-servers': config.dnsServers,
      '-D': config.decoys,
      '--spoof-mac': config.spoofMac,
      '-S': config.sourceIp,
      '-e': config.interface,
      '--proxies': config.proxies,
    };
    for (final entry in simpleFields.entries) {
      if (entry.value.trim().isNotEmpty &&
          !RegExp(_simpleTokenPattern).hasMatch(entry.value.trim())) {
        return _fail(
          'nmap_value_invalid',
          'Valor no válido para ${entry.key}.',
        );
      }
    }
    if (config.dnsServers.trim().isNotEmpty) {
      for (final dns in config.dnsServers.split(',')) {
        if (!_validTarget(dns.trim())) {
          return _fail(
            'nmap_dns_invalid',
            'Servidor DNS no válido: ${dns.trim()}',
          );
        }
      }
    }
    if (config.sourceIp.trim().isNotEmpty &&
        !_validTarget(config.sourceIp.trim())) {
      return _fail(
        'nmap_source_ip_invalid',
        'IP de origen no válida: ${config.sourceIp.trim()}',
      );
    }

    return null;
  }

  void _addTechnique(_Draft draft, NmapScanConfig config) {
    if (config.technique == NmapTechnique.idle) {
      draft.valueFlag(
        '-sI',
        config.idleZombie.trim(),
        description: config.technique.description,
        step: NmapStep.scan,
      );
      return;
    }
    for (final flag in config.technique.flags) {
      draft.flag(
        flag,
        description: config.technique.description,
        step: NmapStep.scan,
      );
    }
  }

  void _addPorts(_Draft draft, NmapScanConfig config) {
    switch (config.portPreset) {
      case NmapPortPreset.defaultPorts:
        break;
      case NmapPortPreset.fast:
        draft.flag(
          '-F',
          description: 'Escanea los 100 puertos más comunes.',
          step: NmapStep.scan,
        );
      case NmapPortPreset.all:
        draft.flag(
          '-p-',
          description: 'Escanea los 65535 puertos.',
          step: NmapStep.scan,
        );
      case NmapPortPreset.topPorts:
        draft.valueFlag(
          '--top-ports',
          config.topPorts.trim(),
          description: 'Escanea los N puertos más comunes.',
          step: NmapStep.scan,
        );
      case NmapPortPreset.custom:
        draft.valueFlag(
          '-p',
          config.customPorts.trim(),
          description:
              'Escanea exactamente la lista/rango de puertos indicada.',
          step: NmapStep.scan,
        );
    }

    if (config.excludePorts.trim().isNotEmpty) {
      draft.valueFlag(
        '--exclude-ports',
        config.excludePorts.trim(),
        description: 'Excluye estos puertos del escaneo.',
        step: NmapStep.scan,
      );
    }
    if (config.sequential) {
      draft.flag(
        '-r',
        description: 'Escanea los puertos en orden secuencial.',
        step: NmapStep.scan,
      );
    }
    if (config.scanFlags.isNotEmpty) {
      final flags = config.scanFlags.map((flag) => flag.token).join();
      draft.valueFlag(
        '--scanflags',
        flags,
        description: 'Usa flags TCP personalizados en el escaneo.',
        step: NmapStep.advanced,
      );
    }
    if (config.sourcePort.trim().isNotEmpty) {
      draft.valueFlag(
        '--source-port',
        config.sourcePort.trim(),
        description: 'Usa este puerto de origen.',
        step: NmapStep.advanced,
      );
    }
  }

  void _addDiscovery(_Draft draft, NmapScanConfig config) {
    final noPing = config.discoveryFlags.contains(NmapDiscoveryFlag.noPing);
    const dnsFlags = {
      NmapDiscoveryFlag.noDns,
      NmapDiscoveryFlag.alwaysResolve,
      NmapDiscoveryFlag.systemDns,
    };

    for (final flag in NmapDiscoveryFlag.values) {
      if (!config.discoveryFlags.contains(flag)) continue;
      if (noPing &&
          flag != NmapDiscoveryFlag.noPing &&
          !dnsFlags.contains(flag)) {
        continue;
      }
      if (flag.needsPorts && config.discoveryPorts.trim().isNotEmpty) {
        draft.joinedFlag(
          flag.flag,
          config.discoveryPorts.trim(),
          description: flag.description,
          step: NmapStep.scan,
        );
      } else {
        draft.flag(
          flag.flag,
          description: flag.description,
          step: NmapStep.scan,
        );
      }
    }

    if (config.dnsServers.trim().isNotEmpty) {
      draft.valueFlag(
        '--dns-servers',
        config.dnsServers.trim(),
        description: 'Usa estos servidores DNS.',
        step: NmapStep.scan,
      );
    }
  }

  void _addDetection(_Draft draft, NmapScanConfig config, Set<String> scripts) {
    final flags = config.detectionFlags;
    final aggressive = flags.contains(NmapDetectionFlag.aggressive);
    final versionAll = flags.contains(NmapDetectionFlag.versionAll);
    final versionLight = flags.contains(NmapDetectionFlag.versionLight);
    final service =
        flags.contains(NmapDetectionFlag.serviceVersion) ||
        versionAll ||
        versionLight;
    final os =
        flags.contains(NmapDetectionFlag.osDetection) ||
        flags.contains(NmapDetectionFlag.osscanLimit) ||
        flags.contains(NmapDetectionFlag.osscanGuess);

    if (aggressive) {
      draft.flag(
        '-A',
        description: NmapDetectionFlag.aggressive.description,
        step: NmapStep.detection,
      );
    }
    if (!aggressive && service) {
      draft.flag(
        '-sV',
        description: NmapDetectionFlag.serviceVersion.description,
        step: NmapStep.detection,
      );
    }
    if (versionAll) {
      draft.flag(
        '--version-all',
        description: NmapDetectionFlag.versionAll.description,
        step: NmapStep.detection,
      );
    } else if (versionLight) {
      draft.flag(
        '--version-light',
        description: NmapDetectionFlag.versionLight.description,
        step: NmapStep.detection,
      );
    }
    if (!aggressive && os) {
      draft.flag(
        '-O',
        description: NmapDetectionFlag.osDetection.description,
        step: NmapStep.detection,
      );
    }
    if (flags.contains(NmapDetectionFlag.osscanLimit)) {
      draft.flag(
        '--osscan-limit',
        description: NmapDetectionFlag.osscanLimit.description,
        step: NmapStep.detection,
      );
    }
    if (flags.contains(NmapDetectionFlag.osscanGuess)) {
      draft.flag(
        '--osscan-guess',
        description: NmapDetectionFlag.osscanGuess.description,
        step: NmapStep.detection,
      );
    }
    if (!aggressive && flags.contains(NmapDetectionFlag.traceroute)) {
      draft.flag(
        '--traceroute',
        description: NmapDetectionFlag.traceroute.description,
        step: NmapStep.detection,
      );
    }
    if (flags.contains(NmapDetectionFlag.reason)) {
      draft.flag(
        '--reason',
        description: NmapDetectionFlag.reason.description,
        step: NmapStep.detection,
      );
    }
    if (flags.contains(NmapDetectionFlag.openOnly)) {
      draft.flag(
        '--open',
        description: NmapDetectionFlag.openOnly.description,
        step: NmapStep.detection,
      );
    }
    if ((service || aggressive) && config.versionIntensity.trim() != '7') {
      draft.valueFlag(
        '--version-intensity',
        config.versionIntensity.trim(),
        description: 'Intensidad de las sondas de versión (0-9).',
        step: NmapStep.detection,
      );
    }
    if ((os || aggressive) && config.maxOsTries.trim().isNotEmpty) {
      draft.valueFlag(
        '--max-os-tries',
        config.maxOsTries.trim(),
        description: 'Número máximo de intentos de detección de SO.',
        step: NmapStep.detection,
      );
    }

    if (scripts.isNotEmpty) {
      draft.equalsFlag(
        '--script',
        scripts.join(','),
        description:
            'Ejecuta los scripts NSE indicados: ${scripts.join(', ')}.',
        step: NmapStep.detection,
        kind: NmapTokenKind.script,
      );
      final scriptArgs = _effectiveScriptArgs(config);
      if (scriptArgs.isNotEmpty) {
        final args = scriptArgs
            .map((arg) => '${arg.key.trim()}=${arg.value}')
            .join(',');
        draft.equalsFlag(
          '--script-args',
          args,
          description: 'Argumentos pasados a los scripts NSE.',
          step: NmapStep.detection,
          kind: NmapTokenKind.script,
        );
      }
      if (config.scriptTimeout.trim().isNotEmpty) {
        draft.valueFlag(
          '--script-timeout',
          config.scriptTimeout.trim(),
          description: 'Tiempo máximo por script NSE.',
          step: NmapStep.detection,
        );
      }
    }
  }

  void _addTiming(_Draft draft, NmapScanConfig config) {
    if (config.timing != NmapTiming.normal) {
      draft.flag(
        config.timing.flag,
        description: 'Plantilla de timing ${config.timing.label}.',
        step: NmapStep.advanced,
      );
    }
    final values = <String, String>{
      '--min-rate': config.minRate,
      '--max-rate': config.maxRate,
      '--min-parallelism': config.minParallelism,
      '--max-parallelism': config.maxParallelism,
      '--min-hostgroup': config.minHostgroup,
      '--max-hostgroup': config.maxHostgroup,
      '--host-timeout': config.hostTimeout,
      '--scan-delay': config.scanDelay,
      '--max-retries': config.maxRetries,
      '--max-rtt-timeout': config.maxRttTimeout,
      '--initial-rtt-timeout': config.initialRttTimeout,
    };
    for (final entry in values.entries) {
      if (entry.value.trim().isEmpty) continue;
      draft.valueFlag(
        entry.key,
        entry.value.trim(),
        description: 'Ajuste de rendimiento ${entry.key}.',
        step: NmapStep.advanced,
      );
    }
  }

  void _addAdvanced(_Draft draft, NmapScanConfig config) {
    for (final flag in NmapAdvancedFlag.values) {
      if (flag == NmapAdvancedFlag.fragment) continue;
      if (config.advancedFlags.contains(flag)) {
        draft.flag(
          flag.flag,
          description: flag.description,
          step: NmapStep.advanced,
        );
      }
    }
    if (config.mtu.trim().isNotEmpty) {
      draft.valueFlag(
        '--mtu',
        config.mtu.trim(),
        description: 'Tamaño de MTU personalizado (implica fragmentación).',
        step: NmapStep.advanced,
      );
    } else if (config.advancedFlags.contains(NmapAdvancedFlag.fragment)) {
      draft.flag(
        '-f',
        description: NmapAdvancedFlag.fragment.description,
        step: NmapStep.advanced,
      );
    }
    final values = <String, String>{
      '-D': config.decoys,
      '--spoof-mac': config.spoofMac,
      '-S': config.sourceIp,
      '-e': config.interface,
      '--data-length': config.dataLength,
      '--ttl': config.ttl,
      '--proxies': config.proxies,
      '--stats-every': config.statsEvery,
    };
    for (final entry in values.entries) {
      if (entry.value.trim().isEmpty) continue;
      draft.valueFlag(
        entry.key,
        entry.value.trim(),
        description: 'Opción avanzada ${entry.key}.',
        step: NmapStep.advanced,
      );
    }
    if (config.sendMode.flag != null) {
      draft.flag(
        config.sendMode.flag!,
        description: 'Modo de envío de paquetes: ${config.sendMode.label}.',
        step: NmapStep.advanced,
      );
    }
    if (config.verbosity.flag != null) {
      draft.flag(
        config.verbosity.flag!,
        description:
            'Nivel de detalle de la salida: ${config.verbosity.label}.',
        step: NmapStep.advanced,
      );
    }
  }

  List<NmapScriptArg> _effectiveScriptArgs(NmapScanConfig config) {
    return config.scriptArgs.where((arg) => arg.key.trim().isNotEmpty).toList();
  }

  Set<String> _scriptNames(NmapScanConfig config) {
    return <String>{
      for (final category in config.scriptCategories) category.id,
      for (final script in config.customScripts)
        if (script.trim().isNotEmpty) script.trim(),
    };
  }

  String _summary(
    NmapScanConfig config,
    List<String> targets,
    Set<String> scripts,
  ) {
    final parts = <String>[
      '${config.technique.label} sobre ${targets.join(', ')}',
    ];
    parts.add(switch (config.portPreset) {
      NmapPortPreset.defaultPorts => 'puertos por defecto',
      NmapPortPreset.fast => 'top 100 puertos',
      NmapPortPreset.all => 'todos los puertos',
      NmapPortPreset.topPorts => 'top ${config.topPorts} puertos',
      NmapPortPreset.custom => 'puertos ${config.customPorts}',
    });
    if (config.detectionFlags.contains(NmapDetectionFlag.aggressive)) {
      parts.add('detección agresiva');
    } else {
      if (config.detectionFlags.contains(NmapDetectionFlag.serviceVersion) ||
          config.detectionFlags.contains(NmapDetectionFlag.versionAll) ||
          config.detectionFlags.contains(NmapDetectionFlag.versionLight)) {
        parts.add('detección de versiones');
      }
      if (config.detectionFlags.contains(NmapDetectionFlag.osDetection)) {
        parts.add('detección de SO');
      }
    }
    if (scripts.isNotEmpty) {
      parts.add('scripts ${scripts.join(', ')}');
    }
    parts.add('timing ${config.timing.label}');
    if (config.technique == NmapTechnique.idle &&
        config.idleZombie.isNotEmpty) {
      parts.add('idle ${config.idleZombie}');
    }
    final cleaned = parts.where((part) => part.isNotEmpty).toList();
    return '${cleaned.join(' · ')}.';
  }

  List<String> _parseTargets(String raw) {
    return raw
        .split(RegExp(r'\s+'))
        .map((target) => target.trim())
        .where((target) => target.isNotEmpty)
        .toList();
  }

  List<String> _parseExclude(String raw) {
    return raw
        .split(RegExp(r'[\s,]+'))
        .map((target) => target.trim())
        .where((target) => target.isNotEmpty)
        .toList();
  }

  bool _validTarget(String target) {
    if (target.startsWith('-')) return false;
    return RegExp(_targetPattern).hasMatch(target);
  }

  bool _validPortSpec(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return false;
    for (final part in value.split(',')) {
      final match = RegExp(_portPattern).firstMatch(part.trim());
      if (match == null) return false;
      final start = int.parse(match.group(1)!);
      final end = match.group(2) == null ? start : int.parse(match.group(2)!);
      if (start < 1 || start > 65535 || end < 1 || end > 65535 || end < start) {
        return false;
      }
    }
    return true;
  }

  bool _validInt(String raw, {required int min, required int max}) {
    final value = int.tryParse(raw.trim());
    return value != null && value >= min && value <= max;
  }

  bool _validTime(String raw) => RegExp(_timePattern).hasMatch(raw.trim());

  AppError _fail(String code, String detail) {
    return CouldNotExecute(code, details: detail);
  }
}

/// Accumulates executable, arguments, tokens and explanations in sync.
final class _Draft {
  _Draft({required this.useSudo}) {
    if (useSudo) {
      _executable = 'sudo';
      _arguments.addAll(const ['-n', 'nmap']);
      _tokens.addAll(const [
        NmapCommandToken(text: 'sudo', kind: NmapTokenKind.sudo),
        NmapCommandToken(text: '-n', kind: NmapTokenKind.option),
        NmapCommandToken(text: 'nmap', kind: NmapTokenKind.executable),
      ]);
      _segments.add(
        const NmapCommandSegment(
          title: 'sudo -n',
          description:
              'Eleva privilegios sin pedir contraseña. Si sudo la requiere, '
              'el escaneo fallará; en este equipo la app ya corre como root.',
        ),
      );
    } else {
      _executable = 'nmap';
      _tokens.add(
        const NmapCommandToken(text: 'nmap', kind: NmapTokenKind.executable),
      );
    }
  }

  final bool useSudo;
  late final String _executable;
  final List<String> _arguments = [];
  final List<NmapCommandToken> _tokens = [];
  final List<NmapCommandSegment> _segments = [];

  void flag(
    String flag, {
    required String description,
    required NmapStep step,
    NmapTokenKind kind = NmapTokenKind.option,
  }) {
    _arguments.add(flag);
    _tokens.add(NmapCommandToken(text: flag, kind: kind, step: step));
    _segments.add(
      NmapCommandSegment(title: flag, description: description, step: step),
    );
  }

  void valueFlag(
    String flag,
    String value, {
    required String description,
    required NmapStep step,
    NmapTokenKind kind = NmapTokenKind.option,
  }) {
    final text = '$flag $value';
    _arguments.addAll([flag, value]);
    _tokens.add(NmapCommandToken(text: text, kind: kind, step: step));
    _segments.add(
      NmapCommandSegment(title: text, description: description, step: step),
    );
  }

  void joinedFlag(
    String flag,
    String value, {
    required String description,
    required NmapStep step,
  }) {
    final text = '$flag$value';
    _arguments.add(text);
    _tokens.add(
      NmapCommandToken(text: text, kind: NmapTokenKind.option, step: step),
    );
    _segments.add(
      NmapCommandSegment(title: text, description: description, step: step),
    );
  }

  void equalsFlag(
    String flag,
    String value, {
    required String description,
    required NmapStep step,
    NmapTokenKind kind = NmapTokenKind.option,
  }) {
    final text = '$flag=$value';
    _arguments.add(text);
    _tokens.add(NmapCommandToken(text: text, kind: kind, step: step));
    _segments.add(
      NmapCommandSegment(title: text, description: description, step: step),
    );
  }

  void target(String target) {
    _arguments.add(target);
    _tokens.add(
      NmapCommandToken(
        text: target,
        kind: NmapTokenKind.target,
        step: NmapStep.target,
      ),
    );
    _segments.add(
      NmapCommandSegment(
        title: target,
        description: 'Objetivo del escaneo.',
        step: NmapStep.target,
      ),
    );
  }

  NmapCommand build({required String summary, required List<String> targets}) {
    return NmapCommand(
      executable: _executable,
      arguments: List.unmodifiable(_arguments),
      tokens: List.unmodifiable(_tokens),
      segments: List.unmodifiable(_segments),
      summary: summary,
      isSudo: useSudo,
      targets: List.unmodifiable(targets),
    );
  }
}
