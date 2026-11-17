import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';

/// Pure parsing/validation helpers shared by the DoS argv builders.
///
/// All failures use `dos_invalid_<field>` so the UI and remote callers can map
/// them to the offending parameter without parsing messages.
abstract final class DosArgvSupport {
  static const _ipv4Pattern = r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$';
  static const _macPattern = r'^[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}$';
  static const _hostPattern = r'^[A-Za-z0-9](?:[A-Za-z0-9._-]*[A-Za-z0-9])?$';
  static const _interfacePattern = r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,14}$';

  static Failure<List<String>> invalid(String field) {
    return Failure<List<String>>(InvalidOperation('dos_invalid_$field'));
  }

  static bool isIpv4(String value) {
    final match = RegExp(_ipv4Pattern).firstMatch(value.trim());
    if (match == null) return false;
    for (var index = 1; index <= 4; index++) {
      final part = match.group(index)!;
      if (part.length > 1 && part.startsWith('0')) return false;
      final octet = int.parse(part);
      if (octet > 255) return false;
    }
    return true;
  }

  static bool isHost(String value) {
    final text = value.trim();
    if (text.isEmpty || text.length > 253) return false;
    if (isIpv4(text)) return true;
    if (!RegExp(_hostPattern).hasMatch(text)) return false;
    if (text.contains('..')) return false;
    for (final label in text.split('.')) {
      if (label.isEmpty || label.length > 63) return false;
      if (label.startsWith('-') || label.endsWith('-')) return false;
    }
    return true;
  }

  static bool isMac(String value) => RegExp(_macPattern).hasMatch(value.trim());

  /// Strict MAC check for AP/client addresses.
  ///
  /// Rejects the all-zero address even though it has a valid shape:
  /// `00:00:00:00:00:00` is the broadcast/null MAC and is not a usable BSSID
  /// or client. Shared by the local panel, the remote UI and the control API so
  /// every path applies the same rule.
  static bool isUsableMac(String value) {
    final text = value.trim();
    if (!isMac(text)) return false;
    return text.split(':').any((part) => int.parse(part, radix: 16) != 0);
  }

  static bool isInterface(String value) {
    return RegExp(_interfacePattern).hasMatch(value.trim());
  }

  static bool isPort(int? value) =>
      value != null && value >= 1 && value <= 65535;

  static bool inRange(int? value, {required int min, required int max}) {
    return value != null && value >= min && value <= max;
  }

  static bool isPath(String value) {
    if (!value.startsWith('/')) return false;
    if (value.contains('..') || value.contains('?') || value.contains('#')) {
      return false;
    }
    return !RegExp(r'\s').hasMatch(value);
  }

  static bool isUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null) return false;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static int? asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  static String? asString(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static bool asBool(Object? raw, {bool fallback = false}) {
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      return switch (raw.trim().toLowerCase()) {
        'true' || '1' || 'yes' => true,
        'false' || '0' || 'no' => false,
        _ => fallback,
      };
    }
    return fallback;
  }

  /// Reads an integer parameter, applying [fallback] only when it is absent.
  /// An unparsable value returns `null` so the builder can reject it.
  static int? intParam(DosRunConfig config, String name, {int? fallback}) {
    final raw = config.param(name);
    if (raw == null) return fallback;
    return asInt(raw);
  }

  static String? stringParam(
    DosRunConfig config,
    String name, {
    String? fallback,
  }) {
    final raw = config.param(name);
    if (raw == null) return fallback;
    return asString(raw);
  }

  static bool boolParam(
    DosRunConfig config,
    String name, {
    bool fallback = false,
  }) {
    return asBool(config.param(name), fallback: fallback);
  }

  /// Resolves `<scheme>://<target>:<port><path>` for application-layer
  /// techniques.
  ///
  /// The scheme is configurable: `https` when the boolean `tls` parameter is
  /// present and true, `http` otherwise (absent or false). The value is never
  /// shell-interpreted; the builder passes it as a single argv entry.
  ///
  /// Returns the invalid field name instead of throwing; exactly one of [url]
  /// and [invalidField] is non-null.
  static ({String? url, String? invalidField}) httpUrlFromConfig(
    DosRunConfig config,
  ) {
    final host = asString(config.target);
    if (host == null || !isHost(host)) {
      return (url: null, invalidField: 'target');
    }
    final port = intParam(config, 'port', fallback: 80);
    if (!isPort(port)) return (url: null, invalidField: 'port');
    final path = stringParam(config, 'path', fallback: '/');
    if (path == null || !isPath(path)) {
      return (url: null, invalidField: 'path');
    }
    final scheme = boolParam(config, 'tls') ? 'https' : 'http';
    return (url: '$scheme://$host:$port$path', invalidField: null);
  }

  /// hping3 pacing: `-i u<microseconds>` instead of `--flood` when a rate is
  /// configured. Without a positive rate it falls back to `--flood`.
  static List<String> hpingRateArgs(int? rate) {
    if (rate == null || rate <= 0) return const ['--flood'];
    final micros = (1000000 / rate).ceil();
    return ['-i', 'u${micros < 1 ? 1 : micros}'];
  }
}
