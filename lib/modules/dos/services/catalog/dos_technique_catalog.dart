import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_param_spec.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/command_builder/amplification_argv_builder.dart';
import 'package:dry_devil/modules/dos/services/command_builder/application_flood_argv_builder.dart';
import 'package:dry_devil/modules/dos/services/command_builder/i_dos_argv_builder.dart';
import 'package:dry_devil/modules/dos/services/command_builder/resource_exhaustion_argv_builder.dart';
import 'package:dry_devil/modules/dos/services/command_builder/transport_flood_argv_builder.dart';
import 'package:dry_devil/modules/dos/services/command_builder/wireless_argv_builder.dart';

/// Declarative registry of the 18 v1 DoS techniques.
///
/// The catalog is immutable and dependency-free: the service, the UI and SDUI
/// all read the same specs. Adding a technique means adding a spec here and
/// teaching its family builder about the new id.
final class DosTechniqueCatalog {
  const DosTechniqueCatalog();

  static const List<DosTechniqueSpec> _techniques = [
    // L4 — transporte.
    DosTechniqueSpec(
      id: 'syn_flood',
      family: DosFamily.transport,
      label: 'SYN flood',
      summary:
          'Inunda el objetivo con paquetes TCP SYN sin completar el saludo.',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root],
      params: [
        _synPortParam,
        _rateParam,
        _durationParam,
        _floodParam,
        _randSourceParam,
        _portSweepParam,
        _tcpFlagParam,
        _dataSizeParam,
        _ttlParam,
        _sourcePortParam,
        _windowParam,
        _fragmentParam,
        _tosParam,
      ],
      riskNote:
          'Puede degradar el enlace y la tabla de conexiones del objetivo.',
    ),
    DosTechniqueSpec(
      id: 'udp_flood',
      family: DosFamily.transport,
      label: 'UDP flood',
      summary: 'Envía datagramas UDP masivos contra un puerto del objetivo.',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root],
      params: [
        _udpPortParam,
        _rateParam,
        _durationParam,
        _floodParam,
        _randSourceParam,
        _portSweepParam,
        _dataSizeParam,
        _ttlParam,
        _sourcePortParam,
        _fragmentParam,
        _tosParam,
      ],
      riskNote:
          'El tráfico UDP puede saturar el enlace y disparar respuestas ICMP.',
    ),
    DosTechniqueSpec(
      id: 'icmp_flood',
      family: DosFamily.transport,
      label: 'ICMP flood',
      summary: 'Inunda el objetivo con paquetes ICMP echo (ping flood).',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root],
      params: [
        _rateParam,
        _durationParam,
        _floodParam,
        _randSourceParam,
        _dataSizeParam,
        _ttlParam,
        _fragmentParam,
        _tosParam,
      ],
      riskNote:
          'Afecta a todo el segmento y puede ser bloqueado por el firewall.',
    ),
    DosTechniqueSpec(
      id: 'tcp_connect_flood',
      family: DosFamily.transport,
      label: 'Flood de conexiones TCP',
      summary: 'Abre conexiones TCP completas a gran velocidad con nping.',
      binary: 'nping',
      aptPackage: 'nmap',
      toolId: DosToolId.nping,
      risk: DosRisk.high,
      requirements: [DosRequirement.root],
      params: [
        _synPortParam,
        _rateParam,
        _durationParam,
        _sourceIpParam,
        _sourcePortParam,
        _ttlParam,
        _dataLengthParam,
      ],
      riskNote: 'Consume sockets del objetivo y del equipo auditor.',
    ),

    // L7 — aplicación.
    DosTechniqueSpec(
      id: 'http_flood',
      family: DosFamily.application,
      label: 'HTTP flood',
      summary: 'Genera peticiones HTTP concurrentes con Siege.',
      binary: 'siege',
      aptPackage: 'siege',
      toolId: DosToolId.siege,
      risk: DosRisk.medium,
      requirements: [DosRequirement.url],
      params: [
        _httpPortParam,
        _httpPathParam,
        _tlsParam,
        _concurrencyParam,
        _durationParam,
      ],
      riskNote: 'Satura el servidor web.',
    ),
    DosTechniqueSpec(
      id: 'slowloris',
      family: DosFamily.application,
      label: 'Slowloris (headers lentos)',
      summary: 'Mantiene conexiones abiertas enviando cabeceras HTTP lentas.',
      binary: 'slowhttptest',
      aptPackage: 'slowhttptest',
      toolId: DosToolId.slowhttptest,
      risk: DosRisk.medium,
      requirements: [DosRequirement.url],
      params: [
        _httpPortParam,
        _httpPathParam,
        _tlsParam,
        _concurrencyParam,
        _slowRateParam,
        _intervalParam,
        _durationParam,
      ],
      riskNote: 'Agota el pool de workers HTTP con pocas conexiones.',
    ),
    DosTechniqueSpec(
      id: 'slow_read',
      family: DosFamily.application,
      label: 'Slow read',
      summary: 'Lee las respuestas HTTP muy despacio para retener conexiones.',
      binary: 'slowhttptest',
      aptPackage: 'slowhttptest',
      toolId: DosToolId.slowhttptest,
      risk: DosRisk.medium,
      requirements: [DosRequirement.url],
      params: [
        _httpPortParam,
        _httpPathParam,
        _tlsParam,
        _concurrencyParam,
        _slowRateParam,
        _intervalParam,
        _durationParam,
      ],
      riskNote: 'Retiene buffers y conexiones del servidor web.',
    ),
    DosTechniqueSpec(
      id: 'slow_post',
      family: DosFamily.application,
      label: 'Slow body (POST lento)',
      summary: 'Envía cuerpos POST byte a byte para agotar el servidor.',
      binary: 'slowhttptest',
      aptPackage: 'slowhttptest',
      toolId: DosToolId.slowhttptest,
      risk: DosRisk.medium,
      requirements: [DosRequirement.url],
      params: [
        _httpPortParam,
        _httpPathParam,
        _tlsParam,
        _concurrencyParam,
        _slowRateParam,
        _intervalParam,
        _durationParam,
      ],
      riskNote: 'Consume workers y ancho de banda del servidor HTTP.',
    ),

    // Recursos.
    DosTechniqueSpec(
      id: 'dhcp_starvation',
      family: DosFamily.resource,
      label: 'DHCP starvation',
      summary: 'Agota el pool de direcciones DHCP del segmento local.',
      binary: 'yersinia',
      aptPackage: 'yersinia',
      toolId: DosToolId.yersinia,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.interface],
      params: [_interfaceParam, _durationParam],
      riskNote: 'Puede dejar sin dirección IP a clientes legítimos de la red.',
      requiresTarget: false,
    ),
    DosTechniqueSpec(
      id: 'arp_flood',
      family: DosFamily.resource,
      label: 'ARP flood',
      summary: 'Inunda la red local con respuestas ARP no solicitadas.',
      binary: 'arping',
      aptPackage: 'iputils-arping',
      toolId: DosToolId.arping,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.interface],
      params: [
        _interfaceParam,
        _count100Param,
        _arpIntervalParam,
        _durationParam,
      ],
      riskNote: 'Puede corromper la tabla ARP de switches y hosts cercanos.',
    ),
    DosTechniqueSpec(
      id: 'mac_flood',
      family: DosFamily.resource,
      label: 'MAC/CAM table flood',
      summary: 'Llena la tabla MAC (CAM) del switch con direcciones falsas.',
      binary: 'macof',
      aptPackage: 'dsniff',
      toolId: DosToolId.macof,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.interface],
      params: [_interfaceParam, _count1000Param, _durationParam],
      riskNote:
          'El switch puede empezar a inundar tráfico a todos los puertos.',
      requiresTarget: false,
    ),
    DosTechniqueSpec(
      id: 'tcp_exhaustion',
      family: DosFamily.resource,
      label: 'Agotamiento de conexiones',
      summary: 'Abre muchas conexiones TCP con nping para agotar el objetivo.',
      binary: 'nping',
      aptPackage: 'nmap',
      toolId: DosToolId.nping,
      risk: DosRisk.high,
      requirements: [DosRequirement.root],
      params: [_synPortParam, _rateParam, _count100Param, _durationParam],
      riskNote: 'Agota la tabla de conexiones y los recursos del servidor.',
    ),

    // Inalámbrico.
    DosTechniqueSpec(
      id: 'deauth_flood',
      family: DosFamily.wireless,
      label: 'Deauth/disassoc flood',
      summary: 'Expulsa clientes del punto de acceso con tramas deauth.',
      binary: 'aireplay-ng',
      aptPackage: 'aircrack-ng',
      toolId: DosToolId.aireplayNg,
      risk: DosRisk.high,
      requirements: [
        DosRequirement.root,
        DosRequirement.interface,
        DosRequirement.monitorMode,
        DosRequirement.bssid,
      ],
      params: [_interfaceParam, _bssidParam, _clientParam, _durationParam],
      riskNote: 'Interrumpe el servicio WiFi de clientes cercanos.',
    ),
    DosTechniqueSpec(
      id: 'auth_flood',
      family: DosFamily.wireless,
      label: 'Auth flood',
      summary: 'Inunda el AP con peticiones de autenticación.',
      binary: 'mdk4',
      aptPackage: 'mdk4',
      toolId: DosToolId.mdk4,
      risk: DosRisk.high,
      requirements: [
        DosRequirement.root,
        DosRequirement.interface,
        DosRequirement.monitorMode,
      ],
      params: [_interfaceParam, _optionalBssidParam, _durationParam],
      riskNote: 'Satura la tabla de asociación del punto de acceso.',
    ),
    DosTechniqueSpec(
      id: 'beacon_flood',
      family: DosFamily.wireless,
      label: 'Beacon flood',
      summary: 'Crea cientos de SSID falsos con tramas beacon.',
      binary: 'mdk4',
      aptPackage: 'mdk4',
      toolId: DosToolId.mdk4,
      risk: DosRisk.high,
      requirements: [
        DosRequirement.root,
        DosRequirement.interface,
        DosRequirement.monitorMode,
      ],
      params: [_interfaceParam, _durationParam],
      riskNote: 'Contamina el espectro y confunde a clientes en escaneo.',
    ),

    // Amplificación / reflection.
    DosTechniqueSpec(
      id: 'dns_amplification',
      family: DosFamily.amplification,
      label: 'DNS amplification',
      summary: 'Refleja consultas DNS con la víctima como fuente spoofeada.',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.spoofing],
      params: [
        _dnsSpoofParam,
        _dnsPayloadParam,
        _dnsPortParam,
        _rateParam,
        _durationParam,
      ],
      riskNote:
          'El objetivo es el resolver y la fuente spoofeada es la víctima. '
          'Alto impacto en terceros.',
    ),
    DosTechniqueSpec(
      id: 'ntp_amplification',
      family: DosFamily.amplification,
      label: 'NTP monlist',
      summary: 'Refleja monlist de NTP con la víctima como fuente spoofeada.',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.spoofing],
      params: [
        _ntpSpoofParam,
        _ntpPayloadParam,
        _ntpPortParam,
        _rateParam,
        _durationParam,
      ],
      riskNote:
          'El objetivo es el servidor NTP y la fuente spoofeada es la víctima. '
          'Alto impacto en terceros.',
    ),
    DosTechniqueSpec(
      id: 'memcached_amplification',
      family: DosFamily.amplification,
      label: 'Memcached amplification',
      summary: 'Refleja estadísticas de memcached con fuente spoofeada.',
      binary: 'hping3',
      aptPackage: 'hping3',
      toolId: DosToolId.hping3,
      risk: DosRisk.high,
      requirements: [DosRequirement.root, DosRequirement.spoofing],
      params: [
        _memcachedSpoofParam,
        _memcachedPayloadParam,
        _memcachedPortParam,
        _rateParam,
        _durationParam,
      ],
      riskNote:
          'El objetivo es el servidor memcached y la fuente spoofeada es la '
          'víctima. Alto impacto en terceros.',
    ),
  ];

  /// All registered techniques, grouped by family.
  List<DosTechniqueSpec> get all => _techniques;

  /// Techniques of one family, in catalog order.
  List<DosTechniqueSpec> forFamily(DosFamily family) {
    return [
      for (final spec in _techniques)
        if (spec.family == family) spec,
    ];
  }

  /// Looks a technique up by its stable id; `null` when unknown.
  DosTechniqueSpec? byId(String id) {
    for (final spec in _techniques) {
      if (spec.id == id) return spec;
    }
    return null;
  }

  /// Reason shown for families whose backend is not implemented yet.
  static const String pendingBackendReason =
      'Backend pendiente para esta familia.';

  /// Families with a real backend in this phase.
  ///
  /// Transport (L4), application (L7), resource and wireless techniques can
  /// run; the amplification family stays declared in the catalog but disabled
  /// in the UI.
  bool supportsFamily(DosFamily family) {
    return family == DosFamily.transport ||
        family == DosFamily.application ||
        family == DosFamily.resource ||
        family == DosFamily.wireless;
  }

  /// Declares whether [family] can run at all in this phase.
  DosTechniqueAvailability familyAvailability(DosFamily family) {
    return supportsFamily(family)
        ? const DosTechniqueAvailability.available()
        : const DosTechniqueAvailability.unavailable(pendingBackendReason);
  }

  /// Checks whether [spec] can run with the current [capabilities].
  DosTechniqueAvailability availability(
    DosTechniqueSpec spec,
    DosCapabilities capabilities,
  ) {
    if (!supportsFamily(spec.family)) {
      return const DosTechniqueAvailability.unavailable(pendingBackendReason);
    }
    if (spec.requires(DosRequirement.root) && !capabilities.isRoot) {
      return const DosTechniqueAvailability.unavailable(
        'Requiere privilegios de root.',
      );
    }
    if (!capabilities.isInstalled(spec.toolId)) {
      return DosTechniqueAvailability.unavailable(
        'Falta ${spec.binary} (paquete ${spec.aptPackage}).',
      );
    }
    // Wireless runs do not require a pre-existing monitor interface: any
    // managed WiFi interface can be switched by the monitor manager, so the
    // monitorMode requirement is satisfied by either kind and the generic
    // interface/monitor checks below do not apply.
    if (spec.family == DosFamily.wireless) {
      if (!capabilities.hasWirelessInterface) {
        return DosTechniqueAvailability.unavailable(
          capabilities.iwAvailable
              ? 'No hay interfaz WiFi gestionada ni en modo monitor. '
                    'Verificá el adaptador con `iw dev`.'
              : 'Requiere iw y una interfaz WiFi. Instalá iw (paquete iw) y '
                    'verificá el adaptador.',
        );
      }
      return const DosTechniqueAvailability.available();
    }
    if (spec.requires(DosRequirement.interface) && !capabilities.hasInterface) {
      return const DosTechniqueAvailability.unavailable(
        'No hay interfaces de red disponibles.',
      );
    }
    if (spec.requires(DosRequirement.monitorMode) &&
        !capabilities.hasMonitorInterface) {
      return const DosTechniqueAvailability.unavailable(
        'No hay ninguna interfaz en modo monitor.',
      );
    }
    if (spec.requires(DosRequirement.spoofing) && !capabilities.isRoot) {
      return const DosTechniqueAvailability.unavailable(
        'El spoofing requiere root.',
      );
    }
    return const DosTechniqueAvailability.available();
  }

  /// Returns the family builder for [spec].
  IDosArgvBuilder builderFor(DosTechniqueSpec spec) {
    return switch (spec.family) {
      DosFamily.transport => const TransportFloodArgvBuilder(),
      DosFamily.application => const ApplicationFloodArgvBuilder(),
      DosFamily.resource => const ResourceExhaustionArgvBuilder(),
      DosFamily.wireless => const WirelessArgvBuilder(),
      DosFamily.amplification => const AmplificationArgvBuilder(),
    };
  }
}

