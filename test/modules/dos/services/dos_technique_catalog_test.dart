import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';

const DosTechniqueCatalog _catalog = DosTechniqueCatalog();

const Set<DosToolId> _allDosTools = {
  DosToolId.hping3,
  DosToolId.nping,
  DosToolId.siege,
  DosToolId.slowhttptest,
  DosToolId.yersinia,
  DosToolId.arping,
  DosToolId.macof,
  DosToolId.mdk4,
  DosToolId.aireplayNg,
};

const List<String> _resourceTechniqueIds = [
  'dhcp_starvation',
  'arp_flood',
  'mac_flood',
  'tcp_exhaustion',
];

const List<String> _wirelessTechniqueIds = [
  'deauth_flood',
  'auth_flood',
  'beacon_flood',
];

const DosWirelessInterface _managedWlan = DosWirelessInterface(
  name: 'wlan0',
  type: DosWirelessInterfaceType.managed,
  phy: '0',
);

DosCapabilities _capabilities({
  bool isRoot = true,
  Set<DosToolId> installed = _allDosTools,
  List<String> interfaces = const ['eth0'],
  List<String> monitorInterfaces = const ['wlan0mon'],
  List<DosWirelessInterface> wirelessInterfaces = const [],
  bool iwAvailable = true,
}) {
  return DosCapabilities(
    isRoot: isRoot,
    tools: {
      for (final toolId in installed)
        toolId: DosToolStatus(toolId: toolId, installed: true, version: '1.0'),
    },
    interfaces: interfaces,
    monitorInterfaces: monitorInterfaces,
    wirelessInterfaces: wirelessInterfaces,
    iwAvailable: iwAvailable,
  );
}

DosTechniqueAvailability _availability(
  String techniqueId,
  DosCapabilities capabilities,
) {
  final spec = _catalog.byId(techniqueId);
  expect(spec, isNotNull, reason: techniqueId);
  return _catalog.availability(spec!, capabilities);
}

