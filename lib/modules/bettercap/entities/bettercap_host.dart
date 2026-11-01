import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'bettercap_constants.dart';

/// Un host descubierto por Bettercap (`endpoint.new` / `/api/session/lan`).
///
/// El parseo es tolerante: campos faltantes o nulos no rompen y `meta` queda
/// acotada a [BettercapConstants.maxMeta] entradas. La MAC es la clave del
/// host; un objeto sin MAC no se considera un host válido.
final class BettercapHost extends Equatable {
  const BettercapHost({
    required this.mac,
    this.ipv4,
    this.ipv6,
    this.hostname,
    this.alias,
    this.vendor,
    this.firstSeen,
    this.lastSeen,
    this.meta = const {},
  });

  final String mac;
  final String? ipv4;
  final String? ipv6;
  final String? hostname;
  final String? alias;
  final String? vendor;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  /// Metadatos libres del endpoint, como máximo 8 entradas.
  final Map<String, String> meta;

  /// IPv4 accionable para un plan: válida y sin espacios, o `null`.
  ///
  /// La ayuda Nmap puede devolver direcciones IPv6 en el campo de dirección;
  /// esas entradas no deben ofrecerse como objetivo.
  String? get actionableIpv4 {
    final value = ipv4?.trim();
    return isValidIpv4(value) ? value : null;
  }

  /// Valida una IPv4 de cuatro octetos sin depender de `dart:io`.
  static bool isValidIpv4(String? value) {
    if (value == null) return false;
    final match = _ipv4Pattern.firstMatch(value.trim());
    if (match == null) return false;
    for (var index = 1; index <= 4; index++) {
      if (int.parse(match.group(index)!) > 255) return false;
    }
    return true;
  }

  /// Nombre legible: hostname, alias, IPv4 o MAC, por ese orden.
  String get displayName {
    final name = hostname?.trim();
    if (name != null && name.isNotEmpty) return name;
    final alternative = alias?.trim();
    if (alternative != null && alternative.isNotEmpty) return alternative;
    return ipv4 ?? mac;
  }

  /// Parsea un mapa o una cadena JSON con los campos de un host.
  ///
  /// Acepta `first_seen`/`firstSeen` y `last_seen`/`lastSeen`. Devuelve `null`
  /// cuando el valor no es un objeto o no trae una MAC utilizable.
  static BettercapHost? fromJson(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;
    final mac = _text(map['mac']);
    if (mac == null) return null;

    return BettercapHost(
      mac: mac.toLowerCase(),
      ipv4: _text(map['ipv4']),
      ipv6: _text(map['ipv6']),
      hostname: _text(map['hostname']),
      alias: _text(map['alias']),
      vendor: _text(map['vendor']),
      firstSeen: _date(map['first_seen'] ?? map['firstSeen']),
      lastSeen: _date(map['last_seen'] ?? map['lastSeen']),
      meta: _meta(map['meta']),
    );
  }

  /// Serializa el host omitiendo los campos nulos.
  Map<String, dynamic> toJson() {
    return {
      'mac': mac,
      if (ipv4 != null) 'ipv4': ipv4,
      if (ipv6 != null) 'ipv6': ipv6,
      if (hostname != null) 'hostname': hostname,
      if (alias != null) 'alias': alias,
      if (vendor != null) 'vendor': vendor,
      if (firstSeen != null) 'first_seen': firstSeen!.toUtc().toIso8601String(),
      if (lastSeen != null) 'last_seen': lastSeen!.toUtc().toIso8601String(),
      'meta': meta,
    };
  }

  /// Orden estable de la lista de hosts.
  ///
  /// IPv4 numérica ascendente, los hosts sin IPv4 al final y, a igualdad de
  /// IPv4, desempate por MAC ascendente.
  static int compare(BettercapHost a, BettercapHost b) {
    final left = _ipv4Octets(a.ipv4);
    final right = _ipv4Octets(b.ipv4);

    if (left != null && right != null) {
      for (var index = 0; index < 4; index++) {
        final result = left[index].compareTo(right[index]);
        if (result != 0) return result;
      }
    } else if (left != null) {
      return -1;
    } else if (right != null) {
      return 1;
    }

    return a.mac.compareTo(b.mac);
  }

  /// Copia ordenada de [hosts] según [compare].
  static List<BettercapHost> sorted(Iterable<BettercapHost> hosts) {
    return hosts.toList(growable: false)..sort(compare);
  }

  @override
  List<Object?> get props => [
    mac,
    ipv4,
    ipv6,
    hostname,
    alias,
    vendor,
    firstSeen,
    lastSeen,
    meta,
  ];
}

/// Objetivo congelado en el snapshot de una ejecución.
///
/// Se guarda junto al host para que el historial no dependa de la lista viva de
/// hosts del motor.
final class BettercapRunTarget extends Equatable {
  const BettercapRunTarget({
    required this.mac,
    required this.ipv4,
    required this.hostname,
  });

  final String mac;
  final String ipv4;
  final String hostname;

  /// Snapshot de [host]. Un host sin IPv4 o hostname deja esos campos vacíos.
  factory BettercapRunTarget.fromHost(BettercapHost host) {
    return BettercapRunTarget(
      mac: host.mac,
      ipv4: host.ipv4 ?? '',
      hostname: host.hostname ?? '',
    );
  }

  static BettercapRunTarget? fromJson(Object? raw) {
    final map = _asMap(raw);
    if (map == null) return null;
    final mac = _text(map['mac']);
    final ipv4 = _text(map['ipv4']);
    if (mac == null || ipv4 == null) return null;

    return BettercapRunTarget(
      mac: mac.toLowerCase(),
      ipv4: ipv4,
      hostname: _text(map['hostname']) ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'mac': mac, 'ipv4': ipv4, 'hostname': hostname};
  }

  @override
  List<Object?> get props => [mac, ipv4, hostname];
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

String? _text(Object? raw) {
  final value = raw?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

DateTime? _date(Object? raw) {
  if (raw is DateTime) return raw;
  final value = _text(raw);
  return value == null ? null : DateTime.tryParse(value);
}

Map<String, String> _meta(Object? raw) {
  if (raw is! Map) return const {};

  final result = <String, String>{};
  for (final entry in raw.entries) {
    if (result.length >= BettercapConstants.maxMeta) break;
    final key = _text(entry.key);
    if (key == null) continue;
    result[key] = _text(entry.value) ?? '';
  }
  return Map.unmodifiable(result);
}

final RegExp _ipv4Pattern = RegExp(
  r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
);

List<int>? _ipv4Octets(String? value) {
  if (value == null) return null;
  final match = _ipv4Pattern.firstMatch(value.trim());
  if (match == null) return null;

  final octets = [
    for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
  ];
  if (octets.any((octet) => octet > 255)) return null;
  return octets;
}