// ---------------------------------------------------------------------------
// Shared parameter specs. Defaults are deliberately conservative.
// ---------------------------------------------------------------------------

const _durationParam = DosParamSpec(
  name: 'duration',
  label: 'Duración (s)',
  type: DosParamType.integer,
  defaultValue: 30,
  min: 1,
  max: 86400,
  step: 5,
  help: 'Tiempo máximo de la prueba; la app corta el proceso al cumplirse.',
);

const _rateParam = DosParamSpec(
  name: 'rate',
  label: 'Tasa (pps)',
  type: DosParamType.integer,
  defaultValue: 100,
  min: 1,
  max: 1000000,
  step: 10,
  help: 'Paquetes o peticiones por segundo. 0 no se permite.',
);

const _floodParam = DosParamSpec(
  name: 'flood',
  label: 'Sin pausa',
  type: DosParamType.boolean,
  defaultValue: false,
  advanced: true,
  help: 'Envía sin pausa; ignora la tasa.',
);

const _randSourceParam = DosParamSpec(
  name: 'randSource',
  label: 'Origen aleatorio',
  type: DosParamType.boolean,
  defaultValue: false,
  advanced: true,
  help: 'IP de origen aleatoria por paquete (`--rand-source`).',
);

const _portSweepParam = DosParamSpec(
  name: 'portSweep',
  label: 'Puerto rotativo',
  type: DosParamType.boolean,
  defaultValue: false,
  advanced: true,
  help: 'Rota el puerto destino (`-p ++1`); ignora el puerto fijo.',
);

