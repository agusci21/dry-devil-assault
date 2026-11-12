import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';

void main() {
  group('resolveBandForAdapter', () {
    test('narrows auto to the bands the adapter really supports', () {
      expect(
        resolveBandForAdapter(HandshakeBand.auto, {1}),
        HandshakeBand.only24,
      );
      expect(
        resolveBandForAdapter(HandshakeBand.auto, {2}),
        HandshakeBand.only5,
      );
      expect(
        resolveBandForAdapter(HandshakeBand.auto, {1, 2}),
        HandshakeBand.auto,
      );
    });

    test('keeps auto when capabilities are unknown', () {
      expect(resolveBandForAdapter(HandshakeBand.auto, {}), HandshakeBand.auto);
      expect(
        resolveBandForAdapter(HandshakeBand.auto, {3}),
        HandshakeBand.auto,
      );
    });

    test('returns explicit requests untouched', () {
      expect(
        resolveBandForAdapter(HandshakeBand.only24, {2}),
        HandshakeBand.only24,
      );
      expect(
        resolveBandForAdapter(HandshakeBand.only5, {1}),
        HandshakeBand.only5,
      );
      expect(
        resolveBandForAdapter(HandshakeBand.only5, {}),
        HandshakeBand.only5,
      );
    });
  });
}
