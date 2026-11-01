import 'dart:convert';

import 'bettercap_constants.dart';
import 'bettercap_parameters.dart';
import 'bettercap_plan_draft.dart';
import 'bettercap_technique.dart';

/// Codec puro del último plan para la caja Hive `bettercap_settings`.
///
/// Solo persiste interfaz, duración, técnicas, parámetros y el toggle de
/// exportación. Nunca incluye objetivos ni credenciales. Cualquier valor corrupto o fuera de rango vuelve al default.
abstract final class BettercapDraftCodec {
  /// Versión del documento persistido.
  ///
  /// v2 elimina el corte automático por duración; v3 agrega las opciones ARP
  /// avanzadas (interno, exclusión del dispositivo y power-save Wi-Fi).
  static const int schemaVersion = 3;

  /// Clave del documento dentro de la caja.
  static const String settingsKey = 'config';

  /// Caja Hive de settings.
  static const String boxName = 'bettercap_settings';

  /// Serializa un borrador válido.
  static Map<String, Object?> encode(BettercapPlanDraft draft) {
    return {
      'schema_version': schemaVersion,
      if (draft.interfaceName != null) 'interface_name': draft.interfaceName,
      'duration_minutes': draft.durationMinutes,
      'techniques': [
        for (final technique in BettercapTechnique.ordered(draft.techniques))
          technique.wireName,
      ],
      'arp': {
        'full_duplex': draft.arp.fullDuplex,
        'internal': draft.arp.internal,
        'interval_ms': draft.arp.intervalMs,
        'exclude_device': draft.arp.excludeDevice,
        'power_save_off': draft.arp.powerSaveOff,
      },
      'sniff': {
        'verbose': draft.sniff.verbose,
        'local': draft.sniff.local,
        'filter': draft.sniff.filter,
        'save_pcap': draft.sniff.savePcap,
        'light_capture': draft.sniff.lightCapture,
      },
      'dns': {
        'domains': DnsDomainPresets.ordered(draft.dns.domains),
        'address_mode': draft.dns.addressMode.id,
        'all': draft.dns.all,
        'ttl': draft.dns.ttl,
      },
      'http': {
        'port': draft.http.port,
        'redirect': draft.http.redirect,
        'sslstrip': draft.http.sslstrip,
      },
      'https': {
        'port': draft.https.port,
        'redirect': draft.https.redirect,
        'sslstrip': draft.https.sslstrip,
      },
      'export_events': draft.exportEvents,
    };
  }

  /// Parsea un mapa o una cadena JSON; `null` si está corrupto o la versión es
  /// desconocida.
  static BettercapPlanDraft? decode(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;

    final version = _int(map['schema_version']);
    // Un documento de una versión futura no se interpreta; los v1 se migran
    // conservando técnicas y parámetros, pero sin duración máxima.
    if (version != null && version > schemaVersion) return null;
    final legacy = version == null || version < schemaVersion;
    final legacyDuration = version == null || version < 2;

    final arp = _map(map['arp']);
    final sniff = _map(map['sniff']);
    final dns = _map(map['dns']);
    final http = _map(map['http']);
    final https = _map(map['https']);

    final duration = _int(map['duration_minutes']);
    final interfaceName = _text(map['interface_name']);

    return BettercapPlanDraft(
      interfaceName: interfaceName,
      durationMinutes: legacyDuration
          ? BettercapConstants.defaultPlanMinutes
          : _duration(duration),
      techniques: BettercapTechnique.parseAll(
        map['techniques'] is Iterable ? map['techniques'] as Iterable : null,
      ),
      arp: ArpSpoofOptions(
        fullDuplex: _bool(arp?['full_duplex'], true),
        internal: legacy ? true : _bool(arp?['internal'], true),
        intervalMs: _interval(arp),
        excludeDevice: legacy ? true : _bool(arp?['exclude_device'], true),
        powerSaveOff: legacy ? true : _bool(arp?['power_save_off'], true),
      ),
      sniff: NetSniffOptions(
        verbose: _bool(sniff?['verbose'], false),
        local: _bool(sniff?['local'], false),
        filter: _filter(sniff?['filter']),
        savePcap: _bool(sniff?['save_pcap'], false),
        lightCapture: legacy ? true : _bool(sniff?['light_capture'], true),
      ),
      dns: DnsSpoofOptions(
        domains: _domains(dns?['domains']),
        addressMode:
            AddressMode.fromId(_text(dns?['address_mode'])) ??
            AddressMode.iface,
        all: _bool(dns?['all'], false),
        ttl: _allowedInt(dns?['ttl'], DnsSpoofOptions.ttlPresets, 1024),
      ),
      http: ProxyOptions(
        port: _allowedInt(http?['port'], ProxyOptions.httpPorts, 8080),
        redirect: _bool(http?['redirect'], false),
        sslstrip: _bool(http?['sslstrip'], false),
      ),
      https: ProxyOptions(
        port: _allowedInt(https?['port'], ProxyOptions.httpsPorts, 8083),
        redirect: _bool(https?['redirect'], false),
        sslstrip: _bool(https?['sslstrip'], false),
      ),
      exportEvents: _bool(map['export_events'], false),
    );
  }
}

Map<dynamic, dynamic>? _asMap(Object? raw) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } on FormatException {
      return null;
    }
  }
  return value is Map ? value : null;
}

Map<dynamic, dynamic>? _map(Object? raw) => raw is Map ? raw : null;

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(_text(raw) ?? '');
}

bool _bool(Object? raw, bool fallback) {
  if (raw is bool) return raw;
  if (raw == 'true') return true;
  if (raw == 'false') return false;
  return fallback;
}

int _duration(int? value) {
  if (value == null || value < BettercapConstants.minPlanMinutes) {
    return BettercapConstants.defaultPlanMinutes;
  }
  return value;
}

int _allowedInt(Object? raw, List<int> allowed, int fallback) {
  final value = _int(raw);
  return value != null && allowed.contains(value) ? value : fallback;
}

int? _interval(Map<dynamic, dynamic>? arp) {
  if (arp == null || !arp.containsKey('interval_ms')) return 1000;
  final raw = arp['interval_ms'];
  if (raw == null) return null;
  final value = _int(raw);
  return value != null && ArpSpoofOptions.intervalPresets.contains(value)
      ? value
      : 1000;
}

String _filter(Object? raw) {
  final value = _text(raw) ?? '';
  if (value.isEmpty) return '';
  return NetSniffOptions.filterPresets.contains(value) ? value : '';
}

List<String> _domains(Object? raw) {
  if (raw is! Iterable) return const ['lab.test'];
  final selected = <String>[];
  for (final value in raw) {
    final domain = _text(value);
    if (domain == null || !DnsDomainPresets.isAllowed(domain)) continue;
    if (!selected.contains(domain)) selected.add(domain);
    if (selected.length >= 3) break;
  }
  if (selected.isEmpty) return const ['lab.test'];
  return DnsDomainPresets.ordered(selected);
}
