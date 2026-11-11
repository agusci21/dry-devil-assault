import 'package:equatable/equatable.dart';

/// Wizard steps of the Nmap feature.
enum NmapStep {
  target(label: 'Objetivo'),
  scan(label: 'Escaneo'),
  detection(label: 'Detección'),
  advanced(label: 'Avanzado'),
  confirm(label: 'Confirmar');

  const NmapStep({required this.label});

  final String label;
}

/// TCP/UDP/other scan technique. `flags` are emitted as-is.
enum NmapTechnique {
  defaultScan(
    label: 'Predeterminado',
    flags: [],
    description: 'Nmap elige TCP SYN (root) o TCP connect (sin privilegios).',
  ),
  tcpSyn(
    label: 'TCP SYN (-sS)',
    flags: ['-sS'],
    description: 'Escaneo TCP SYN, rápido y sigiloso. Requiere privilegios.',
  ),
  tcpConnect(
    label: 'TCP connect (-sT)',
    flags: ['-sT'],
    description: 'Conexión TCP completa; no requiere raw sockets.',
  ),
  tcpFin(
    label: 'TCP FIN (-sF)',
    flags: ['-sF'],
    description: 'Envía paquetes FIN para intentar evadir filtros.',
  ),
  tcpNull(
    label: 'TCP NULL (-sN)',
    flags: ['-sN'],
    description: 'Escaneo TCP NULL, útil contra algunos firewalls.',
  ),
  tcpXmas(
    label: 'TCP Xmas (-sX)',
    flags: ['-sX'],
    description: 'Escaneo TCP Xmas con flags FIN, PSH y URG.',
  ),
  tcpAck(
    label: 'TCP ACK (-sA)',
    flags: ['-sA'],
    description: 'Detecta reglas de firewall mediante paquetes ACK.',
  ),
  tcpWindow(
    label: 'TCP Window (-sW)',
    flags: ['-sW'],
    description:
        'Escaneo TCP Window para diferenciar puertos abiertos/cerrados.',
  ),
  tcpMaimon(
    label: 'TCP Maimon (-sM)',
    flags: ['-sM'],
    description: 'Variante TCP FIN/ACK para evasión.',
  ),
  udp(
    label: 'UDP (-sU)',
    flags: ['-sU'],
    description: 'Escaneo UDP; más lento y dependiente de respuestas ICMP.',
  ),
  tcpSynUdp(
    label: 'TCP SYN + UDP (-sS -sU)',
    flags: ['-sS', '-sU'],
    description: 'Combina escaneo TCP SYN y UDP en una sola ejecución.',
  ),
  tcpConnectUdp(
    label: 'TCP connect + UDP (-sT -sU)',
    flags: ['-sT', '-sU'],
    description: 'Combina TCP connect y UDP sin raw sockets TCP.',
  ),
  sctpInit(
    label: 'SCTP INIT (-sY)',
    flags: ['-sY'],
    description: 'Escaneo SCTP INIT.',
  ),
  sctpCookie(
    label: 'SCTP COOKIE-ECHO (-sZ)',
    flags: ['-sZ'],
    description: 'Escaneo SCTP COOKIE-ECHO.',
  ),
  ipProtocol(
    label: 'Protocolos IP (-sO)',
    flags: ['-sO'],
    description: 'Determina qué protocolos IP acepta el objetivo.',
  ),
  pingSweep(
    label: 'Descubrimiento ping (-sn)',
    flags: ['-sn'],
    description: 'Solo descubre hosts, sin escanear puertos.',
  ),
  listScan(
    label: 'Listar objetivos (-sL)',
    flags: ['-sL'],
    description: 'Resuelve y lista los objetivos sin enviar paquetes.',
  ),
  idle(
    label: 'Idle scan (-sI)',
    flags: [],
    description: 'Escaneo idle mediante un host zombie.',
    requiresZombie: true,
  );

  const NmapTechnique({
    required this.label,
    required this.flags,
    required this.description,
    this.requiresZombie = false,
  });

  final String label;
  final List<String> flags;
  final String description;
  final bool requiresZombie;
}

/// Port selection strategy.
enum NmapPortPreset {
  defaultPorts(label: 'Puertos por defecto (top 1000)'),
  fast(label: 'Rápido (-F, top 100)'),
  all(label: 'Todos los puertos (-p-)'),
  topPorts(label: 'Top N puertos (--top-ports)'),
  custom(label: 'Personalizado (-p)');

  const NmapPortPreset({required this.label});

  final String label;
}