const _tcpFlagParam = DosParamSpec(
  name: 'tcpFlag',
  label: 'Bandera TCP',
  type: DosParamType.choice,
  defaultValue: 'syn',
  choices: [
    DosParamChoice(value: 'syn', label: 'SYN (-S)'),
    DosParamChoice(value: 'ack', label: 'ACK (-A)'),
    DosParamChoice(value: 'fin', label: 'FIN (-F)'),
    DosParamChoice(value: 'rst', label: 'RST (-R)'),
    DosParamChoice(value: 'push', label: 'PUSH (-P)'),
    DosParamChoice(value: 'urg', label: 'URG (-U)'),
    DosParamChoice(value: 'xmas', label: 'Xmas (-X)'),
    DosParamChoice(value: 'ymas', label: 'Ymas (-Y)'),
  ],
  advanced: true,
  help: 'Bandera TCP para el flood.',
);

const _dataSizeParam = DosParamSpec(
  name: 'dataSize',
  label: 'Datos por paquete',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 65495,
  advanced: true,
  help: 'Payload por paquete; 0 = sin datos.',
);

const _ttlParam = DosParamSpec(
  name: 'ttl',
  label: 'TTL',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 255,
  advanced: true,
  help: 'TTL; 0 = valor del sistema.',
);

const _sourcePortParam = DosParamSpec(
  name: 'sourcePort',
  label: 'Puerto origen',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 65535,
  advanced: true,
  help: 'Puerto origen; 0 = aleatorio del sistema.',
);

