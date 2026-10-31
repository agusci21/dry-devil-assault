import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';

void main() {
  group('BettercapEventFilter', () {
    test('expone etiquetas y ciclo', () {
      expect(BettercapEventFilter.all.label, 'Todos');
      expect(BettercapEventFilter.hosts.label, 'Hosts');
      expect(BettercapEventFilter.traffic.label, 'Tráfico');
      expect(BettercapEventFilter.spoof.label, 'Spoof');
      expect(BettercapEventFilter.system.label, 'Sistema');

      expect(BettercapEventFilter.all.next, BettercapEventFilter.hosts);
      expect(BettercapEventFilter.hosts.next, BettercapEventFilter.traffic);
      expect(BettercapEventFilter.traffic.next, BettercapEventFilter.spoof);
      expect(BettercapEventFilter.spoof.next, BettercapEventFilter.system);
      expect(BettercapEventFilter.system.next, BettercapEventFilter.all);
    });

    test('Todos acepta cualquier tag, incluso desconocido o vacío', () {
      expect(BettercapEventFilter.all.matches('endpoint.new'), isTrue);
      expect(BettercapEventFilter.all.matches('desconocido.tag'), isTrue);
      expect(BettercapEventFilter.all.matches(''), isTrue);
    });

    test('Hosts solo acepta endpoint.*', () {
      expect(BettercapEventFilter.hosts.matches('endpoint.new'), isTrue);
      expect(BettercapEventFilter.hosts.matches('endpoint.lost'), isTrue);
      expect(BettercapEventFilter.hosts.matches('net.sniff.packet'), isFalse);
      expect(BettercapEventFilter.hosts.matches('endpoint'), isFalse);
    });

    test('Tráfico solo acepta net.sniff.*', () {
      expect(BettercapEventFilter.traffic.matches('net.sniff.packet'), isTrue);
      expect(BettercapEventFilter.traffic.matches('net.sniff'), isFalse);
      expect(BettercapEventFilter.traffic.matches('endpoint.new'), isFalse);
    });

    test('Spoof acepta los cuatro prefijos del contrato', () {
      const tags = [
        'arp.spoof.updated',
        'dns.spoof.entry',
        'http.proxy.request',
        'https.proxy.request',
      ];
      for (final tag in tags) {
        expect(BettercapEventFilter.spoof.matches(tag), isTrue, reason: tag);
      }
      expect(BettercapEventFilter.spoof.matches('arp.spoof'), isFalse);
      expect(BettercapEventFilter.spoof.matches('net.sniff.packet'), isFalse);
    });

    test('Sistema acepta sys.log, session.* y mod.*', () {
      expect(BettercapEventFilter.system.matches('sys.log'), isTrue);
      expect(BettercapEventFilter.system.matches('sys.log.extra'), isFalse);
      expect(BettercapEventFilter.system.matches('session.started'), isTrue);
      expect(BettercapEventFilter.system.matches('mod.arp'), isTrue);
      expect(BettercapEventFilter.system.matches('endpoint.new'), isFalse);
    });
  });
}