/// Host discovery options (`-Pn`, `-PS`, `-n`, …).
enum NmapDiscoveryFlag {
  noPing(
    flag: '-Pn',
    label: 'Sin ping (-Pn)',
    description: 'Trata al objetivo como activo y omite el descubrimiento.',
  ),
  arpPing(
    flag: '-PR',
    label: 'ARP ping (-PR)',
    description: 'Descubrimiento ARP en la red local.',
  ),
  disableArpPing(
    flag: '--disable-arp-ping',
    label: 'Desactivar ARP ping',
    description: 'Evita el descubrimiento ARP automático.',
  ),
  noDns(
    flag: '-n',
    label: 'Sin resolución DNS (-n)',
    description: 'No resuelve nombres ni hace DNS inverso.',
  ),
  alwaysResolve(
    flag: '-R',
    label: 'Resolver siempre (-R)',
    description: 'Fuerza la resolución DNS inversa de todos los objetivos.',
  ),
  systemDns(
    flag: '--system-dns',
    label: 'Usar DNS del sistema',
    description: 'Usa el resolver del sistema en vez del DNS interno de Nmap.',
  ),
  icmpEcho(
    flag: '-PE',
    label: 'ICMP echo (-PE)',
    description: 'Ping ICMP echo clásico.',
  ),
  tcpSynPing(
    flag: '-PS',
    label: 'TCP SYN ping (-PS)',
    description: 'Ping TCP SYN a los puertos indicados.',
    needsPorts: true,
  ),
  tcpAckPing(
    flag: '-PA',
    label: 'TCP ACK ping (-PA)',
    description: 'Ping TCP ACK a los puertos indicados.',
    needsPorts: true,
  ),
  udpPing(
    flag: '-PU',
    label: 'UDP ping (-PU)',
    description: 'Ping UDP a los puertos indicados.',
    needsPorts: true,
  ),
  sctpPing(
    flag: '-PY',
    label: 'SCTP ping (-PY)',
    description: 'Ping SCTP a los puertos indicados.',
    needsPorts: true,
  ),
  icmpTimestamp(
    flag: '-PP',
    label: 'ICMP timestamp (-PP)',
    description: 'Ping ICMP timestamp.',
  ),
  icmpNetmask(
    flag: '-PM',
    label: 'ICMP netmask (-PM)',
    description: 'Ping ICMP netmask.',
  );

  const NmapDiscoveryFlag({
    required this.flag,
    required this.label,
    required this.description,
    this.needsPorts = false,
  });

  final String flag;
  final String label;
  final String description;
  final bool needsPorts;
}

/// Service/OS detection and output options.
enum NmapDetectionFlag {
  serviceVersion(
    flag: '-sV',
    label: 'Detección de versiones (-sV)',
    description: 'Identifica el servicio y la versión en cada puerto abierto.',
  ),
  versionAll(
    flag: '--version-all',
    label: 'Probar todas las versiones',
    description:
        'Prueba todas las sondas de versión (equivale a intensidad 9).',
  ),
  versionLight(
    flag: '--version-light',
    label: 'Detección ligera',
    description: 'Usa menos sondas de versión (equivale a intensidad 2).',
  ),
  osDetection(
    flag: '-O',
    label: 'Detección de sistema operativo (-O)',
    description: 'Intenta identificar el sistema operativo del objetivo.',
  ),
  osscanLimit(
    flag: '--osscan-limit',
    label: 'Limitar detección de SO',
    description: 'Solo intenta SO en hosts con al menos un puerto abierto y uno cerrado.',
  ),
  osscanGuess(
    flag: '--osscan-guess',
    label: 'Adivinar SO',
    description: 'Acepta coincidencias de SO menos exactas.',
  ),
  aggressive(
    flag: '-A',
    label: 'Modo agresivo (-A)',
    description: 'Activa -sV, -O, scripts default y traceroute.',
  ),
  traceroute(
    flag: '--traceroute',
    label: 'Traceroute',
    description: 'Traza la ruta hacia cada host.',
  ),
  reason(
    flag: '--reason',
    label: 'Mostrar motivo (--reason)',
    description: 'Explica por qué Nmap considera abierto/cerrado cada puerto.',
  ),
  openOnly(
    flag: '--open',
    label: 'Solo puertos abiertos (--open)',
    description: 'Oculta de la salida los puertos cerrados y filtrados.',
  );

  const NmapDetectionFlag({
    required this.flag,
    required this.label,
    required this.description,
  });

  final String flag;
  final String label;
  final String description;
}

