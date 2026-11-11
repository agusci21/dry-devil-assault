import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';

const _builder = NmapCommandBuilder();

NmapScanConfig _base({
  String targets = '192.168.54.0/24 10.0.0.1',
  String excludeTargets = '192.168.54.10',
  NmapTechnique technique = NmapTechnique.tcpSyn,
  NmapPortPreset portPreset = NmapPortPreset.topPorts,
  String topPorts = '100',
  String customPorts = '',
  String excludePorts = '22,3389',
  bool sequential = true,
  Set<NmapDiscoveryFlag> discoveryFlags = const {NmapDiscoveryFlag.tcpSynPing},
  String discoveryPorts = '80,443',
  String dnsServers = '8.8.8.8,1.1.1.1',
  Set<NmapDetectionFlag> detectionFlags = const {
    NmapDetectionFlag.serviceVersion,
    NmapDetectionFlag.versionAll,
    NmapDetectionFlag.osDetection,
    NmapDetectionFlag.osscanLimit,
    NmapDetectionFlag.osscanGuess,
    NmapDetectionFlag.traceroute,
    NmapDetectionFlag.reason,
    NmapDetectionFlag.openOnly,
  },
  String versionIntensity = '5',
  String maxOsTries = '3',
  Set<NmapScriptCategory> scriptCategories = const {NmapScriptCategory.vuln},
  List<String> customScripts = const ['http-title', ''],
  List<NmapScriptArg> scriptArgs = const [
    NmapScriptArg(key: 'http.useragent', value: 'dry-devil'),
    NmapScriptArg(key: '', value: ''),
  ],
  String scriptTimeout = '30s',
  NmapTiming timing = NmapTiming.aggressive,
  String minRate = '100',
  String maxRate = '200',
  String minParallelism = '2',
  String maxParallelism = '4',
  String minHostgroup = '8',
  String maxHostgroup = '16',
  String hostTimeout = '10m',
  String scanDelay = '5ms',
  String maxRetries = '1',
  String maxRttTimeout = '500ms',
  String initialRttTimeout = '1s',
  String statsEvery = '10s',
  Set<NmapAdvancedFlag> advancedFlags = const {
    NmapAdvancedFlag.ipv6,
    NmapAdvancedFlag.randomizeHosts,
    NmapAdvancedFlag.badsum,
    NmapAdvancedFlag.packetTrace,
    NmapAdvancedFlag.defeatRstRateLimit,
    NmapAdvancedFlag.defeatIcmpRateLimit,
    NmapAdvancedFlag.fragment,
  },
  String mtu = '24',
  String decoys = 'RND:5',
  String spoofMac = '00:11:22:33:44:55',
  String sourceIp = '192.168.1.4',
  String interface = 'eth0',
  String sourcePort = '53',
  String dataLength = '32',
  String ttl = '64',
  NmapSendMode sendMode = NmapSendMode.eth,
  Set<NmapTcpFlag> scanFlags = const {NmapTcpFlag.syn, NmapTcpFlag.ack},
  String proxies = 'http://127.0.0.1:8080',
  NmapVerbosity verbosity = NmapVerbosity.veryVerbose,
  String idleZombie = '',
}) {
  return NmapScanConfig(
    targets: targets,
    excludeTargets: excludeTargets,
    technique: technique,
    idleZombie: idleZombie,
    portPreset: portPreset,
    topPorts: topPorts,
    customPorts: customPorts,
    excludePorts: excludePorts,
    sequential: sequential,
    discoveryFlags: discoveryFlags,
    discoveryPorts: discoveryPorts,
    dnsServers: dnsServers,
    detectionFlags: detectionFlags,
    versionIntensity: versionIntensity,
    maxOsTries: maxOsTries,
    scriptCategories: scriptCategories,
    customScripts: customScripts,
    scriptArgs: scriptArgs,
    scriptTimeout: scriptTimeout,
    timing: timing,
    minRate: minRate,
    maxRate: maxRate,
    minParallelism: minParallelism,
    maxParallelism: maxParallelism,
    minHostgroup: minHostgroup,
    maxHostgroup: maxHostgroup,
    hostTimeout: hostTimeout,
    scanDelay: scanDelay,
    maxRetries: maxRetries,
    maxRttTimeout: maxRttTimeout,
    initialRttTimeout: initialRttTimeout,
    statsEvery: statsEvery,
    advancedFlags: advancedFlags,
    mtu: mtu,
    decoys: decoys,
    spoofMac: spoofMac,
    sourceIp: sourceIp,
    interface: interface,
    sourcePort: sourcePort,
    dataLength: dataLength,
    ttl: ttl,
    sendMode: sendMode,
    scanFlags: scanFlags,
    proxies: proxies,
    verbosity: verbosity,
  );
}