void main() {
  group('DosTechniqueCatalog families', () {
    test('habilita recurso y wireless sin tocar amplificación', () {
      expect(_catalog.supportsFamily(DosFamily.transport), isTrue);
      expect(_catalog.supportsFamily(DosFamily.application), isTrue);
      expect(_catalog.supportsFamily(DosFamily.resource), isTrue);
      expect(_catalog.supportsFamily(DosFamily.wireless), isTrue);
      expect(_catalog.supportsFamily(DosFamily.amplification), isFalse);
    });

    test('familyAvailability deja recurso y wireless disponibles', () {
      final resource = _catalog.familyAvailability(DosFamily.resource);
      expect(resource.available, isTrue);
      expect(resource.reason, isNull);

      final wireless = _catalog.familyAvailability(DosFamily.wireless);
      expect(wireless.available, isTrue);
      expect(wireless.reason, isNull);

      final amplification = _catalog.familyAvailability(
        DosFamily.amplification,
      );
      expect(amplification.available, isFalse);
      expect(amplification.reason, DosTechniqueCatalog.pendingBackendReason);
    });

    test('las cuatro técnicas de recurso existen en el catálogo', () {
      for (final id in _resourceTechniqueIds) {
        final spec = _catalog.byId(id);
        expect(spec, isNotNull, reason: id);
        expect(spec!.family, DosFamily.resource);
      }
    });
  });

  group('DosTechniqueCatalog availability de recurso', () {
    test('disponible con root, binario e interfaz', () {
      for (final id in _resourceTechniqueIds) {
        final availability = _availability(id, _capabilities());
        expect(availability.available, isTrue, reason: id);
        expect(availability.reason, isNull, reason: id);
      }
    });

    test('sin root la técnica queda bloqueada por privilegios', () {
      for (final id in _resourceTechniqueIds) {
        final availability = _availability(id, _capabilities(isRoot: false));
        expect(availability.available, isFalse, reason: id);
        expect(
          availability.reason,
          'Requiere privilegios de root.',
          reason: id,
        );
      }
    });

    test('sin el binario indica el paquete exacto', () {
      const expected = {
        'dhcp_starvation': 'Falta yersinia (paquete yersinia).',
        'arp_flood': 'Falta arping (paquete iputils-arping).',
        'mac_flood': 'Falta macof (paquete dsniff).',
        'tcp_exhaustion': 'Falta nping (paquete nmap).',
      };
      const toolByTechnique = {
        'dhcp_starvation': DosToolId.yersinia,
        'arp_flood': DosToolId.arping,
        'mac_flood': DosToolId.macof,
        'tcp_exhaustion': DosToolId.nping,
      };

      for (final id in _resourceTechniqueIds) {
        final installed = {..._allDosTools}..remove(toolByTechnique[id]);
        final availability = _availability(
          id,
          _capabilities(installed: installed),
        );
        expect(availability.available, isFalse, reason: id);
        expect(availability.reason, expected[id], reason: id);
      }
    });

    test('sin interfaces bloquea solo las técnicas que la exigen', () {
      for (final id in ['dhcp_starvation', 'arp_flood', 'mac_flood']) {
        final availability = _availability(
          id,
          _capabilities(interfaces: const []),
        );
        expect(availability.available, isFalse, reason: id);
        expect(
          availability.reason,
          'No hay interfaces de red disponibles.',
          reason: id,
        );
      }

      final tcpExhaustion = _availability(
        'tcp_exhaustion',
        _capabilities(interfaces: const []),
      );
      expect(tcpExhaustion.available, isTrue);
      expect(tcpExhaustion.reason, isNull);
    });

    test(
      'el orden de motivos prioriza root, luego binario, luego interfaz',
      () {
        final withoutRoot = _availability(
          'dhcp_starvation',
          _capabilities(
            isRoot: false,
            installed: const {},
            interfaces: const [],
          ),
        );
        expect(withoutRoot.reason, 'Requiere privilegios de root.');

        final withoutBinary = _availability(
          'dhcp_starvation',
          _capabilities(installed: const {}, interfaces: const []),
        );
        expect(withoutBinary.reason, 'Falta yersinia (paquete yersinia).');

        final withoutInterface = _availability(
          'dhcp_starvation',
          _capabilities(interfaces: const []),
        );
        expect(
          withoutInterface.reason,
          'No hay interfaces de red disponibles.',
        );
      },
    );
  });

  group('DosTechniqueCatalog availability wireless', () {
    test('disponible con una interfaz gestionada, sin monitor previo', () {
      for (final id in _wirelessTechniqueIds) {
        final availability = _availability(
          id,
          _capabilities(
            interfaces: const ['eth0', 'wlan0'],
            monitorInterfaces: const [],
            wirelessInterfaces: const [_managedWlan],
          ),
        );
        expect(availability.available, isTrue, reason: id);
        expect(availability.reason, isNull, reason: id);
      }
    });

    test('disponible cuando ya existe una interfaz en modo monitor', () {
      for (final id in _wirelessTechniqueIds) {
        final availability = _availability(
          id,
          _capabilities(monitorInterfaces: const ['wlan0mon']),
        );
        expect(availability.available, isTrue, reason: id);
      }
    });

    test('sin root queda bloqueada por privilegios', () {
      for (final id in _wirelessTechniqueIds) {
        final availability = _availability(id, _capabilities(isRoot: false));
        expect(availability.available, isFalse, reason: id);
        expect(availability.reason, 'Requiere privilegios de root.');
      }
    });

    test('sin el binario indica el paquete exacto', () {
      final withoutAireplay = _capabilities(
        installed: {..._allDosTools}..remove(DosToolId.aireplayNg),
      );
      expect(
        _availability('deauth_flood', withoutAireplay).reason,
        'Falta aireplay-ng (paquete aircrack-ng).',
      );

      final withoutMdk4 = _capabilities(
        installed: {..._allDosTools}..remove(DosToolId.mdk4),
      );
      for (final id in ['auth_flood', 'beacon_flood']) {
        expect(
          _availability(id, withoutMdk4).reason,
          'Falta mdk4 (paquete mdk4).',
          reason: id,
        );
      }
    });

    test('sin interfaz WiFi explica cómo verificarla', () {
      for (final id in _wirelessTechniqueIds) {
        final availability = _availability(
          id,
          _capabilities(
            interfaces: const ['eth0'],
            monitorInterfaces: const [],
            wirelessInterfaces: const [],
          ),
        );
        expect(availability.available, isFalse, reason: id);
        expect(
          availability.reason,
          'No hay interfaz WiFi gestionada ni en modo monitor. '
          'Verificá el adaptador con `iw dev`.',
          reason: id,
        );
      }
    });

    test('sin iw pide instalar iw antes que buscar interfaces', () {
      final availability = _availability(
        'deauth_flood',
        _capabilities(
          interfaces: const ['eth0'],
          monitorInterfaces: const [],
          iwAvailable: false,
        ),
      );
      expect(availability.available, isFalse);
      expect(
        availability.reason,
        'Requiere iw y una interfaz WiFi. Instalá iw (paquete iw) y '
        'verificá el adaptador.',
      );
    });

    test('solo deauth exige BSSID como requisito', () {
      bool requiresBssid(String id) =>
          _catalog.byId(id)!.requires(DosRequirement.bssid);

      expect(requiresBssid('deauth_flood'), isTrue);
      expect(requiresBssid('auth_flood'), isFalse);
      expect(requiresBssid('beacon_flood'), isFalse);
    });
  });
}
