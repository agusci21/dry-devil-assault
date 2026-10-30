import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';

const _network = HandshakeNetwork(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  eapolCount: 1,
  pmkidCount: 1,
);

HashcatLaunchData makeData({
  String targetLabel = 'MiRed',
  String? hashPath = '/tmp/capture.hc22000',
  int hashCount = 2,
  List<HandshakeNetwork> networks = const [_network],
  bool autoStopped = false,
  DateTime? captureAt,
}) => HashcatLaunchData(
  targetLabel: targetLabel,
  hashPath: hashPath,
  hashCount: hashCount,
  networks: networks,
  autoStopped: autoStopped,
  captureAt: captureAt,
);

void main() {
  test('exposes the capture context', () {
    final data = makeData(autoStopped: true);

    expect(data.targetLabel, 'MiRed');
    expect(data.hashPath, '/tmp/capture.hc22000');
    expect(data.hashCount, 2);
    expect(data.networks, const [_network]);
    expect(data.autoStopped, isTrue);
    expect(data.hasHashes, isTrue);
  });

  test('supports an empty capture context', () {
    final data = makeData(
      targetLabel: 'Todas las redes',
      hashPath: null,
      hashCount: 0,
      networks: const [],
    );

    expect(data.networks, isEmpty);
    expect(data.hashCount, 0);
    expect(data.autoStopped, isFalse);
    expect(data.hasHashes, isFalse);
  });

  test('requires both hashes and a path to report hasHashes', () {
    expect(makeData(hashCount: 0).hasHashes, isFalse);
    expect(makeData(hashPath: null).hasHashes, isFalse);
  });

  test('compares by value', () {
    final data = makeData();
    final same = makeData();

    expect(data, same);
    expect(data.hashCode, same.hashCode);
    expect(data.props, [
      'MiRed',
      '/tmp/capture.hc22000',
      2,
      const [_network],
      false,
      null,
    ]);
    expect(data, isNot(makeData(targetLabel: 'Otra')));
    expect(data, isNot(makeData(hashPath: null)));
    expect(data, isNot(makeData(hashCount: 3)));
    expect(data, isNot(makeData(networks: const [])));
    expect(data, isNot(makeData(autoStopped: true)));
    expect(data, isNot(makeData(captureAt: DateTime.utc(2026, 1, 1))));
  });

  test('exposes the optional capture date', () {
    final capturedAt = DateTime.utc(2026, 1, 1, 10);
    final data = makeData(captureAt: capturedAt);

    expect(data.captureAt, capturedAt);
    expect(data, equals(makeData(captureAt: capturedAt)));
    expect(makeData().captureAt, isNull);
  });
}