BuildNmapCommandOutput _build(NmapScanConfig config, {bool useSudo = true}) {
  return _builder.build(
    BuildNmapCommandInput(config: config, useSudo: useSudo),
  );
}

NmapScanConfig _ok([NmapScanConfig? config]) => config ?? _base();

void _expectFailure(
  NmapScanConfig config,
  String code, {
  bool useSudo = false,
}) {
  final output = _build(config, useSudo: useSudo);
  expect(output, isA<BuildNmapCommandFailed>());
  final error = (output as BuildNmapCommandFailed).error;
  expect(error, isA<CouldNotExecute>());
  expect(error.code, code);
  expect(error.message, isNotEmpty);
}

void main() {
  group('NmapCommandBuilder success', () {
    test('builds a comprehensive sudo command', () {
      final output = _build(_ok());
      expect(output, isA<BuildNmapCommandSuccess>());
      final command = (output as BuildNmapCommandSuccess).command;

      expect(command.executable, 'sudo');
      expect(command.arguments.take(3), ['-n', 'nmap', '-sS']);
      expect(command.isSudo, isTrue);
      expect(command.targets, ['192.168.54.0/24', '10.0.0.1']);
      expect(command.display, startsWith('sudo -n nmap '));

      final args = command.arguments;
      expect(args, containsAll(['-sS', '--top-ports', '100']));
      expect(args, contains('--exclude-ports'));
      expect(args, contains('22,3389'));
      expect(args, contains('-r'));
      expect(args, contains('--scanflags'));
      expect(args, contains('SYNACK'));
      expect(args, contains('--source-port'));
      expect(args, contains('53'));
      expect(args, contains('-PS80,443'));
      expect(args, contains('--dns-servers'));
      expect(args, contains('8.8.8.8,1.1.1.1'));
      expect(args, contains('-sV'));
      expect(args, contains('-O'));
      expect(args, contains('--version-all'));
      expect(args, contains('--osscan-limit'));
      expect(args, contains('--osscan-guess'));
      expect(args, contains('--traceroute'));
      expect(args, contains('--reason'));
      expect(args, contains('--open'));
      expect(args, contains('--version-intensity'));
      expect(args, contains('5'));
      expect(args, contains('--max-os-tries'));
      expect(args, contains('3'));
      expect(args, contains('--script=vuln,http-title'));
      expect(args, contains('--script-args=http.useragent=dry-devil'));
      expect(args, contains('--script-timeout'));
      expect(args, contains('30s'));
      expect(args, contains('-T4'));
      expect(args, contains('--min-rate'));
      expect(args, contains('100'));
      expect(args, contains('--max-rate'));
      expect(args, contains('200'));
      expect(args, contains('--min-parallelism'));
      expect(args, contains('2'));
      expect(args, contains('--max-parallelism'));
      expect(args, contains('4'));
      expect(args, contains('--min-hostgroup'));
      expect(args, contains('8'));
      expect(args, contains('--max-hostgroup'));
      expect(args, contains('16'));
      expect(args, contains('--host-timeout'));
      expect(args, contains('10m'));
      expect(args, contains('--scan-delay'));
      expect(args, contains('5ms'));
      expect(args, contains('--max-retries'));
      expect(args, contains('1'));
      expect(args, contains('--max-rtt-timeout'));
      expect(args, contains('500ms'));
      expect(args, contains('--initial-rtt-timeout'));
      expect(args, contains('1s'));
      expect(args, contains('--stats-every'));
      expect(args, contains('10s'));
      expect(args, contains('--defeat-rst-ratelimit'));
      expect(args, contains('--defeat-icmp-ratelimit'));
      expect(args, contains('--randomize-hosts'));
      expect(args, contains('--badsum'));
      expect(args, contains('--packet-trace'));
      expect(args, contains('-6'));
      expect(args, contains('--mtu'));
      expect(args, contains('24'));
      expect(args, contains('-D'));
      expect(args, contains('RND:5'));
      expect(args, contains('--spoof-mac'));
      expect(args, contains('00:11:22:33:44:55'));
      expect(args, contains('-S'));
      expect(args, contains('192.168.1.4'));
      expect(args, contains('-e'));
      expect(args, contains('eth0'));
      expect(args, contains('--data-length'));
      expect(args, contains('32'));
      expect(args, contains('--ttl'));
      expect(args, contains('64'));
      expect(args, contains('--send-eth'));
      expect(args, contains('--proxies'));
      expect(args, contains('http://127.0.0.1:8080'));
      expect(args, contains('-vv'));
      expect(args, contains('--exclude'));
      expect(args, contains('192.168.54.10'));
      expect(args, containsAll(['192.168.54.0/24', '10.0.0.1']));
      expect(command.segments, isNotEmpty);
      expect(command.summary, contains('scripts vuln, http-title'));
    });

    test('does not prefix sudo when root', () {
      final output = _build(_ok(), useSudo: false);
      final command = (output as BuildNmapCommandSuccess).command;
      expect(command.executable, 'nmap');
      expect(command.arguments.first, '-sS');
      expect(command.isSudo, isFalse);
    });

    test('default config emits conservative guardrails', () {
      final output = _build(const NmapScanConfig());
      expect(output, isA<BuildNmapCommandSuccess>());
      final command = (output as BuildNmapCommandSuccess).command;

      expect(command.arguments, contains('-v'));
      expect(command.arguments, contains('-T4'));
      expect(command.arguments, containsAllInOrder(['--max-retries', '2']));
      expect(command.arguments, isNot(contains('--stats-every')));
      expect(command.arguments, isNot(contains('--host-timeout')));
    });

    test('uses aggressive only without duplicate detection flags', () {
      final config = _ok(
        _base(
          technique: NmapTechnique.defaultScan,
          portPreset: NmapPortPreset.defaultPorts,
          discoveryFlags: const {},
          detectionFlags: const {NmapDetectionFlag.aggressive},
          scriptCategories: const {},
          customScripts: const [],
          scriptArgs: const [],
          scriptTimeout: '',
          timing: NmapTiming.normal,
          advancedFlags: const {},
          mtu: '',
          decoys: '',
          spoofMac: '',
          sourceIp: '',
          interface: '',
          sourcePort: '',
          dataLength: '',
          ttl: '',
          sendMode: NmapSendMode.auto,
          scanFlags: const {},
          proxies: '',
          verbosity: NmapVerbosity.normal,
          excludeTargets: '',
          excludePorts: '',
          sequential: false,
          discoveryPorts: '',
          dnsServers: '',
          versionIntensity: '7',
          maxOsTries: '',
          minRate: '',
          maxRate: '',
          minParallelism: '',
          maxParallelism: '',
          minHostgroup: '',
          maxHostgroup: '',
          hostTimeout: '',
          scanDelay: '',
          maxRetries: '',
          maxRttTimeout: '',
          initialRttTimeout: '',
          statsEvery: '',
        ),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, contains('-A'));
      expect(command.arguments, isNot(contains('-sV')));
      expect(command.arguments, isNot(contains('-O')));
      expect(command.arguments, isNot(contains('--traceroute')));
      expect(command.arguments, isNot(contains('-T3')));
      expect(command.arguments, isNot(contains('-sS')));
    });

    test('emits version-light and service detection', () {
      final config = _ok(
        _base(
          detectionFlags: const {NmapDetectionFlag.versionLight},
          versionIntensity: '7',
          maxOsTries: '',
        ),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, containsAll(['-sV', '--version-light']));
      expect(command.arguments, isNot(contains('--version-all')));
      expect(command.arguments, isNot(contains('--version-intensity 7')));
    });

    test('noPing wins over other discovery probes', () {
      final config = _ok(
        _base(
          discoveryFlags: const {
            NmapDiscoveryFlag.noPing,
            NmapDiscoveryFlag.tcpSynPing,
            NmapDiscoveryFlag.arpPing,
            NmapDiscoveryFlag.noDns,
          },
        ),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, contains('-Pn'));
      expect(command.arguments, isNot(contains('-PS80,443')));
      expect(command.arguments, isNot(contains('-PR')));
      expect(command.arguments, contains('-n'));
    });

    test('discovery ping without ports emits the bare flag', () {
      final config = _ok(
        _base(
          discoveryFlags: const {NmapDiscoveryFlag.tcpSynPing},
          discoveryPorts: '',
        ),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, contains('-PS'));
      expect(command.arguments, isNot(contains('-PS80,443')));
    });

    test('fragment flag is used when no MTU is set', () {
      final config = _ok(
        _base(advancedFlags: const {NmapAdvancedFlag.fragment}, mtu: ''),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, contains('-f'));
      expect(command.arguments, isNot(contains('--mtu')));
    });

    test('send-ip and verbose output', () {
      final config = _ok(
        _base(sendMode: NmapSendMode.ip, verbosity: NmapVerbosity.verbose),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, contains('--send-ip'));
      expect(command.arguments, contains('-v'));
      expect(command.arguments, isNot(contains('-vv')));
      expect(command.arguments, isNot(contains('--send-eth')));
    });

    test('idle technique emits -sI with the zombie', () {
      final config = _ok(
        _base(technique: NmapTechnique.idle, idleZombie: '192.168.54.50'),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      expect(command.arguments, containsAll(['-sI', '192.168.54.50']));
      expect(command.summary, contains('idle 192.168.54.50'));
    });

    test('port presets and summary variants', () {
      final presets = {
        NmapPortPreset.defaultPorts: 'puertos por defecto',
        NmapPortPreset.fast: 'top 100 puertos',
        NmapPortPreset.all: 'todos los puertos',
        NmapPortPreset.custom: 'puertos 22,80,443',
      };
      for (final entry in presets.entries) {
        final config = _ok(
          _base(
            portPreset: entry.key,
            customPorts: entry.key == NmapPortPreset.custom ? '22,80,443' : '',
          ),
        );
        final command = (_build(config) as BuildNmapCommandSuccess).command;
        expect(command.summary, contains(entry.value));
        if (entry.key == NmapPortPreset.fast) {
          expect(command.arguments, contains('-F'));
        }
        if (entry.key == NmapPortPreset.all) {
          expect(command.arguments, contains('-p-'));
        }
        if (entry.key == NmapPortPreset.custom) {
          expect(command.arguments, containsAll(['-p', '22,80,443']));
        }
      }
    });

    test('all script categories and custom scripts are merged', () {
      final config = _ok(
        _base(
          scriptCategories: NmapScriptCategory.values.toSet(),
          customScripts: const ['http-title', 'smb-os-discovery'],
        ),
      );
      final command = (_build(config) as BuildNmapCommandSuccess).command;
      final scriptArg = command.arguments.firstWhere(
        (arg) => arg.startsWith('--script='),
      );
      for (final category in NmapScriptCategory.values) {
        expect(scriptArg, contains(category.id));
      }
      expect(scriptArg, contains('http-title'));
      expect(scriptArg, contains('smb-os-discovery'));
    });

    test('script args without scripts is rejected', () {
      _expectFailure(
        _base(
          scriptCategories: const {},
          customScripts: const [],
          scriptArgs: const [NmapScriptArg(key: 'k', value: 'v')],
        ),
        'nmap_script_args_without_scripts',
      );
    });
  });

  group('NmapCommandBuilder validation', () {
    test('requires a target', () {
      _expectFailure(
        _base(targets: '', excludeTargets: ''),
        'nmap_target_required',
      );
    });

    test('rejects invalid targets', () {
      _expectFailure(_base(targets: '192.168.1.1;rm'), 'nmap_target_invalid');
    });

    test('requires and validates the idle zombie', () {
      _expectFailure(
        _base(technique: NmapTechnique.idle),
        'nmap_zombie_required',
      );
      _expectFailure(
        _base(technique: NmapTechnique.idle, idleZombie: '-bad'),
        'nmap_zombie_invalid',
      );
    });

    test('validates top ports', () {
      _expectFailure(_base(topPorts: '0'), 'nmap_top_ports_invalid');
    });

    test('validates custom ports', () {
      _expectFailure(
        _base(portPreset: NmapPortPreset.custom, customPorts: 'abc'),
        'nmap_ports_invalid',
      );
      _expectFailure(
        _base(portPreset: NmapPortPreset.custom, customPorts: '80-70'),
        'nmap_ports_invalid',
      );
    });

    test('validates excluded ports', () {
      _expectFailure(_base(excludePorts: 'abc'), 'nmap_exclude_ports_invalid');
    });

    test('validates discovery ports', () {
      _expectFailure(
        _base(discoveryPorts: 'abc'),
        'nmap_discovery_ports_invalid',
      );
    });

    test('validates version intensity', () {
      _expectFailure(
        _base(versionIntensity: '10'),
        'nmap_version_intensity_invalid',
      );
      _expectFailure(
        _base(versionIntensity: 'not-a-number'),
        'nmap_version_intensity_invalid',
      );
    });

    test('validates max OS tries', () {
      _expectFailure(_base(maxOsTries: '0'), 'nmap_os_tries_invalid');
    });

    test('validates numeric fields', () {
      _expectFailure(_base(minRate: 'abc'), 'nmap_numeric_invalid');
    });

    test('validates time fields', () {
      _expectFailure(_base(hostTimeout: 'abc'), 'nmap_time_invalid');
    });

    test('validates source port and TTL', () {
      _expectFailure(_base(sourcePort: '0'), 'nmap_source_port_invalid');
      _expectFailure(_base(ttl: '999'), 'nmap_ttl_invalid');
    });

    test('validates script names and script arguments', () {
      _expectFailure(
        _base(customScripts: const ['bad script']),
        'nmap_script_invalid',
      );
      _expectFailure(
        _base(
          scriptArgs: const [NmapScriptArg(key: 'bad key', value: 'v')],
        ),
        'nmap_script_arg_invalid',
      );
      _expectFailure(
        _base(
          scriptArgs: const [NmapScriptArg(key: 'k', value: 'a,b')],
        ),
        'nmap_script_arg_value_invalid',
      );
    });

    test('validates simple advanced values', () {
      _expectFailure(_base(decoys: 'bad value'), 'nmap_value_invalid');
    });

    test('validates DNS servers and source IP', () {
      _expectFailure(_base(dnsServers: '-bad'), 'nmap_dns_invalid');
      _expectFailure(_base(sourceIp: '-bad'), 'nmap_source_ip_invalid');
    });
  });
}
