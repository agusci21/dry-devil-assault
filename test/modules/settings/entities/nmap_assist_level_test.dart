import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

void main() {
  group('NmapAssistLevel values', () {
    test('exposes the documented values, labels and descriptions', () {
      expect(NmapAssistLevel.off.value, 0);
      expect(NmapAssistLevel.off.label, 'Sin ayuda Nmap');
      expect(
        NmapAssistLevel.off.description,
        'Solo descubrimiento nativo de Bettercap.',
      );

      expect(NmapAssistLevel.pingSweep.value, 1);
      expect(NmapAssistLevel.pingSweep.label, 'Nivel 1 · Ping sweep');
      expect(
        NmapAssistLevel.pingSweep.description,
        'Ping sweep + DNS inverso. Requisito: nmap. Coste: bajo.',
      );

      expect(NmapAssistLevel.deepNames.value, 2);
      expect(NmapAssistLevel.deepNames.label, 'Nivel 2 · NetBIOS/mDNS');
      expect(
        NmapAssistLevel.deepNames.description,
        'NetBIOS/mDNS por host sin nombre. Requisito: nmap. '
        'Coste: alto; máx. 16 hosts.',
      );
    });

    test('defaults to the ping sweep level', () {
      expect(NmapAssistLevel.defaultLevel, NmapAssistLevel.pingSweep);
    });
  });

  group('NmapAssistLevel.fromValue', () {
    test('resolves known values', () {
      expect(NmapAssistLevel.fromValue(0), NmapAssistLevel.off);
      expect(NmapAssistLevel.fromValue(1), NmapAssistLevel.pingSweep);
      expect(NmapAssistLevel.fromValue(2), NmapAssistLevel.deepNames);
    });

    test('falls back to the default for null and out-of-range values', () {
      expect(NmapAssistLevel.fromValue(null), NmapAssistLevel.defaultLevel);
      expect(NmapAssistLevel.fromValue(-1), NmapAssistLevel.defaultLevel);
      expect(NmapAssistLevel.fromValue(99), NmapAssistLevel.defaultLevel);
    });
  });
}
