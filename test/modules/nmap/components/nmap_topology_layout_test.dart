import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_topology_layout.dart';

void main() {
  group('NmapTopologyLayout.create', () {
    test('returns an empty layout without hosts', () {
      final layout = NmapTopologyLayout.create(
        size: const Size(200, 100),
        ringIndices: const [],
      );

      expect(layout.positions, isEmpty);
      expect(layout.ringRadii, isEmpty);
      expect(layout.center, const Offset(100, 50));
    });

    test('places a single host above the center', () {
      final layout = NmapTopologyLayout.create(
        size: const Size(200, 100),
        ringIndices: const [0],
      );

      expect(layout.positions, hasLength(1));
      expect(layout.positions.single.dx, closeTo(100, 0.001));
      expect(layout.positions.single.dy, lessThan(50));
      expect(layout.ringRadii, hasLength(1));
    });

    test('uses concentric rings and clamps invalid indices', () {
      final layout = NmapTopologyLayout.create(
        size: const Size(300, 200),
        ringIndices: const [0, 1, 2, 2, -1, 5],
      );

      expect(layout.positions, hasLength(6));
      expect(layout.ringRadii, hasLength(3));
      for (final position in layout.positions) {
        expect(position.dx, inInclusiveRange(0, 300));
        expect(position.dy, inInclusiveRange(0, 200));
      }
    });

    test('keeps positions inside a tiny map', () {
      final layout = NmapTopologyLayout.create(
        size: const Size(10, 10),
        ringIndices: const [0, 1],
      );

      for (final position in layout.positions) {
        expect(position.dx, inInclusiveRange(0, 10));
        expect(position.dy, inInclusiveRange(0, 10));
      }
    });
  });

  group('NmapTopologyLayout.nearestInDirection', () {
    final positions = [
      Offset.zero,
      const Offset(10, 0),
      const Offset(-10, 0),
      const Offset(0, 10),
      const Offset(0, -10),
    ];

    test('finds the nearest aligned host in each direction', () {
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 0,
          direction: const Offset(1, 0),
        ),
        1,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 0,
          direction: const Offset(-1, 0),
        ),
        2,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 0,
          direction: const Offset(0, 1),
        ),
        3,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 0,
          direction: const Offset(0, -1),
        ),
        4,
      );
    });

    test('returns null for invalid or empty inputs', () {
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: -1,
          direction: const Offset(1, 0),
        ),
        isNull,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 99,
          direction: const Offset(1, 0),
        ),
        isNull,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: const [Offset.zero],
          from: 0,
          direction: const Offset(1, 0),
        ),
        isNull,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: positions,
          from: 0,
          direction: Offset.zero,
        ),
        isNull,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: const [Offset.zero, Offset(10, 0)],
          from: 0,
          direction: const Offset(0, -1),
        ),
        isNull,
      );
      expect(
        NmapTopologyLayout.nearestInDirection(
          positions: const [Offset.zero, Offset.zero],
          from: 0,
          direction: const Offset(1, 0),
        ),
        isNull,
      );
    });
  });

  group('NmapTopologyLayout.nearestTo', () {
    test('returns null without hosts', () {
      expect(
        NmapTopologyLayout.nearestTo(positions: const [], point: Offset.zero),
        isNull,
      );
    });

    test('returns the closest host', () {
      expect(
        NmapTopologyLayout.nearestTo(
          positions: const [Offset.zero, Offset(10, 10)],
          point: const Offset(9, 9),
        ),
        1,
      );
    });
  });
}