const _windowParam = DosParamSpec(
  name: 'window',
  label: 'Ventana TCP',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 65535,
  advanced: true,
  help: 'Ventana TCP; 0 = valor por defecto.',
);

const _fragmentParam = DosParamSpec(
  name: 'fragment',
  label: 'Fragmentar',
  type: DosParamType.boolean,
  defaultValue: false,
  advanced: true,
  help: 'Fragmenta los paquetes (`-f`).',
);

const _tosParam = DosParamSpec(
  name: 'tos',
  label: 'TOS',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 255,
  advanced: true,
  help: 'TOS; 0 = valor por defecto.',
);

const _sourceIpParam = DosParamSpec(
  name: 'sourceIp',
  label: 'IP de origen',
  type: DosParamType.ip,
  defaultValue: '',
  advanced: true,
  help: 'IP de origen para nping; vacío = la del sistema.',
);

const _dataLengthParam = DosParamSpec(
  name: 'dataLength',
  label: 'Payload nping',
  type: DosParamType.integer,
  defaultValue: 0,
  min: 0,
  max: 65507,
  advanced: true,
  help: 'Payload nping; 0 = sin datos.',
);

const _slowRateParam = DosParamSpec(
  name: 'rate',
  label: 'Tasa (conn/s)',
  type: DosParamType.integer,
  defaultValue: 100,
  min: 1,
  max: 10000,
  step: 10,
  help: 'Conexiones nuevas por segundo.',
);

