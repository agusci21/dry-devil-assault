import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';

const _network = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 1,
  pmkidCount: 0,
);

HashcatHashSource _source({
  String? hashPath = '/tmp/a.hc22000',
  List<HandshakeNetwork> networks = const [],
  String? bssid,
  DateTime? captureAt,
  int? channel,
}) {
  return HashcatHashSource(
    id: 'launch',
    label: 'Casa',
    subtitle: 'AA:BB:CC:DD:EE:FF · 2 hashes',
    hashPath: hashPath,
    hashCount: 2,
    ssid: 'Casa',
    networks: networks,
    bssid: bssid,
    captureAt: captureAt,
    channel: channel,
  );
}

void main() {
  test('prioriza el BSSID de las redes capturadas', () {
    expect(
      _source(
        networks: const [_network],
        bssid: '11:22:33:44:55:66',
      ).resolvedBssid,
      'AA:BB:CC:DD:EE:FF',
    );
  });

  test('cae al BSSID del registro cuando no hay redes', () {
    expect(
      _source(bssid: ' 11:22:33:44:55:66 ').resolvedBssid,
      '11:22:33:44:55:66',
    );
    expect(
      _source(
        networks: const [
          HandshakeNetwork(
            bssid: '  ',
            ssid: 'Casa',
            eapolCount: 1,
            pmkidCount: 0,
          ),
        ],
        bssid: '11:22:33:44:55:66',
      ).resolvedBssid,
      '11:22:33:44:55:66',
    );
  });

  test('devuelve null sin BSSID y respeta las props', () {
    final withoutBssid = _source();
    expect(withoutBssid.resolvedBssid, isNull);
    expect(_source(bssid: ' ').resolvedBssid, isNull);

    expect(withoutBssid, equals(_source()));
    expect(withoutBssid, isNot(equals(_source(bssid: '11:22:33:44:55:66'))));
  });

  test('solo está disponible con una ruta de hashes usable', () {
    expect(_source().isAvailable, isTrue);
    expect(_source(hashPath: null).isAvailable, isFalse);
    expect(_source(hashPath: '  ').isAvailable, isFalse);
  });

  test('expone fecha y canal opcionales y los compara por valor', () {
    final capturedAt = DateTime.utc(2026, 1, 1, 10);
    final withMeta = _source(captureAt: capturedAt, channel: 6);

    expect(withMeta.captureAt, capturedAt);
    expect(withMeta.channel, 6);
    expect(withMeta.props, [
      'launch',
      'Casa',
      'AA:BB:CC:DD:EE:FF · 2 hashes',
      '/tmp/a.hc22000',
      2,
      'Casa',
      const <HandshakeNetwork>[],
      null,
      capturedAt,
      6,
    ]);
    expect(withMeta, equals(_source(captureAt: capturedAt, channel: 6)));
    expect(withMeta, isNot(equals(_source(captureAt: capturedAt))));
    expect(withMeta, isNot(equals(_source(channel: 6))));
    expect(_source().captureAt, isNull);
    expect(_source().channel, isNull);
  });
}