/// NSE script categories.
enum NmapScriptCategory {
  auth(id: 'auth', label: 'auth'),
  broadcast(id: 'broadcast', label: 'broadcast'),
  brute(id: 'brute', label: 'brute'),
  defaultScripts(id: 'default', label: 'default'),
  discovery(id: 'discovery', label: 'discovery'),
  dos(id: 'dos', label: 'dos'),
  exploit(id: 'exploit', label: 'exploit'),
  external(id: 'external', label: 'external'),
  fuzzer(id: 'fuzzer', label: 'fuzzer'),
  intrusive(id: 'intrusive', label: 'intrusive'),
  malware(id: 'malware', label: 'malware'),
  safe(id: 'safe', label: 'safe'),
  version(id: 'version', label: 'version'),
  vuln(id: 'vuln', label: 'vuln');

  const NmapScriptCategory({required this.id, required this.label});

  final String id;
  final String label;
}

/// Nmap timing template.
enum NmapTiming {
  paranoid(label: 'T0 · Paranoico', flag: '-T0'),
  sneaky(label: 'T1 · Sigiloso', flag: '-T1'),
  polite(label: 'T2 · Educado', flag: '-T2'),
  normal(label: 'T3 · Normal', flag: '-T3'),
  aggressive(label: 'T4 · Agresivo', flag: '-T4'),
  insane(label: 'T5 · Insano', flag: '-T5');

  const NmapTiming({required this.label, required this.flag});

  final String label;
  final String flag;
}

/// Advanced/evasion booleans.
enum NmapAdvancedFlag {
  defeatRstRateLimit(
    flag: '--defeat-rst-ratelimit',
    label: 'Ignorar límite RST',
    description: 'No reduce el ritmo cuando el objetivo limita respuestas RST.',
  ),
  defeatIcmpRateLimit(
    flag: '--defeat-icmp-ratelimit',
    label: 'Ignorar límite ICMP',
    description: 'No reduce el ritmo cuando el objetivo limita ICMP.',
  ),
  fragment(
    flag: '-f',
    label: 'Fragmentar paquetes (-f)',
    description: 'Fragmenta los paquetes para intentar evadir filtros.',
  ),
  randomizeHosts(
    flag: '--randomize-hosts',
    label: 'Aleatorizar hosts',
    description: 'Escanea los objetivos en orden aleatorio.',
  ),
  badsum(
    flag: '--badsum',
    label: 'Checksum inválido (--badsum)',
    description: 'Envía checksums inválidos para detectar firewalls.',
  ),
  packetTrace(
    flag: '--packet-trace',
    label: 'Traza de paquetes',
    description: 'Muestra cada paquete enviado y recibido.',
  ),
  ipv6(
    flag: '-6',
    label: 'Modo IPv6 (-6)',
    description: 'Fuerza el escaneo IPv6.',
  );

  const NmapAdvancedFlag({
    required this.flag,
    required this.label,
    required this.description,
  });

  final String flag;
  final String label;
  final String description;
}

/// Custom TCP flags for `--scanflags`.
enum NmapTcpFlag {
  syn('SYN'),
  ack('ACK'),
  fin('FIN'),
  rst('RST'),
  psh('PSH'),
  urg('URG');

  const NmapTcpFlag(this.token);

  final String token;
}

/// How packets are sent.
enum NmapSendMode {
  auto(label: 'Automático'),
  eth(label: 'Ethernet (--send-eth)', flag: '--send-eth'),
  ip(label: 'IP (--send-ip)', flag: '--send-ip');

  const NmapSendMode({required this.label, this.flag});

  final String label;
  final String? flag;
}

/// Output verbosity.
enum NmapVerbosity {
  normal(label: 'Normal'),
  verbose(label: 'Detallada (-v)', flag: '-v'),
  veryVerbose(label: 'Muy detallada (-vv)', flag: '-vv');

  const NmapVerbosity({required this.label, this.flag});

  final String label;
  final String? flag;
}

/// A NSE script argument (`key=value`).
final class NmapScriptArg extends Equatable {
  const NmapScriptArg({required this.key, required this.value});

  final String key;
  final String value;

  NmapScriptArg copyWith({String? key, String? value}) {
    return NmapScriptArg(key: key ?? this.key, value: value ?? this.value);
  }

  @override
  List<Object?> get props => [key, value];
}