const _concurrencyParam = DosParamSpec(
  name: 'concurrency',
  label: 'Concurrencia',
  type: DosParamType.integer,
  defaultValue: 10,
  min: 1,
  max: 1000,
  step: 5,
  help: 'Conexiones simultáneas.',
);

const _intervalParam = DosParamSpec(
  name: 'interval',
  label: 'Intervalo (s)',
  type: DosParamType.integer,
  defaultValue: 10,
  min: 1,
  max: 300,
  step: 1,
  help: 'Segundos entre seguimientos de cada conexión lenta.',
);

const _synPortParam = DosParamSpec(
  name: 'port',
  label: 'Puerto TCP',
  type: DosParamType.port,
  required: true,
  defaultValue: 80,
  min: 1,
  max: 65535,
  step: 1,
  help: 'Puerto TCP del objetivo.',
);

const _udpPortParam = DosParamSpec(
  name: 'port',
  label: 'Puerto UDP',
  type: DosParamType.port,
  required: true,
  defaultValue: 53,
  min: 1,
  max: 65535,
  step: 1,
  help: 'Puerto UDP del objetivo.',
);

const _httpPortParam = DosParamSpec(
  name: 'port',
  label: 'Puerto HTTP(S)',
  type: DosParamType.port,
  required: true,
  defaultValue: 80,
  min: 1,
  max: 65535,
  step: 1,
  help: 'Puerto del servicio web (80 para HTTP, 443 para HTTPS).',
);

