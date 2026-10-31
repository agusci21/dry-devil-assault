import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/bettercap_nmap_assist_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Builder que delega en el real y permite forzar fallos por número de llamada.
final class _RecordingCommandBuilder implements INmapCommandBuilder {
  final NmapCommandBuilder _inner = const NmapCommandBuilder();
  final List<BuildNmapCommandInput> inputs = [];
  final Map<int, BuildNmapCommandOutput> failures = {};
  BuildNmapCommandOutput? failure;

  @override
  BuildNmapCommandOutput build(BuildNmapCommandInput input) {
    inputs.add(input);
    return failures[inputs.length] ?? failure ?? _inner.build(input);
  }
}

final class _QueuedNmapService implements INmapService {
  final List<StartNmapScanOutput> _queue = [];
  final List<Completer<StartNmapScanOutput>> _held = [];
  final List<StartNmapScanInput> inputs = [];
  bool holdStarts = false;
  int startCalls = 0;

  void enqueue(StartNmapScanOutput output) => _queue.add(output);

  void releaseHeld(int index, StartNmapScanOutput output) {
    _held[index].complete(output);
  }

  @override
  Future<CheckNmapPrivilegeOutput> checkPrivilege(
    CheckNmapPrivilegeInput input,
  ) async {
    return const CheckNmapPrivilegeSuccess(true);
  }

  @override
  Future<StartNmapScanOutput> start(StartNmapScanInput input) {
    startCalls++;
    inputs.add(input);
    if (holdStarts) {
      final completer = Completer<StartNmapScanOutput>();
      _held.add(completer);
      return completer.future;
    }
    if (_queue.isEmpty) {
      return Future<StartNmapScanOutput>.error(StateError('sin escaneo'));
    }
    return Future.value(_queue.removeAt(0));
  }
}

final class _QueuedReportParser implements INmapReportParser {
  final List<ParseNmapReportOutput> _queue = [];
  final List<String> inputs = [];
  Object? error;

  void enqueue(ParseNmapReportOutput output) => _queue.add(output);

  @override
  ParseNmapReportOutput parse(ParseNmapReportInput input) {
    inputs.add(input.xml);
    if (error != null) throw error!;
    if (_queue.isEmpty) throw StateError('sin informe');
    return _queue.removeAt(0);
  }
}

final class _Harness {
  _Harness() {
    service = BettercapNmapAssistService(
      commandBuilder: builder,
      nmapService: nmap,
      reportParser: parser,
    );
  }

  final _RecordingCommandBuilder builder = _RecordingCommandBuilder();
  final _QueuedNmapService nmap = _QueuedNmapService();
  final _QueuedReportParser parser = _QueuedReportParser();
  late final BettercapNmapAssistService service;
}

NmapSession _session({
  String? xml = '<nmaprun/>',
  Future<int>? exitCode,
  Future<String?>? reportXml,
  void Function()? stop,
}) {
  return NmapSession(
    stdoutLines: const Stream<String>.empty(),
    stderrLines: const Stream<String>.empty(),
    exitCode: exitCode ?? Future<int>.value(0),
    stop: stop ?? () {},
    reportXml: reportXml ?? Future<String?>.value(xml),
  );
}

NmapHost _host({
  required String address,
  String? mac,
  String? vendor,
  String? hostname,
  List<String> hostnames = const [],
  NmapHostStatus status = NmapHostStatus.up,
}) {
  return NmapHost(
    address: address,
    status: status,
    addresses: [
      if (address.isNotEmpty) NmapAddress(address: address, type: 'ipv4'),
      if (mac != null) NmapAddress(address: mac, type: 'mac', vendor: vendor),
    ],
    hostnames: [?hostname, ...hostnames],
  );
}

NmapScanReport _report(List<NmapHost> hosts) => NmapScanReport(hosts: hosts);

ParseNmapReportSuccess _parsed(List<NmapHost> hosts) =>
    ParseNmapReportSuccess(_report(hosts));

Future<void> _settle() => Future<void>.delayed(Duration.zero);

NmapAssistSuggestion _suggestion({
  required String mac,
  String? ipv4,
  String? hostname,
  String? vendor,
}) {
  return NmapAssistSuggestion(
    mac: mac,
    ipv4: ipv4,
    hostname: hostname,
    vendor: vendor,
  );
}