/// Immutable configuration of a Nmap scan.
final class NmapScanConfig extends Equatable {
  const NmapScanConfig({
    this.targets = '192.168.54.0/24',
    this.excludeTargets = '',
    this.technique = NmapTechnique.defaultScan,
    this.idleZombie = '',
    this.portPreset = NmapPortPreset.defaultPorts,
    this.topPorts = '100',
    this.customPorts = '',
    this.excludePorts = '',
    this.sequential = false,
    this.discoveryFlags = const {},
    this.discoveryPorts = '80',
    this.dnsServers = '',
    this.detectionFlags = const {},
    this.versionIntensity = '7',
    this.maxOsTries = '',
    this.scriptCategories = const {},
    this.customScripts = const [],
    this.scriptArgs = const [],
    this.scriptTimeout = '',
    this.timing = NmapTiming.aggressive,
    this.minRate = '',
    this.maxRate = '',
    this.minParallelism = '',
    this.maxParallelism = '',
    this.minHostgroup = '',
    this.maxHostgroup = '',
    this.hostTimeout = '',
    this.scanDelay = '',
    this.maxRetries = '2',
    this.maxRttTimeout = '',
    this.initialRttTimeout = '',
    this.statsEvery = '',
    this.advancedFlags = const {},
    this.mtu = '',
    this.decoys = '',
    this.spoofMac = '',
    this.sourceIp = '',
    this.interface = '',
    this.sourcePort = '',
    this.dataLength = '',
    this.ttl = '',
    this.sendMode = NmapSendMode.auto,
    this.scanFlags = const {},
    this.proxies = '',
    this.verbosity = NmapVerbosity.verbose,
    this.inactivityTimeout = const Duration(minutes: 2),
  });

  final String targets;
  final String excludeTargets;
  final NmapTechnique technique;
  final String idleZombie;
  final NmapPortPreset portPreset;
  final String topPorts;
  final String customPorts;
  final String excludePorts;
  final bool sequential;
  final Set<NmapDiscoveryFlag> discoveryFlags;
  final String discoveryPorts;
  final String dnsServers;
  final Set<NmapDetectionFlag> detectionFlags;
  final String versionIntensity;
  final String maxOsTries;
  final Set<NmapScriptCategory> scriptCategories;
  final List<String> customScripts;
  final List<NmapScriptArg> scriptArgs;
  final String scriptTimeout;
  final NmapTiming timing;
  final String minRate;
  final String maxRate;
  final String minParallelism;
  final String maxParallelism;
  final String minHostgroup;
  final String maxHostgroup;
  final String hostTimeout;
  final String scanDelay;
  final String maxRetries;
  final String maxRttTimeout;
  final String initialRttTimeout;
  final String statsEvery;
  final Set<NmapAdvancedFlag> advancedFlags;
  final String mtu;
  final String decoys;
  final String spoofMac;
  final String sourceIp;
  final String interface;
  final String sourcePort;
  final String dataLength;
  final String ttl;
  final NmapSendMode sendMode;
  final Set<NmapTcpFlag> scanFlags;
  final String proxies;
  final NmapVerbosity verbosity;

  /// Tiempo sin actividad que la app tolera antes de abortar el escaneo.
  ///
  /// `Duration.zero` deshabilita el guardarraíl. Es una decisión de la
  /// aplicación, no un flag de nmap: no se emite en el comando y no debe
  /// confundirse con `hostTimeout`.
  final Duration inactivityTimeout;

