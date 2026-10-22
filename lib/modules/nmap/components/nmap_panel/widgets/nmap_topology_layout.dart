import 'dart:math' as math;
import 'dart:ui';

/// Geometry for the host topology map.
///
/// Kept free of widgets and Hive so it can be unit tested. Hosts are placed on
/// concentric rings around the scanning device; the ring comes from the
/// traceroute length when available.
final class NmapTopologyLayout {
  const NmapTopologyLayout({
    required this.positions,
    required this.center,
    required this.ringRadii,
  });

  final List<Offset> positions;
  final Offset center;
  final List<double> ringRadii;

  static NmapTopologyLayout create({
    required Size size,
    required List<int> ringIndices,
  }) {
    final center = Offset(size.width / 2, size.height / 2);
    if (ringIndices.isEmpty) {
      return NmapTopologyLayout(
        positions: const [],
        center: center,
        ringRadii: const [],
      );
    }

    final maxRadius = math.max(
      1.0,
      (math.min(size.width, size.height) / 2) - 18,
    );
    final rings = [for (final ring in ringIndices) ring.clamp(0, 2).toInt()];
    final used = rings.toSet().toList()..sort();
    final radiusByRing = <int, double>{};
    for (var index = 0; index < used.length; index++) {
      final fraction = used.length == 1
          ? 1.0
          : 0.45 + (0.55 * index / (used.length - 1));
      radiusByRing[used[index]] = maxRadius * fraction;
    }

    final groups = {for (final ring in used) ring: <int>[]};
    for (var index = 0; index < rings.length; index++) {
      groups[rings[index]]!.add(index);
    }

    final positions = List<Offset>.filled(rings.length, center);
    for (final ring in used) {
      final members = groups[ring]!;
      final radius = radiusByRing[ring]!;
      for (var index = 0; index < members.length; index++) {
        final angle = -math.pi / 2 + (2 * math.pi * index / members.length);
        positions[members[index]] =
            center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      }
    }

    return NmapTopologyLayout(
      positions: positions,
      center: center,
      ringRadii: [for (final ring in used) radiusByRing[ring]!],
    );
  }

  /// Index of the closest host in [direction] from [from], or `null`.
  static int? nearestInDirection({
    required List<Offset> positions,
    required int from,
    required Offset direction,
  }) {
    if (from < 0 || from >= positions.length || positions.length < 2) {
      return null;
    }
    final directionLength = direction.distance;
    if (directionLength == 0) return null;
    final unit = direction / directionLength;
    final origin = positions[from];
    int? best;
    var bestScore = double.negativeInfinity;

    for (var index = 0; index < positions.length; index++) {
      if (index == from) continue;
      final delta = positions[index] - origin;
      final distance = delta.distance;
      if (distance < 0.001) continue;
      final alignment = (delta.dx * unit.dx + delta.dy * unit.dy) / distance;
      if (alignment <= 0.2) continue;
      final score = (alignment * 1000) - distance;
      if (score > bestScore) {
        bestScore = score;
        best = index;
      }
    }
    return best;
  }

  /// Index of the host closest to [point], or `null` when there are no hosts.
  static int? nearestTo({
    required List<Offset> positions,
    required Offset point,
  }) {
    if (positions.isEmpty) return null;
    int? best;
    var bestDistance = double.infinity;
    for (var index = 0; index < positions.length; index++) {
      final distance = (positions[index] - point).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = index;
      }
    }
    return best;
  }
}
