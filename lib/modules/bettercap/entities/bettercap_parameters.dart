import 'package:equatable/equatable.dart';

const Object _unset = Object();

/// Presets de dominios que puede spoofear DNS.
///
/// El orden de esta lista es el orden fijo con el que se construye el comando
/// `dns.spoof.domains`, independientemente del orden de selección en la UI.
abstract final class DnsDomainPresets {
  static const List<String> values = ['lab.test', 'drydevil.lab', 'wpad.lab'];

  /// Indica si [domain] pertenece a los presets permitidos.
  static bool isAllowed(String domain) => values.contains(domain);

  /// Filtra y ordena dominios según el orden fijo de [values].
  static List<String> ordered(Iterable<String> domains) {
    final selected = domains.toSet();
    return [
      for (final domain in values)
        if (selected.contains(domain)) domain,
    ];
  }
}

/// Modo de dirección usado por `dns.spoof.address`.
enum AddressMode {
  iface('iface', 'Interfaz'),
  gateway('gateway', 'Gateway'),
  target('target', 'Un objetivo');

  const AddressMode(this.id, this.label);

  /// Identificador estable para persistencia.
  final String id;

  /// Etiqueta de UI en español.
  final String label;

  static AddressMode? fromId(String? id) {
    final value = id?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    for (final mode in values) {
      if (mode.id == value || mode.name.toLowerCase() == value) return mode;
    }
    return null;
  }
}

/// Parámetros de `arp.spoof`.
final class ArpSpoofOptions extends Equatable {
  const ArpSpoofOptions({
    this.fullDuplex = true,
    this.internal = true,
    this.intervalMs = 1000,
    this.excludeDevice = true,
    this.powerSaveOff = true,
  });

  /// Intervalos permitidos, en milisegundos.
  static const List<int> intervalPresets = [250, 500, 1000, 2000, 3000];

  /// `arp.spoof.fullduplex`.
  final bool fullDuplex;

  /// `arp.spoof.internal` (incluye tráfico interno entre equipos de la LAN).
  final bool internal;

  /// `arp.spoof.interval`; `null` omite el comando (sin intervalo explícito).
  final int? intervalMs;

  /// Excluye la IP/MAC del dispositivo de los objetivos y del spoofing.
  final bool excludeDevice;

  /// Desactiva el ahorro de energía Wi-Fi mientras el ataque está activo.
  final bool powerSaveOff;

  ArpSpoofOptions copyWith({
    bool? fullDuplex,
    bool? internal,
    Object? intervalMs = _unset,
    bool? excludeDevice,
    bool? powerSaveOff,
  }) {
    return ArpSpoofOptions(
      fullDuplex: fullDuplex ?? this.fullDuplex,
      internal: internal ?? this.internal,
      intervalMs: identical(intervalMs, _unset)
          ? this.intervalMs
          : intervalMs as int?,
      excludeDevice: excludeDevice ?? this.excludeDevice,
      powerSaveOff: powerSaveOff ?? this.powerSaveOff,
    );
  }

  @override
  List<Object?> get props => [
    fullDuplex,
    internal,
    intervalMs,
    excludeDevice,
    powerSaveOff,
  ];
}

/// Parámetros de `net.sniff`.
final class NetSniffOptions extends Equatable {
  const NetSniffOptions({
    this.verbose = false,
    this.local = false,
    this.filter = '',
    this.savePcap = false,
    this.lightCapture = true,
  });

  /// Filtros BPF ofrecidos por la UI (sin texto libre).
  static const List<String> filterPresets = [
    'not arp',
    'tcp',
    'udp',
    'tcp port 80 or tcp port 443',
    'udp port 53',
  ];

  /// `net.sniff.verbose`.
  final bool verbose;

  /// `net.sniff.local`.
  final bool local;

  /// `net.sniff.filter`; vacío significa no emitir el comando.
  final String filter;

  /// Guarda la captura en `/var/log/dry_devil/bettercap/capture-<runId>.pcap`.
  final bool savePcap;

  /// Reduce el ruido: sin verbose, sin PCAP implícito y filtro `not arp`.
  final bool lightCapture;

  NetSniffOptions copyWith({
    bool? verbose,
    bool? local,
    String? filter,
    bool? savePcap,
    bool? lightCapture,
  }) {
    return NetSniffOptions(
      verbose: verbose ?? this.verbose,
      local: local ?? this.local,
      filter: filter ?? this.filter,
      savePcap: savePcap ?? this.savePcap,
      lightCapture: lightCapture ?? this.lightCapture,
    );
  }

  @override
  List<Object?> get props => [verbose, local, filter, savePcap, lightCapture];
}

/// Parámetros de `dns.spoof`.
final class DnsSpoofOptions extends Equatable {
  const DnsSpoofOptions({
    this.domains = const ['lab.test'],
    this.addressMode = AddressMode.iface,
    this.all = false,
    this.ttl = 1024,
  });

  /// TTLs permitidos, en segundos.
  static const List<int> ttlPresets = [64, 1024];

  /// Dominios preseleccionados (1..3), en el orden de [DnsDomainPresets].
  final List<String> domains;

  /// Origen de `dns.spoof.address`.
  final AddressMode addressMode;

  /// `dns.spoof.all`.
  final bool all;

  /// `dns.spoof.ttl`.
  final int ttl;

  DnsSpoofOptions copyWith({
    List<String>? domains,
    AddressMode? addressMode,
    bool? all,
    int? ttl,
  }) {
    return DnsSpoofOptions(
      domains: domains ?? this.domains,
      addressMode: addressMode ?? this.addressMode,
      all: all ?? this.all,
      ttl: ttl ?? this.ttl,
    );
  }

  @override
  List<Object?> get props => [domains.join(','), addressMode, all, ttl];
}

/// Parámetros comunes de `http.proxy` y `https.proxy`.
final class ProxyOptions extends Equatable {
  const ProxyOptions({
    this.port = 8080,
    this.redirect = false,
    this.sslstrip = false,
  });

  /// Puertos permitidos para el proxy HTTP.
  static const List<int> httpPorts = [8080, 8082];

  /// Puertos permitidos para el proxy HTTPS.
  static const List<int> httpsPorts = [8083, 8084];

  /// Valores por defecto del proxy HTTP.
  static const ProxyOptions httpDefaults = ProxyOptions();

  /// Valores por defecto del proxy HTTPS.
  static const ProxyOptions httpsDefaults = ProxyOptions(port: 8083);

  /// `http(s).proxy.port`.
  final int port;

  /// `http(s).proxy.redirect`.
  final bool redirect;

  /// `http(s).proxy.sslstrip`.
  final bool sslstrip;

  ProxyOptions copyWith({int? port, bool? redirect, bool? sslstrip}) {
    return ProxyOptions(
      port: port ?? this.port,
      redirect: redirect ?? this.redirect,
      sslstrip: sslstrip ?? this.sslstrip,
    );
  }

  @override
  List<Object?> get props => [port, redirect, sslstrip];
}
