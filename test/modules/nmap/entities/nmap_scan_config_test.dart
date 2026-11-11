import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

void main() {
  group('NmapScanConfig', () {
    test('has sensible defaults', () {
      const config = NmapScanConfig();
      expect(config.targets, '192.168.54.0/24');
      expect(config.technique, NmapTechnique.defaultScan);
      expect(config.portPreset, NmapPortPreset.defaultPorts);
      expect(config.timing, NmapTiming.aggressive);
      expect(config.maxRetries, '2');
      expect(config.hostTimeout, isEmpty);
      expect(config.inactivityTimeout, const Duration(minutes: 2));
      expect(config.sendMode, NmapSendMode.auto);
      expect(config.verbosity, NmapVerbosity.verbose);
      expect(config.discoveryFlags, isEmpty);
      expect(config.detectionFlags, isEmpty);
      expect(config.scriptCategories, isEmpty);
      expect(config.customScripts, isEmpty);
      expect(config.scriptArgs, isEmpty);
      expect(config.advancedFlags, isEmpty);
      expect(config.scanFlags, isEmpty);
    });

    test('copyWith replaces every field', () {
      const base = NmapScanConfig();
      final copy = base.copyWith(
        targets: '192.168.1.1',
        excludeTargets: '192.168.1.2',
        technique: NmapTechnique.tcpSyn,
        idleZombie: '192.168.1.3',
        portPreset: NmapPortPreset.custom,
        topPorts: '50',
        customPorts: '22,80',
        excludePorts: '443',
        sequential: true,
        discoveryFlags: {NmapDiscoveryFlag.noDns},
        discoveryPorts: '443',
        dnsServers: '8.8.8.8',
        detectionFlags: {NmapDetectionFlag.serviceVersion},
        versionIntensity: '9',
        maxOsTries: '4',
        scriptCategories: {NmapScriptCategory.vuln},
        customScripts: ['http-title'],
        scriptArgs: [const NmapScriptArg(key: 'k', value: 'v')],
        scriptTimeout: '30s',
        timing: NmapTiming.aggressive,
        minRate: '100',
        maxRate: '200',
        minParallelism: '2',
        maxParallelism: '4',
        minHostgroup: '8',
        maxHostgroup: '16',
        hostTimeout: '10m',
        scanDelay: '5ms',
        maxRetries: '1',
        maxRttTimeout: '500ms',
        initialRttTimeout: '1s',
        statsEvery: '10s',
        advancedFlags: {NmapAdvancedFlag.ipv6},
        mtu: '24',
        decoys: 'RND:5',
        spoofMac: '00:11:22:33:44:55',
        sourceIp: '192.168.1.4',
        interface: 'eth0',
        sourcePort: '53',
        dataLength: '32',
        ttl: '64',
        sendMode: NmapSendMode.eth,
        scanFlags: {NmapTcpFlag.syn, NmapTcpFlag.ack},
        proxies: 'http://127.0.0.1:8080',
        verbosity: NmapVerbosity.veryVerbose,
        inactivityTimeout: const Duration(minutes: 3),
      );

      expect(copy.targets, '192.168.1.1');
      expect(copy.excludeTargets, '192.168.1.2');
      expect(copy.technique, NmapTechnique.tcpSyn);
      expect(copy.idleZombie, '192.168.1.3');
      expect(copy.portPreset, NmapPortPreset.custom);
      expect(copy.topPorts, '50');
      expect(copy.customPorts, '22,80');
      expect(copy.excludePorts, '443');
      expect(copy.sequential, isTrue);
      expect(copy.discoveryFlags, {NmapDiscoveryFlag.noDns});
      expect(copy.discoveryPorts, '443');
      expect(copy.dnsServers, '8.8.8.8');
      expect(copy.detectionFlags, {NmapDetectionFlag.serviceVersion});
      expect(copy.versionIntensity, '9');
      expect(copy.maxOsTries, '4');
      expect(copy.scriptCategories, {NmapScriptCategory.vuln});
      expect(copy.customScripts, ['http-title']);
      expect(copy.scriptArgs, [const NmapScriptArg(key: 'k', value: 'v')]);
      expect(copy.scriptTimeout, '30s');
      expect(copy.timing, NmapTiming.aggressive);
      expect(copy.minRate, '100');
      expect(copy.maxRate, '200');
      expect(copy.minParallelism, '2');
      expect(copy.maxParallelism, '4');
      expect(copy.minHostgroup, '8');
      expect(copy.maxHostgroup, '16');
      expect(copy.hostTimeout, '10m');
      expect(copy.scanDelay, '5ms');
      expect(copy.maxRetries, '1');
      expect(copy.maxRttTimeout, '500ms');
      expect(copy.initialRttTimeout, '1s');
      expect(copy.statsEvery, '10s');
      expect(copy.advancedFlags, {NmapAdvancedFlag.ipv6});
      expect(copy.mtu, '24');
      expect(copy.decoys, 'RND:5');
      expect(copy.spoofMac, '00:11:22:33:44:55');
      expect(copy.sourceIp, '192.168.1.4');
      expect(copy.interface, 'eth0');
      expect(copy.sourcePort, '53');
      expect(copy.dataLength, '32');
      expect(copy.ttl, '64');
      expect(copy.sendMode, NmapSendMode.eth);
      expect(copy.scanFlags, {NmapTcpFlag.syn, NmapTcpFlag.ack});
      expect(copy.proxies, 'http://127.0.0.1:8080');
      expect(copy.verbosity, NmapVerbosity.veryVerbose);
      expect(copy.inactivityTimeout, const Duration(minutes: 3));
    });

    test('copyWith preserves the inactivity timeout when omitted', () {
      const base = NmapScanConfig(inactivityTimeout: Duration(minutes: 4));
      expect(base.copyWith().inactivityTimeout, const Duration(minutes: 4));
    });

    test('is value-equal even when sets have a different insertion order', () {
      const a = NmapScanConfig(
        targets: 'x',
        discoveryFlags: {
          NmapDiscoveryFlag.noDns,
          NmapDiscoveryFlag.alwaysResolve,
        },
        detectionFlags: {
          NmapDetectionFlag.serviceVersion,
          NmapDetectionFlag.osDetection,
        },
        scriptCategories: {NmapScriptCategory.vuln, NmapScriptCategory.safe},
        advancedFlags: {NmapAdvancedFlag.ipv6, NmapAdvancedFlag.badsum},
        scanFlags: {NmapTcpFlag.syn, NmapTcpFlag.ack},
      );
      const b = NmapScanConfig(
        targets: 'x',
        discoveryFlags: {
          NmapDiscoveryFlag.alwaysResolve,
          NmapDiscoveryFlag.noDns,
        },
        detectionFlags: {
          NmapDetectionFlag.osDetection,
          NmapDetectionFlag.serviceVersion,
        },
        scriptCategories: {NmapScriptCategory.safe, NmapScriptCategory.vuln},
        advancedFlags: {NmapAdvancedFlag.badsum, NmapAdvancedFlag.ipv6},
        scanFlags: {NmapTcpFlag.ack, NmapTcpFlag.syn},
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });

    test('copyWith preserves values when omitted', () {
      const base = NmapScanConfig(targets: 'x', topPorts: '10');
      expect(base.copyWith().targets, 'x');
      expect(base.copyWith().topPorts, '10');
    });
  });

  group('NmapScriptArg', () {
    test('copyWith and equality', () {
      const arg = NmapScriptArg(key: 'k', value: 'v');
      expect(
        arg.copyWith(key: 'k2'),
        const NmapScriptArg(key: 'k2', value: 'v'),
      );
      expect(
        arg.copyWith(value: 'v2'),
        const NmapScriptArg(key: 'k', value: 'v2'),
      );
      expect(arg, const NmapScriptArg(key: 'k', value: 'v'));
    });
  });

  test('technique metadata exposes descriptions and zombie requirement', () {
    expect(NmapTechnique.idle.requiresZombie, isTrue);
    expect(NmapTechnique.tcpSyn.flags, ['-sS']);
    expect(NmapTechnique.defaultScan.flags, isEmpty);
    expect(NmapTechnique.tcpSyn.description, isNotEmpty);
  });

  test('option metadata is populated', () {
    for (final flag in NmapDiscoveryFlag.values) {
      expect(flag.label, isNotEmpty);
      expect(flag.description, isNotEmpty);
      expect(flag.flag, isNotEmpty);
    }
    for (final flag in NmapDetectionFlag.values) {
      expect(flag.label, isNotEmpty);
      expect(flag.description, isNotEmpty);
      expect(flag.flag, isNotEmpty);
    }
    for (final flag in NmapAdvancedFlag.values) {
      expect(flag.label, isNotEmpty);
      expect(flag.description, isNotEmpty);
      expect(flag.flag, isNotEmpty);
    }
    for (final timing in NmapTiming.values) {
      expect(timing.label, isNotEmpty);
      expect(timing.flag, startsWith('-T'));
    }
    for (final category in NmapScriptCategory.values) {
      expect(category.id, isNotEmpty);
      expect(category.label, isNotEmpty);
    }
    for (final preset in NmapPortPreset.values) {
      expect(preset.label, isNotEmpty);
    }
    for (final mode in NmapSendMode.values) {
      expect(mode.label, isNotEmpty);
    }
    for (final verbosity in NmapVerbosity.values) {
      expect(verbosity.label, isNotEmpty);
    }
    for (final step in NmapStep.values) {
      expect(step.label, isNotEmpty);
    }
  });
}