const _httpPathParam = DosParamSpec(
  name: 'path',
  label: 'Ruta HTTP',
  type: DosParamType.choice,
  defaultValue: '/',
  choices: _httpPaths,
  help: 'Ruta que se añade a la URL del objetivo.',
);

const _tlsParam = DosParamSpec(
  name: 'tls',
  label: 'Usar HTTPS',
  type: DosParamType.boolean,
  defaultValue: false,
  help: 'Compone https:// en la URL del objetivo.',
);

const _httpPaths = [
  DosParamChoice(value: '/', label: 'Raíz (/)'),
  DosParamChoice(value: '/login', label: 'Login (/login)'),
  DosParamChoice(value: '/api', label: 'API (/api)'),
  DosParamChoice(value: '/search', label: 'Búsqueda (/search)'),
];

const _interfaceParam = DosParamSpec(
  name: 'interface',
  label: 'Interfaz',
  type: DosParamType.interface,
  required: true,
  help: 'Interfaz de red detectada por el sistema.',
);

const _count100Param = DosParamSpec(
  name: 'count',
  label: 'Cantidad',
  type: DosParamType.integer,
  defaultValue: 100,
  min: 1,
  max: 1000000,
  step: 10,
  help: 'Número de paquetes o intentos.',
);

const _count1000Param = DosParamSpec(
  name: 'count',
  label: 'Cantidad',
  type: DosParamType.integer,
  defaultValue: 1000,
  min: 1,
  max: 1000000,
  step: 100,
  help: 'Número de direcciones MAC a generar.',
);

