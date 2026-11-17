import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_start_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

final class _FakeDosService implements IDosService {
  final StreamController<DosSessionEvent> _events =
      StreamController<DosSessionEvent>.broadcast();

  StartDosAttackInput? lastInput;
  int startCalls = 0;
  int stopCalls = 0;
  StartDosAttackOutput? output;

  @override
  Stream<DosSessionEvent> get events => _events.stream;

  @override
  DosSession? get activeSession => null;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    return const CheckDosCapabilitiesSuccess(
      DosCapabilities(isRoot: true, interfaces: ['eth0']),
    );
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    startCalls++;
    lastInput = input;
    return output ??
        StartDosAttackSuccess(
          DosSession(
            id: 'dos-1',
            techniqueId: input.config.techniqueId,
            config: input.config,
            startedAt: DateTime.utc(2026, 1, 1),
          ),
        );
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    stopCalls++;
    return const StopDosAttackSuccess(DosOutcome.cancelled, null);
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    return const Success<List<DosRunRecord>>(<DosRunRecord>[]);
  }
}

ControlOperationContext _context({Map<String, dynamic> arguments = const {}}) {
  return ControlOperationContext(
    arguments: ControlArguments(arguments),
    impactUi: false,
    emitOutput: (stream, data) {},
    emitProgress: (percent, message) {},
  );
}

DosStartOperation _operation(_FakeDosService service) {
  return DosStartOperation(service, const DosTechniqueCatalog());
}

void main() {
  group('DosStartOperation', () {
    test('describes the resource arguments and target as optional', () {
      final operation = _operation(_FakeDosService());
      final arguments = {
        for (final argument in operation.descriptor.arguments)
          argument.name: argument,
      };

      expect(operation.module, 'dos');
      expect(operation.action, 'start');
      expect(
        arguments.keys,
        containsAll(['interface', 'count', 'bssid', 'client']),
      );
      expect(arguments['target']!.required, isFalse);
      expect(arguments['target']!.defaultValue, '');
      expect(arguments['interface']!.type, ControlArgumentType.string);
      expect(arguments['count']!.type, ControlArgumentType.integer);
      expect(arguments['bssid']!.type, ControlArgumentType.mac);
      expect(arguments['client']!.type, ControlArgumentType.mac);
      expect(arguments['count']!.min, 1);
      expect(arguments['count']!.max, 1000000);
    });

    test('starts dhcp_starvation without a target', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'dhcp_starvation',
            'interface': 'eth0',
            'confirmed': true,
          },
        ),
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      expect(service.startCalls, 1);
      final config = service.lastInput!.config;
      expect(config.target, isEmpty);
      expect(config.param('interface'), 'eth0');
      expect(config.param('duration'), 30);
    });

    test('starts mac_flood without a target and count default', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'mac_flood',
            'interface': 'eth0',
            'confirmed': true,
          },
        ),
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      final config = service.lastInput!.config;
      expect(config.target, isEmpty);
      expect(config.param('interface'), 'eth0');
      expect(config.param('count'), 1000);
    });

    test('rejects arp_flood without a target', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'arp_flood',
            'interface': 'eth0',
            'confirmed': true,
          },
        ),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'invalid_argument:target');
      expect(service.startCalls, 0);
    });

    test('starts tcp_exhaustion with target and numeric defaults', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'tcp_exhaustion',
            'target': '10.0.0.5',
            'confirmed': true,
          },
        ),
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      final config = service.lastInput!.config;
      expect(config.target, '10.0.0.5');
      expect(config.param('port'), 80);
      expect(config.param('rate'), 100);
      expect(config.param('count'), 100);
    });

    test('starts deauth_flood with bssid and client MACs', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'deauth_flood',
            'interface': 'wlan0',
            'bssid': 'AA:BB:CC:DD:EE:FF',
            'client': '11:22:33:44:55:66',
            'confirmed': true,
          },
        ),
      );

      expect(result, isA<Success<Map<String, dynamic>>>());
      final config = service.lastInput!.config;
      expect(config.target, isEmpty);
      expect(config.param('bssid'), 'AA:BB:CC:DD:EE:FF');
      expect(config.param('client'), '11:22:33:44:55:66');
    });

    test('rejects invalid or unsupported wireless MACs', () async {
      final zeroBssid = _FakeDosService();
      final zero = await _operation(zeroBssid).execute(
        _context(
          arguments: const {
            'technique': 'deauth_flood',
            'interface': 'wlan0',
            'bssid': '00:00:00:00:00:00',
            'confirmed': true,
          },
        ),
      );
      expect(zero.errorOrNull?.code, 'dos_invalid_bssid');
      expect(zeroBssid.startCalls, 0);

      final zeroClient = _FakeDosService();
      final zeroClientResult = await _operation(zeroClient).execute(
        _context(
          arguments: const {
            'technique': 'deauth_flood',
            'interface': 'wlan0',
            'bssid': 'AA:BB:CC:DD:EE:FF',
            'client': '00:00:00:00:00:00',
            'confirmed': true,
          },
        ),
      );
      expect(zeroClientResult.errorOrNull?.code, 'dos_invalid_client');
      expect(zeroClient.startCalls, 0);

      final invalidBssid = _FakeDosService();
      final invalid = await _operation(invalidBssid).execute(
        _context(
          arguments: const {
            'technique': 'deauth_flood',
            'interface': 'wlan0',
            'bssid': 'not-a-mac',
            'confirmed': true,
          },
        ),
      );
      expect(invalid.errorOrNull?.code, 'dos_invalid_bssid');
      expect(invalidBssid.startCalls, 0);

      final invalidClient = _FakeDosService();
      final client = await _operation(invalidClient).execute(
        _context(
          arguments: const {
            'technique': 'deauth_flood',
            'interface': 'wlan0',
            'bssid': 'AA:BB:CC:DD:EE:FF',
            'client': 'nope',
            'confirmed': true,
          },
        ),
      );
      expect(client.errorOrNull?.code, 'dos_invalid_client');
      expect(invalidClient.startCalls, 0);

      final beacon = _FakeDosService();
      final unsupported = await _operation(beacon).execute(
        _context(
          arguments: const {
            'technique': 'beacon_flood',
            'interface': 'wlan0',
            'bssid': 'AA:BB:CC:DD:EE:FF',
            'confirmed': true,
          },
        ),
      );
      expect(unsupported.errorOrNull?.code, 'invalid_argument:bssid');
      expect(beacon.startCalls, 0);
    });

    test('rejects interface on a technique that does not declare it', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'tcp_exhaustion',
            'target': '10.0.0.5',
            'interface': 'eth0',
            'confirmed': true,
          },
        ),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'invalid_argument:interface');
      expect(service.startCalls, 0);
    });

    test('requires explicit confirmation', () async {
      final service = _FakeDosService();

      final result = await _operation(service).execute(
        _context(
          arguments: const {
            'technique': 'mac_flood',
            'interface': 'eth0',
            'confirmed': false,
          },
        ),
      );

      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'dos_confirmation_required');
      expect(service.startCalls, 0);
    });
  });
}