void main() {
  group('BettercapNmapAssistService validación', () {
    test('nivel 0 devuelve vacío sin ejecutar nada', () async {
      final harness = _Harness();

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 0, subnet: '192.168.1.0/24'),
      );

      expect(output, isA<RunNmapAssistSuccess>());
      expect((output as RunNmapAssistSuccess).suggestions, isEmpty);
      expect(harness.builder.inputs, isEmpty);
      expect(harness.nmap.startCalls, 0);
    });

    test('subred vacía devuelve vacío sin ejecutar nada', () async {
      final harness = _Harness();

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 2, subnet: '   '),
      );

      expect(output, isA<RunNmapAssistSuccess>());
      expect((output as RunNmapAssistSuccess).suggestions, isEmpty);
      expect(harness.nmap.startCalls, 0);
    });

    test('rechaza una segunda ejecución mientras hay una sesión', () async {
      final harness = _Harness();
      final exit = Completer<int>();
      harness.nmap.enqueue(
        StartNmapScanSuccess(_session(exitCode: exit.future)),
      );
      harness.parser.enqueue(_parsed(const []));

      final firstRun = harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );
      await _settle();

      final second = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(second, isA<RunNmapAssistFailed>());
      expect((second as RunNmapAssistFailed).error.code, 'nmap_assist_busy');
      expect(harness.nmap.startCalls, 1);

      exit.complete(0);
      expect(await firstRun, isA<RunNmapAssistSuccess>());

      // Al terminar libera la sesión y permite volver a ejecutar.
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));
      expect(
        await harness.service.run(
          const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
        ),
        isA<RunNmapAssistSuccess>(),
      );
      expect(harness.nmap.startCalls, 2);
    });
  });

  group('BettercapNmapAssistService nivel 1', () {
    test('mapea hosts, descarta sin MAC/IP y normaliza la MAC', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.10',
            mac: 'AA:BB:CC:DD:EE:01',
            vendor: 'Acme',
            hostnames: const ['', '  ', 'printer.local'],
          ),
          _host(address: '192.168.1.11', hostnames: const ['sin-mac']),
          _host(address: '192.168.1.12', mac: 'AA:BB:CC:DD:EE:02'),
          _host(address: '   ', mac: 'AA:BB:CC:DD:EE:03'),
          _host(
            address: '192.168.1.13',
            mac: '  AA:BB:CC:DD:EE:04  ',
            vendor: '  ',
          ),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(output, isA<RunNmapAssistSuccess>());
      expect((output as RunNmapAssistSuccess).suggestions, [
        _suggestion(
          mac: 'aa:bb:cc:dd:ee:01',
          ipv4: '192.168.1.10',
          hostname: 'printer.local',
          vendor: 'Acme',
        ),
        _suggestion(mac: 'aa:bb:cc:dd:ee:02', ipv4: '192.168.1.12'),
        _suggestion(mac: 'aa:bb:cc:dd:ee:04', ipv4: '192.168.1.13'),
      ]);
      expect(harness.nmap.startCalls, 1);
      expect(harness.parser.inputs, ['<nmaprun/>']);
    });

    test('deduplica por MAC rellenando huecos', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(address: '192.168.1.20', mac: 'aa:bb:cc:dd:ee:10'),
          _host(
            address: '192.168.1.21',
            mac: 'AA:BB:CC:DD:EE:10',
            hostname: 'nas.local',
            vendor: 'Synology',
          ),
          _host(address: '192.168.1.22', mac: 'aa:bb:cc:dd:ee:10'),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistSuccess).suggestions, [
        _suggestion(
          mac: 'aa:bb:cc:dd:ee:10',
          ipv4: '192.168.1.20',
          hostname: 'nas.local',
          vendor: 'Synology',
        ),
      ]);
    });

    test('usa los hosts visibles cuando ninguno está arriba', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.30',
            mac: 'aa:bb:cc:dd:ee:20',
            status: NmapHostStatus.down,
          ),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistSuccess).suggestions, [
        _suggestion(mac: 'aa:bb:cc:dd:ee:20', ipv4: '192.168.1.30'),
      ]);
    });

    test('un informe vacío devuelve una lista vacía', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistSuccess).suggestions, isEmpty);
    });

    test('configura el builder real: -sn -R sin sudo', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));

      await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: ' 192.168.1.0/24 '),
      );

      final input = harness.builder.inputs.single;
      expect(input.useSudo, isFalse);
      expect(input.config.targets, '192.168.1.0/24');
      expect(input.config.technique, NmapTechnique.pingSweep);
      expect(input.config.discoveryFlags, {NmapDiscoveryFlag.alwaysResolve});
      expect(input.config.maxRetries, '1');
      expect(input.config.hostTimeout, '30s');

      final command = harness.nmap.inputs.single.command;
      expect(command.executable, 'nmap');
      expect(command.isSudo, isFalse);
      expect(command.arguments, contains('-sn'));
      expect(command.arguments, contains('-R'));
      expect(command.arguments, containsAllInOrder(['--host-timeout', '30s']));
      expect(command.arguments, containsAllInOrder(['--max-retries', '1']));
      expect(command.arguments.last, '192.168.1.0/24');
    });

    test('mapea el fallo del builder', () async {
      final harness = _Harness();
      harness.builder.failure = const BuildNmapCommandFailed(
        CouldNotExecute('build_failed'),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(output, isA<RunNmapAssistFailed>());
      expect((output as RunNmapAssistFailed).error.code, 'build_failed');
      expect(harness.nmap.startCalls, 0);
    });

    test('mapea el fallo al iniciar el escaneo', () async {
      final harness = _Harness();
      harness.nmap.enqueue(
        const StartNmapScanFailed(CouldNotExecute('start_failed')),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistFailed).error.code, 'start_failed');
      expect(harness.parser.inputs, isEmpty);
    });

    test('falla si el informe no existe', () async {
      final harness = _Harness();
      harness.nmap.enqueue(
        StartNmapScanSuccess(_session(reportXml: Future<String?>.value(null))),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(
        (output as RunNmapAssistFailed).error.code,
        'nmap_assist_report_missing',
      );
      expect(harness.parser.inputs, isEmpty);
    });

    test('falla si leer el informe lanza una excepción', () async {
      final harness = _Harness();
      harness.nmap.enqueue(
        StartNmapScanSuccess(
          _session(
            reportXml: Future<String?>.delayed(
              Duration.zero,
              () => throw StateError('lectura rota'),
            ),
          ),
        ),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(
        (output as RunNmapAssistFailed).error.code,
        'nmap_assist_scan_failed',
      );
    });

    test('mapea el fallo del parser', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        const ParseNmapReportFailed(CouldNotExecute('parse_failed')),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistFailed).error.code, 'parse_failed');
    });
  });

  group('BettercapNmapAssistService nivel 2', () {
    test('sin IPs sin nombre no lanza un segundo escaneo', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'aa:bb:cc:dd:ee:50',
            hostname: 'router.local',
          ),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 2, subnet: '192.168.1.0/24'),
      );

      expect((output as RunNmapAssistSuccess).suggestions, hasLength(1));
      expect(harness.nmap.startCalls, 1);
      expect(harness.parser.inputs, hasLength(1));
    });

    test('descarta IPs que el primer escaneo ya nombró', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'aa:bb:cc:dd:ee:50',
            hostname: 'router.local',
          ),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.50'],
        ),
      );

      expect((output as RunNmapAssistSuccess).suggestions, hasLength(1));
      expect(harness.nmap.startCalls, 1);
    });

    test('escanea las IPs pendientes y fusiona nombres por MAC', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([_host(address: '192.168.1.50', mac: 'aa:bb:cc:dd:ee:50')]),
      );
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'AA:BB:CC:DD:EE:50',
            hostname: 'nas.local',
            vendor: 'Synology',
          ),
          _host(
            address: '192.168.1.60',
            mac: 'aa:bb:cc:dd:ee:60',
            hostname: 'tv.local',
          ),
        ]),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.50', '192.168.1.60', '192.168.1.50', '   '],
        ),
      );

      expect((output as RunNmapAssistSuccess).suggestions, [
        _suggestion(
          mac: 'aa:bb:cc:dd:ee:50',
          ipv4: '192.168.1.50',
          hostname: 'nas.local',
          vendor: 'Synology',
        ),
        _suggestion(
          mac: 'aa:bb:cc:dd:ee:60',
          ipv4: '192.168.1.60',
          hostname: 'tv.local',
        ),
      ]);
      expect(harness.nmap.startCalls, 2);
      expect(
        harness.builder.inputs[1].config.targets,
        '192.168.1.50 192.168.1.60',
      );
    });

    test('limita el segundo escaneo a 16 IPs', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));

      await harness.service.run(
        RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: [
            for (var octet = 1; octet <= 20; octet++) '192.168.1.$octet',
          ],
        ),
      );

      final targets = harness.builder.inputs[1].config.targets.split(' ');
      expect(targets, hasLength(16));
      expect(targets.first, '192.168.1.1');
      expect(targets.last, '192.168.1.16');
    });

    test('configura el builder real del segundo paso', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));

      await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.50'],
        ),
      );

      final input = harness.builder.inputs[1];
      expect(input.useSudo, isFalse);
      expect(input.config.technique, NmapTechnique.udp);
      expect(input.config.portPreset, NmapPortPreset.custom);
      expect(input.config.customPorts, '137,5353');
      expect(input.config.discoveryFlags, {NmapDiscoveryFlag.noPing});
      expect(input.config.customScripts, ['nbstat', 'dns-service-discovery']);
      expect(input.config.scriptTimeout, '5s');
      expect(input.config.hostTimeout, '15s');
      expect(input.config.maxRetries, '1');

      final command = harness.nmap.inputs[1].command;
      expect(command.executable, 'nmap');
      expect(command.isSudo, isFalse);
      expect(command.arguments, contains('-sU'));
      expect(command.arguments, containsAllInOrder(['-p', '137,5353']));
      expect(command.arguments, contains('-Pn'));
      expect(
        command.arguments,
        contains('--script=nbstat,dns-service-discovery'),
      );
      expect(command.arguments, containsAllInOrder(['--script-timeout', '5s']));
    });

    test('si falla el segundo builder conserva el nivel 1', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'aa:bb:cc:dd:ee:50',
            hostname: 'router.local',
          ),
        ]),
      );
      harness.builder.failures[2] = const BuildNmapCommandFailed(
        CouldNotExecute('second_build_failed'),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.60'],
        ),
      );

      expect((output as RunNmapAssistSuccess).suggestions, hasLength(1));
      expect(harness.nmap.startCalls, 1);
    });

    test('si falla el segundo escaneo conserva el nivel 1', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'aa:bb:cc:dd:ee:50',
            hostname: 'router.local',
          ),
        ]),
      );
      harness.nmap.enqueue(
        const StartNmapScanFailed(CouldNotExecute('second_start_failed')),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.60'],
        ),
      );

      expect((output as RunNmapAssistSuccess).suggestions, [
        _suggestion(
          mac: 'aa:bb:cc:dd:ee:50',
          ipv4: '192.168.1.50',
          hostname: 'router.local',
        ),
      ]);
      expect(harness.nmap.startCalls, 2);
    });

    test('si el segundo informe no existe conserva el nivel 1', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([
          _host(
            address: '192.168.1.50',
            mac: 'aa:bb:cc:dd:ee:50',
            hostname: 'router.local',
          ),
        ]),
      );
      harness.nmap.enqueue(
        StartNmapScanSuccess(_session(reportXml: Future<String?>.value(null))),
      );

      final output = await harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.60'],
        ),
      );

      expect((output as RunNmapAssistSuccess).suggestions, hasLength(1));
      expect(harness.parser.inputs, hasLength(1));
    });
  });

  group('BettercapNmapAssistService cancelación', () {
    test('cancelar detiene la sesión y no lanza', () async {
      final harness = _Harness();
      final exit = Completer<int>();
      var stops = 0;
      harness.nmap.enqueue(
        StartNmapScanSuccess(
          _session(exitCode: exit.future, stop: () => stops++),
        ),
      );

      final run = harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );
      await _settle();

      harness.service.cancel();
      final output = await run;

      expect(output, isA<RunNmapAssistFailed>());
      expect(
        (output as RunNmapAssistFailed).error.code,
        'nmap_assist_cancelled',
      );
      expect(stops, 1);
      expect(harness.parser.inputs, isEmpty);
      exit.complete(-1);
      await _settle();
    });

    test('cancelar mientras arranca el proceso lo detiene al llegar', () async {
      final harness = _Harness();
      harness.nmap.holdStarts = true;
      var stops = 0;

      final run = harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );
      await _settle();
      expect(harness.nmap.startCalls, 1);

      harness.service.cancel();
      harness.nmap.releaseHeld(
        0,
        StartNmapScanSuccess(_session(stop: () => stops++)),
      );

      final output = await run;

      expect(
        (output as RunNmapAssistFailed).error.code,
        'nmap_assist_cancelled',
      );
      expect(stops, 1);
    });

    test('cancelar durante el segundo escaneo devuelve cancelado', () async {
      final harness = _Harness();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(
        _parsed([_host(address: '192.168.1.50', mac: 'aa:bb:cc:dd:ee:50')]),
      );
      final exit = Completer<int>();
      var stops = 0;
      harness.nmap.enqueue(
        StartNmapScanSuccess(
          _session(exitCode: exit.future, stop: () => stops++),
        ),
      );

      final run = harness.service.run(
        const RunNmapAssistInput(
          level: 2,
          subnet: '192.168.1.0/24',
          unnamedIps: ['192.168.1.50'],
        ),
      );
      await _settle();
      await _settle();

      harness.service.cancel();
      final output = await run;

      expect(
        (output as RunNmapAssistFailed).error.code,
        'nmap_assist_cancelled',
      );
      expect(stops, 1);
      expect(harness.nmap.startCalls, 2);
      exit.complete(-1);
      await _settle();
    });

    test('cancelar sin ejecución activa es seguro', () async {
      final harness = _Harness();

      harness.service.cancel();
      harness.nmap.enqueue(StartNmapScanSuccess(_session()));
      harness.parser.enqueue(_parsed(const []));

      final output = await harness.service.run(
        const RunNmapAssistInput(level: 1, subnet: '192.168.1.0/24'),
      );

      expect(output, isA<RunNmapAssistSuccess>());
    });
  });
}
