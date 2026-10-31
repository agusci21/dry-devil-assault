import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_engine.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

BettercapEngine _engine({
  String sessionId = 'session-1',
  String interfaceName = 'eth0',
  String ipv4 = '192.168.1.10',
  String prefix = '24',
  String mac = 'b8:27:eb:12:34:56',
  String? gatewayIpv4 = '192.168.1.1',
  String? gatewayMac = 'aa:bb:cc:dd:ee:ff',
  String version = '2.32.0',
  DateTime? startedAt,
  Stream<BettercapEvent>? events,
  Stream<BettercapEngineNotice>? notices,
  bool passiveRecon = false,
}) {
  return BettercapEngine(
    sessionId: sessionId,
    interfaceName: interfaceName,
    ipv4: ipv4,
    prefix: prefix,
    mac: mac,
    gatewayIpv4: gatewayIpv4,
    gatewayMac: gatewayMac,
    version: version,
    startedAt: startedAt ?? DateTime.utc(2026, 10, 30),
    events: events ?? const Stream<BettercapEvent>.empty(),
    notices: notices ?? const Stream<BettercapEngineNotice>.empty(),
    passiveRecon: passiveRecon,
  );
}

void main() {
  group('BettercapEngine', () {
    test('expone el CIDR de la interfaz', () {
      expect(_engine().cidr, '192.168.1.10/24');
    });

    test('compara solo los campos escalares', () {
      final startedAt = DateTime.utc(2026, 10, 30);
      final first = _engine(
        startedAt: startedAt,
        events: Stream<BettercapEvent>.empty(),
        notices: Stream<BettercapEngineNotice>.empty(),
      );
      final second = _engine(
        startedAt: startedAt,
        events: Stream<BettercapEvent>.empty(),
        notices: Stream<BettercapEngineNotice>.empty(),
      );

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first.props, [
        'session-1',
        'eth0',
        '192.168.1.10',
        '24',
        'b8:27:eb:12:34:56',
        '192.168.1.1',
        'aa:bb:cc:dd:ee:ff',
        '2.32.0',
        startedAt,
        false,
      ]);
    });

    test('detecta cambios en cada campo escalar', () {
      final base = _engine();

      expect(base, isNot(_engine(sessionId: 'otra')));
      expect(base, isNot(_engine(interfaceName: 'wlan0')));
      expect(base, isNot(_engine(ipv4: '10.0.0.5')));
      expect(base, isNot(_engine(prefix: '16')));
      expect(base, isNot(_engine(mac: '00:00:00:00:00:00')));
      expect(base, isNot(_engine(gatewayIpv4: null)));
      expect(base, isNot(_engine(gatewayMac: null)));
      expect(base, isNot(_engine(version: '2.30.0')));
      expect(base, isNot(_engine(startedAt: DateTime.utc(2026))));
      expect(base, isNot(_engine(passiveRecon: true)));
    });

    test('conserva los streams recibidos sin compararlos', () {
      final events = Stream<BettercapEvent>.empty();
      final notices = Stream<BettercapEngineNotice>.empty();
      final engine = _engine(events: events, notices: notices);

      expect(engine.events, same(events));
      expect(engine.notices, same(notices));
      expect(engine.passiveRecon, isFalse);
    });

    test('acepta gateway y modo pasivo', () {
      final engine = _engine(
        gatewayIpv4: null,
        gatewayMac: null,
        passiveRecon: true,
      );

      expect(engine.gatewayIpv4, isNull);
      expect(engine.gatewayMac, isNull);
      expect(engine.passiveRecon, isTrue);
    });
  });
}
