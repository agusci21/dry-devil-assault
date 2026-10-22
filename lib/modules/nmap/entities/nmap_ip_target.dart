import 'package:equatable/equatable.dart';

/// IPv4 address with an optional CIDR mask.
///
/// Used by the structured target selector. Parsing is intentionally strict:
/// the selector only accepts `a.b.c.d` or `a.b.c.d/n`, while free-text mode
/// remains available for hostnames, ranges and multiple targets.
final class NmapIpTarget extends Equatable {
  const NmapIpTarget({required this.octets, this.mask});

  final List<int> octets;

  /// CIDR prefix length (`0..32`), or `null` for a single host.
  final int? mask;

  static const NmapIpTarget defaultTarget = NmapIpTarget(
    octets: [192, 168, 54, 0],
    mask: 24,
  );

  /// Typical home/office subnet derived from a local address.
  ///
  /// The first usable IPv4 address is used, preferring private ranges and
  /// ignoring loopback/link-local addresses. Returns `null` when no candidate
  /// is available.
  static NmapIpTarget? localSubnet(Iterable<String> addresses) {
    NmapIpTarget? fallback;
    for (final raw in addresses) {
      final parsed = tryParse(raw.trim());
      if (parsed == null || parsed.mask != null) continue;
      if (parsed.octets[0] == 0 ||
          parsed.octets[0] == 127 ||
          parsed.octets[0] >= 224) {
        continue;
      }
      if (parsed.octets[0] == 169 && parsed.octets[1] == 254) continue;
      final network = parsed.network24;
      if (_isPrivate(parsed.octets)) return network;
      fallback ??= network;
    }
    return fallback;
  }

  /// Same address with the last octet cleared and a `/24` mask.
  NmapIpTarget get network24 {
    return NmapIpTarget(octets: [octets[0], octets[1], octets[2], 0], mask: 24);
  }

  static bool _isPrivate(List<int> octets) {
    if (octets[0] == 10) return true;
    if (octets[0] == 192 && octets[1] == 168) return true;
    if (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) return true;
    return false;
  }

  static final RegExp _pattern = RegExp(
    r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?:/(\d{1,2}))?$',
  );

  /// Parses `a.b.c.d` or `a.b.c.d/n`; returns `null` for anything else.
  static NmapIpTarget? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) return null;

    final octets = [
      for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
    ];
    if (octets.any((octet) => octet < 0 || octet > 255)) return null;

    final maskGroup = match.group(5);
    final mask = maskGroup == null ? null : int.parse(maskGroup);
    if (mask != null && (mask < 0 || mask > 32)) return null;

    return NmapIpTarget(octets: octets, mask: mask);
  }

  String get formatted => '${octets.join('.')}${mask == null ? '' : '/$mask'}';

  /// Moves one octet by [delta], wrapping in the `0..255` range.
  NmapIpTarget stepOctet(int index, int delta) {
    final next = [...octets];
    next[index] = (next[index] + delta) % 256;
    return NmapIpTarget(octets: next, mask: mask);
  }

  NmapIpTarget withMask(int? nextMask) {
    return NmapIpTarget(octets: octets, mask: nextMask);
  }

  @override
  List<Object?> get props => [octets.join('.'), mask];
}