const _arpIntervalParam = DosParamSpec(
  name: 'interval',
  label: 'Intervalo (s)',
  type: DosParamType.integer,
  defaultValue: 1,
  min: 1,
  max: 60,
  step: 1,
  help: 'Segundos entre respuestas ARP.',
);

const _bssidParam = DosParamSpec(
  name: 'bssid',
  label: 'BSSID',
  type: DosParamType.mac,
  required: true,
  help: 'MAC del punto de acceso (aa:bb:cc:dd:ee:ff).',
);

const _optionalBssidParam = DosParamSpec(
  name: 'bssid',
  label: 'BSSID (opcional)',
  type: DosParamType.mac,
  help: 'Si se deja vacío, mdk4 elige los AP visibles.',
  advanced: true,
);

const _clientParam = DosParamSpec(
  name: 'client',
  label: 'Cliente (opcional)',
  type: DosParamType.mac,
  help: 'MAC del cliente a expulsar; vacío afecta a todos.',
  advanced: true,
);

const _dnsSpoofParam = _spoofSourceParam;
const _ntpSpoofParam = _spoofSourceParam;
const _memcachedSpoofParam = _spoofSourceParam;

const _spoofSourceParam = DosParamSpec(
  name: 'spoofSource',
  label: 'Fuente spoofeada (víctima)',
  type: DosParamType.ip,
  required: true,
  help: 'IP de la víctima que recibirá el tráfico reflejado.',
);

const _dnsPortParam = _amplificationPort53;
const _ntpPortParam = _amplificationPort123;
const _memcachedPortParam = _amplificationPort11211;

const _amplificationPort53 = DosParamSpec(
  name: 'port',
  label: 'Puerto UDP',
  type: DosParamType.port,
  required: true,
  defaultValue: 53,
  min: 1,
  max: 65535,
  advanced: true,
);

const _amplificationPort123 = DosParamSpec(
  name: 'port',
  label: 'Puerto UDP',
  type: DosParamType.port,
  required: true,
  defaultValue: 123,
  min: 1,
  max: 65535,
  advanced: true,
);

const _amplificationPort11211 = DosParamSpec(
  name: 'port',
  label: 'Puerto UDP',
  type: DosParamType.port,
  required: true,
  defaultValue: 11211,
  min: 1,
  max: 65535,
  advanced: true,
);

const _dnsPayloadParam = DosParamSpec(
  name: 'payload',
  label: 'Payload',
  type: DosParamType.payload,
  required: true,
  defaultValue: 'dns_any',
  choices: _amplificationPayloads,
  help: 'Plantilla de payload de amplificación.',
);

const _ntpPayloadParam = DosParamSpec(
  name: 'payload',
  label: 'Payload',
  type: DosParamType.payload,
  required: true,
  defaultValue: 'ntp_monlist',
  choices: _amplificationPayloads,
  help: 'Plantilla de payload de amplificación.',
);

const _memcachedPayloadParam = DosParamSpec(
  name: 'payload',
  label: 'Payload',
  type: DosParamType.payload,
  required: true,
  defaultValue: 'memcached_stats',
  choices: _amplificationPayloads,
  help: 'Plantilla de payload de amplificación.',
);

const _amplificationPayloads = [
  DosParamChoice(value: 'dns_any', label: 'DNS ANY'),
  DosParamChoice(value: 'ntp_monlist', label: 'NTP monlist'),
  DosParamChoice(value: 'memcached_stats', label: 'Memcached stats'),
];
