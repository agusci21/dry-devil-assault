import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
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

DosCapabilities _capabilities({
  bool isRoot = true,
  Set<DosToolId> installed = _allDosTools,
  List<String> interfaces = const ['eth0'],
  List<String> monitorInterfaces = const ['wlan0mon'],
}) {
  return DosCapabilities(
    isRoot: isRoot,
    tools: {
      for (final toolId in installed)
        toolId: DosToolStatus(toolId: toolId, installed: true, version: '1.0'),
    },
    interfaces: interfaces,
    monitorInterfaces: monitorInterfaces,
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
    test('habilita recurso sin tocar wireless ni amplificación', () {
      expect(_catalog.supportsFamily(DosFamily.transport), isTrue);
      expect(_catalog.supportsFamily(DosFamily.application), isTrue);
      expect(_catalog.supportsFamily(DosFamily.resource), isTrue);
      expect(_catalog.supportsFamily(DosFamily.wireless), isFalse);
      expect(_catalog.supportsFamily(DosFamily.amplification), isFalse);
    });

    test(
      'familyAvailability solo deja recurso disponible entre las nuevas',
      () {
        final resource = _catalog.familyAvailability(DosFamily.resource);
        expect(resource.available, isTrue);
        expect(resource.reason, isNull);

        final wireless = _catalog.familyAvailability(DosFamily.wireless);
        expect(wireless.available, isFalse);
        expect(wireless.reason, DosTechniqueCatalog.pendingBackendReason);

        final amplification = _catalog.familyAvailability(
          DosFamily.amplification,
        );
        expect(amplification.available, isFalse);
        expect(amplification.reason, DosTechniqueCatalog.pendingBackendReason);
      },
    );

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
}