  NmapScanConfig copyWith({
    String? targets,
    String? excludeTargets,
    NmapTechnique? technique,
    String? idleZombie,
    NmapPortPreset? portPreset,
    String? topPorts,
    String? customPorts,
    String? excludePorts,
    bool? sequential,
    Set<NmapDiscoveryFlag>? discoveryFlags,
    String? discoveryPorts,
    String? dnsServers,
    Set<NmapDetectionFlag>? detectionFlags,
    String? versionIntensity,
    String? maxOsTries,
    Set<NmapScriptCategory>? scriptCategories,
    List<String>? customScripts,
    List<NmapScriptArg>? scriptArgs,
    String? scriptTimeout,
    NmapTiming? timing,
    String? minRate,
    String? maxRate,
    String? minParallelism,
    String? maxParallelism,
    String? minHostgroup,
    String? maxHostgroup,
    String? hostTimeout,
    String? scanDelay,
    String? maxRetries,
    String? maxRttTimeout,
    String? initialRttTimeout,
    String? statsEvery,
    Set<NmapAdvancedFlag>? advancedFlags,
    String? mtu,
    String? decoys,
    String? spoofMac,
    String? sourceIp,
    String? interface,
    String? sourcePort,
    String? dataLength,
    String? ttl,
    NmapSendMode? sendMode,
    Set<NmapTcpFlag>? scanFlags,
    String? proxies,
    NmapVerbosity? verbosity,
    Duration? inactivityTimeout,
  }) {
    return NmapScanConfig(
      targets: targets ?? this.targets,
      excludeTargets: excludeTargets ?? this.excludeTargets,
      technique: technique ?? this.technique,
      idleZombie: idleZombie ?? this.idleZombie,
      portPreset: portPreset ?? this.portPreset,
      topPorts: topPorts ?? this.topPorts,
      customPorts: customPorts ?? this.customPorts,
      excludePorts: excludePorts ?? this.excludePorts,
      sequential: sequential ?? this.sequential,
      discoveryFlags: discoveryFlags ?? this.discoveryFlags,
      discoveryPorts: discoveryPorts ?? this.discoveryPorts,
      dnsServers: dnsServers ?? this.dnsServers,
      detectionFlags: detectionFlags ?? this.detectionFlags,
      versionIntensity: versionIntensity ?? this.versionIntensity,
      maxOsTries: maxOsTries ?? this.maxOsTries,
      scriptCategories: scriptCategories ?? this.scriptCategories,
      customScripts: customScripts ?? this.customScripts,
      scriptArgs: scriptArgs ?? this.scriptArgs,
      scriptTimeout: scriptTimeout ?? this.scriptTimeout,
      timing: timing ?? this.timing,
      minRate: minRate ?? this.minRate,
      maxRate: maxRate ?? this.maxRate,
      minParallelism: minParallelism ?? this.minParallelism,
      maxParallelism: maxParallelism ?? this.maxParallelism,
      minHostgroup: minHostgroup ?? this.minHostgroup,
      maxHostgroup: maxHostgroup ?? this.maxHostgroup,
      hostTimeout: hostTimeout ?? this.hostTimeout,
      scanDelay: scanDelay ?? this.scanDelay,
      maxRetries: maxRetries ?? this.maxRetries,
      maxRttTimeout: maxRttTimeout ?? this.maxRttTimeout,
      initialRttTimeout: initialRttTimeout ?? this.initialRttTimeout,
      statsEvery: statsEvery ?? this.statsEvery,
      advancedFlags: advancedFlags ?? this.advancedFlags,
      mtu: mtu ?? this.mtu,
      decoys: decoys ?? this.decoys,
      spoofMac: spoofMac ?? this.spoofMac,
      sourceIp: sourceIp ?? this.sourceIp,
      interface: interface ?? this.interface,
      sourcePort: sourcePort ?? this.sourcePort,
      dataLength: dataLength ?? this.dataLength,
      ttl: ttl ?? this.ttl,
      sendMode: sendMode ?? this.sendMode,
      scanFlags: scanFlags ?? this.scanFlags,
      proxies: proxies ?? this.proxies,
      verbosity: verbosity ?? this.verbosity,
      inactivityTimeout: inactivityTimeout ?? this.inactivityTimeout,
    );
  }

  @override
  List<Object?> get props => [
    targets,
    excludeTargets,
    technique,
    idleZombie,
    portPreset,
    topPorts,
    customPorts,
    excludePorts,
    sequential,
    _enumSetKey(discoveryFlags),
    discoveryPorts,
    dnsServers,
    _enumSetKey(detectionFlags),
    versionIntensity,
    maxOsTries,
    _enumSetKey(scriptCategories),
    _stringListKey(customScripts),
    _scriptArgsKey(scriptArgs),
    scriptTimeout,
    timing,
    minRate,
    maxRate,
    minParallelism,
    maxParallelism,
    minHostgroup,
    maxHostgroup,
    hostTimeout,
    scanDelay,
    maxRetries,
    maxRttTimeout,
    initialRttTimeout,
    statsEvery,
    _enumSetKey(advancedFlags),
    mtu,
    decoys,
    spoofMac,
    sourceIp,
    interface,
    sourcePort,
    dataLength,
    ttl,
    sendMode,
    _enumSetKey(scanFlags),
    proxies,
    verbosity,
    inactivityTimeout,
  ];
}

String _enumSetKey(Iterable<Enum> values) {
  final names = values.map((value) => value.name).toList()..sort();
  return names.join('|');
}

String _stringListKey(List<String> values) => values.join('|');

String _scriptArgsKey(List<NmapScriptArg> args) {
  return args.map((arg) => '${arg.key}=${arg.value}').join('|');
}
