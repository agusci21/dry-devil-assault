import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_capabilities_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

final class _FakeDosService implements IDosService {
  _FakeDosService(this.capabilities);

  final DosCapabilities capabilities;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    return CheckDosCapabilitiesSuccess(capabilities);
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    throw UnimplementedError();
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    throw UnimplementedError();
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    return const Success<List<DosRunRecord>>(<DosRunRecord>[]);
  }

  @override
  Stream<DosSessionEvent> get events => const Stream<DosSessionEvent>.empty();

  @override
  DosSession? get activeSession => null;
}

DosCapabilities _capabilities() {
  return DosCapabilities(
    isRoot: true,
    tools: const {
      DosToolId.yersinia: DosToolStatus(
        toolId: DosToolId.yersinia,
        installed: true,
        version: '0.7.3',
      ),
      DosToolId.arping: DosToolStatus(
        toolId: DosToolId.arping,
        installed: true,
        version: '2.22',
      ),
      DosToolId.macof: DosToolStatus(
        toolId: DosToolId.macof,
        installed: true,
        version: '2.4',
      ),
      DosToolId.nping: DosToolStatus(
        toolId: DosToolId.nping,
        installed: true,
        version: '0.7.9',
      ),
    },
    interfaces: const ['eth0'],
    monitorInterfaces: const ['wlan0mon'],
    wirelessInterfaces: const [
      DosWirelessInterface(
        name: 'wlan0',
        type: DosWirelessInterfaceType.managed,
        phy: 'phy0',
        channel: 6,
        frequencyMhz: 2437,
      ),
      DosWirelessInterface(
        name: 'wlan0mon',
        type: DosWirelessInterfaceType.monitor,
        phy: 'phy0',
      ),
    ],
  );
}

ControlOperationContext _context() {
  return ControlOperationContext(
    arguments: const ControlArguments({}),
    impactUi: false,
    emitOutput: (stream, data) {},
    emitProgress: (percent, message) {},
  );
}

Map<String, dynamic> _technique(Map<String, dynamic> result, String id) {
  final techniques = result['techniques'] as List<dynamic>;
  return techniques.cast<Map<String, dynamic>>().firstWhere(
    (technique) => technique['id'] == id,
  );
}

void main() {
  group('DosCapabilitiesOperation', () {
    test('expone tools, interfaces y requiresTarget de las técnicas', () async {
      final operation = DosCapabilitiesOperation(
        _FakeDosService(_capabilities()),
        const DosTechniqueCatalog(),
      );

      final result = await operation.execute(_context());

      expect(result, isA<Success<Map<String, dynamic>>>());
      final json = (result as Success<Map<String, dynamic>>).value;

      final tools = json['tools'] as Map<String, dynamic>;
      expect(tools, contains('yersinia'));
      expect(tools, contains('arping'));
      expect(tools, contains('macof'));
      expect(tools, contains('nping'));
      expect(json['interfaces'], const ['eth0']);
      expect(json['monitorInterfaces'], const ['wlan0mon']);
      expect(json['wirelessInterfaces'], const [
        {
          'name': 'wlan0',
          'type': 'managed',
          'phy': 'phy0',
          'channel': 6,
          'frequencyMhz': 2437,
        },
        {'name': 'wlan0mon', 'type': 'monitor', 'phy': 'phy0'},
      ]);
      expect(json['monitorableInterfaces'], const ['wlan0']);
      expect(json['wirelessInterfaceOptions'], const ['wlan0', 'wlan0mon']);
      expect(json['iwAvailable'], isTrue);
      expect(json['wirelessUnavailableReason'], isNull);
      expect(json['techniques'], isA<List<dynamic>>());
    });

    test('sin interfaz WiFi expone iwAvailable y el motivo', () async {
      final operation = DosCapabilitiesOperation(
        _FakeDosService(
          const DosCapabilities(isRoot: true, interfaces: ['eth0']),
        ),
        const DosTechniqueCatalog(),
      );

      final result = await operation.execute(_context());
      final json = (result as Success<Map<String, dynamic>>).value;

      expect(json['wirelessInterfaces'], isEmpty);
      expect(json['monitorableInterfaces'], isEmpty);
      expect(json['wirelessInterfaceOptions'], isEmpty);
      expect(json['iwAvailable'], isTrue);
      expect(
        json['wirelessUnavailableReason'],
        contains('No hay interfaz WiFi'),
      );
    });

    test(
      'las técnicas resource declaran requiresTarget correctamente',
      () async {
        final operation = DosCapabilitiesOperation(
          _FakeDosService(_capabilities()),
          const DosTechniqueCatalog(),
        );

        final result = await operation.execute(_context());
        final json = (result as Success<Map<String, dynamic>>).value;

        const expected = <String, bool>{
          'dhcp_starvation': false,
          'arp_flood': true,
          'mac_flood': false,
          'tcp_exhaustion': true,
        };
        for (final entry in expected.entries) {
          final technique = _technique(json, entry.key);
          expect(technique['requiresTarget'], entry.value, reason: entry.key);
        }
      },
    );
  });
}
