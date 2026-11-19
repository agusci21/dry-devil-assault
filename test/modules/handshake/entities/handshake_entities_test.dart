import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

void main() {
  const accessPoint = WifiAccessPoint(
    bssid: 'AA:BB:CC:DD:EE:FF',
    ssid: 'MiRed',
    channel: 6,
    frequencyMhz: 2437,
    signalDbm: -45,
  );
  final started = DateTime.utc(2026, 1, 2, 3, 4, 5);
  final finished = started.add(const Duration(minutes: 3));

  group('HcxVersion', () {
    test('maps supported major versions and rejects others', () {
      expect(HcxVersion.fromMajor(6), HcxVersion.v6);
      expect(HcxVersion.fromMajor(7), HcxVersion.v7);
      expect(HcxVersion.fromMajor(8), HcxVersion.v7);
      expect(HcxVersion.fromMajor(5), isNull);
      expect(HcxVersion.v6.label, '6.x');
      expect(HcxVersion.v7.label, '7.x');
    });
  });

  group('WirelessInterface', () {
    test('exposes compact summary and monitor flag', () {
      const iface = WirelessInterface(
        name: 'wlan1',
        phy: 0,
        type: 'managed',
        channel: 6,
        frequencyMhz: 2437,
        monitorSupported: true,
      );
      expect(iface.summary, 'managed · canal 6 · monitor');
      expect(iface.isMonitor, isFalse);
      expect(
        const WirelessInterface(name: 'mon0', type: 'monitor').isMonitor,
        isTrue,
      );
      expect(const WirelessInterface(name: 'wlan0').summary, 'unknown');
      expect(
        iface,
        const WirelessInterface(
          name: 'wlan1',
          phy: 0,
          type: 'managed',
          channel: 6,
          frequencyMhz: 2437,
          monitorSupported: true,
        ),
      );
      expect(iface, isNot(const WirelessInterface(name: 'wlan1')));
    });
  });

  test('wireless mode and restore result expose labels/equality', () {
    expect(WirelessInterfaceMode.managed.label, 'gestionado');
    expect(WirelessInterfaceMode.monitor.label, 'monitor');
    expect(WirelessInterfaceMode.unknown.label, 'desconocido');
    expect(
      const InterfaceRestoreResult(wasMonitor: true),
      const InterfaceRestoreResult(wasMonitor: true),
    );
    expect(
      const InterfaceRestoreResult(wasMonitor: true),
      isNot(const InterfaceRestoreResult(wasMonitor: false)),
    );
  });

  group('WifiAccessPoint', () {
    test('formats hidden, band, signal and compact BSSID', () {
      expect(accessPoint.displayName, 'MiRed');
      expect(accessPoint.isHidden, isFalse);
      expect(accessPoint.isFiveGhz, isFalse);
      expect(accessPoint.bandLabel, '2,4 GHz');
      expect(accessPoint.signalLabel, '-45 dBm');
      expect(accessPoint.compactBssid, 'aabbccddeeff');
      expect(accessPoint.summary, 'canal 6 · 2,4 GHz · -45 dBm');

      const hidden5g = WifiAccessPoint(
        bssid: 'aa-bb-cc-dd-ee-ff',
        ssid: '  ',
        channel: 36,
        frequencyMhz: 5180,
        signalDbm: -70,
      );
      expect(hidden5g.displayName, '(red oculta)');
      expect(hidden5g.isHidden, isTrue);
      expect(hidden5g.isFiveGhz, isTrue);
      expect(hidden5g.bandLabel, '5 GHz');
      expect(hidden5g.compactBssid, 'aabbccddeeff');
    });

    test('copyWith updates channel/frequency and keeps the rest', () {
      final updated = accessPoint.copyWith(channel: 11, frequencyMhz: 2462);
      expect(updated.channel, 11);
      expect(updated.frequencyMhz, 2462);
      expect(updated.bssid, accessPoint.bssid);
      expect(updated.ssid, accessPoint.ssid);
      expect(updated.signalDbm, accessPoint.signalDbm);
      expect(updated.security, accessPoint.security);
      expect(updated, isNot(accessPoint));
      expect(accessPoint.copyWith(), accessPoint);
    });
  });

  group('HandshakeInjectionStatus', () {
    test('unknown starts empty and neither active nor warning', () {
      const status = HandshakeInjectionStatus.unknown();
      expect(status.phase, HandshakeInjectionPhase.unknown);
      expect(status.message, isEmpty);
      expect(status.attempt, 0);
      expect(status.maxAttempts, 0);
      expect(status.nextRetry, isNull);
      expect(status.isActive, isFalse);
      expect(status.isWarning, isFalse);
    });

    test('flags retrying, passive and unavailable as warnings', () {
      for (final phase in [
        HandshakeInjectionPhase.retrying,
        HandshakeInjectionPhase.passive,
        HandshakeInjectionPhase.unavailable,
      ]) {
        final status = HandshakeInjectionStatus(phase: phase, message: 'x');
        expect(status.isWarning, isTrue, reason: phase.name);
        expect(status.isActive, isFalse, reason: phase.name);
      }
      for (final phase in [
        HandshakeInjectionPhase.active,
        HandshakeInjectionPhase.testing,
        HandshakeInjectionPhase.unknown,
      ]) {
        final status = HandshakeInjectionStatus(phase: phase, message: 'x');
        expect(status.isWarning, isFalse, reason: phase.name);
        expect(status.isActive, phase == HandshakeInjectionPhase.active);
      }
    });
  });

  test('band and step labels', () {
    expect(HandshakeBand.auto.label, 'Auto');
    expect(HandshakeBand.only24.label, '2,4 GHz');
    expect(HandshakeBand.only5.label, '5 GHz');
    expect(HandshakeStep.values.map((step) => step.label), [
      'Adaptador',
      'Red objetivo',
      'Opciones',
      'Confirmar',
    ]);
  });

  group('HandshakeConfig', () {
    test('copies, keeps and clears targets', () {
      const config = HandshakeConfig(interfaceName: 'wlan1');
      expect(config.hasInterface, isTrue);
      expect(config.hasTarget, isFalse);
      expect(config.targets, isEmpty);
      expect(config.target, isNull);
      final withTarget = config.copyWith(
        target: accessPoint,
        passive: false,
        stopAfterFirstHandshake: false,
        durationMinutes: 12,
        band: HandshakeBand.only5,
      );
      expect(withTarget.targets, [accessPoint]);
      expect(withTarget.target, accessPoint);
      expect(withTarget.passive, isFalse);
      expect(withTarget.stopAfterFirstHandshake, isFalse);
      expect(withTarget.durationMinutes, 12);
      expect(withTarget.band, HandshakeBand.only5);
      expect(withTarget.copyWith().target, accessPoint);
      expect(withTarget.copyWith(target: null).hasTarget, isFalse);
      expect(withTarget.copyWith(targets: const []).targets, isEmpty);
      expect(const HandshakeConfig().hasInterface, isFalse);
      expect(const HandshakeConfig().stopAfterFirstHandshake, isFalse);
    });

    test('supports multi-target selections', () {
      const second = WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:02',
        ssid: 'MiRed 5G',
        channel: 36,
        frequencyMhz: 5180,
        signalDbm: -60,
      );
      const config = HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [accessPoint, second],
      );
      expect(config.hasTarget, isTrue);
      expect(config.target, isNull);
      expect(config.targets, [accessPoint, second]);
      expect(
        config,
        const HandshakeConfig(
          interfaceName: 'wlan1',
          targets: [accessPoint, second],
        ),
      );
      expect(config.copyWith(target: second).targets, [second]);
    });
  });

  group('HandshakeEvent and stats', () {
    test('classifies events and increments counters with dedup flags', () {
      final event = HandshakeEvent(
        text: 'ok',
        kind: HandshakeEventKind.complete,
        timestamp: started,
        bssid: 'aa',
        client: 'bb',
        ssid: 'MiRed',
      );
      expect(event.isCapture, isTrue);
      expect(event.isComplete, isTrue);
      expect(event.isError, isFalse);

      var stats = const HandshakeStats();
      stats = stats.add(event, newAccessPoint: true, newClient: true);
      expect(stats.accessPoints, 1);
      expect(stats.clients, 1);
      expect(stats.eapol, 1);
      expect(stats.complete, 1);
      expect(stats.hasCapture, isTrue);

      stats = stats.add(
        HandshakeEvent(
          text: 'm12',
          kind: HandshakeEventKind.eapol,
          timestamp: started,
        ),
        newAccessPoint: false,
        newClient: false,
      );
      expect(stats.eapol, 2);
      expect(stats.complete, 1);

      stats = stats.add(
        HandshakeEvent(
          text: 'pmkid',
          kind: HandshakeEventKind.pmkid,
          timestamp: started,
        ),
        newAccessPoint: false,
        newClient: false,
      );
      expect(stats.pmkid, 1);

      stats = stats.add(
        HandshakeEvent(
          text: 'bad',
          kind: HandshakeEventKind.error,
          timestamp: started,
        ),
        newAccessPoint: false,
        newClient: false,
      );
      expect(stats.errors, 1);

      expect(
        HandshakeEvent(
          text: 'ap',
          kind: HandshakeEventKind.accessPoint,
          timestamp: started,
        ).isCapture,
        isFalse,
      );
      expect(
        stats,
        const HandshakeStats(
          accessPoints: 1,
          clients: 1,
          eapol: 2,
          complete: 1,
          pmkid: 1,
          errors: 1,
        ),
      );
      expect(stats, isNot(const HandshakeStats()));
    });
  });

  test('conversion exposes counts and hashes', () {
    const network = HandshakeNetwork(
      bssid: 'aa:bb:cc:dd:ee:ff',
      ssid: 'MiRed',
      eapolCount: 2,
      pmkidCount: 1,
    );
    const conversion = HandshakeConversion(
      hashCount: 3,
      eapolCount: 2,
      pmkidCount: 1,
      essidCount: 1,
      networks: [network],
    );
    expect(conversion.hasHashes, isTrue);
    expect(network.hashCount, 3);
    final empty = HandshakeConversion.empty();
    expect(empty.hasHashes, isFalse);
    expect(empty, HandshakeConversion.empty());
    expect(empty, isNot(conversion));
    expect(
      conversion,
      isNot(
        const HandshakeConversion(
          hashCount: 4,
          eapolCount: 2,
          pmkidCount: 1,
          essidCount: 1,
          networks: [network],
        ),
      ),
    );
    expect(
      network,
      isNot(
        const HandshakeNetwork(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          eapolCount: 2,
          pmkidCount: 2,
        ),
      ),
    );
  });

  test('outcome labels cover every value', () {
    expect(handshakeOutcomeLabel(HandshakeOutcome.completed), 'Completada');
    expect(handshakeOutcomeLabel(HandshakeOutcome.failed), 'Falló');
    expect(handshakeOutcomeLabel(HandshakeOutcome.cancelled), 'Detenida');
    expect(handshakeOutcomeLabel(HandshakeOutcome.none), 'Sin estado');
  });

  group('HandshakeRecord', () {
    test('round-trips every field through the Hive document', () {
      const network = HandshakeNetwork(
        bssid: 'aa:bb:cc:dd:ee:ff',
        ssid: 'MiRed',
        eapolCount: 1,
        pmkidCount: 2,
      );
      final record = HandshakeRecord(
        id: '1',
        interfaceName: 'wlan1',
        outcome: HandshakeOutcome.completed,
        passive: false,
        startedAt: started,
        finishedAt: finished,
        duration: const Duration(minutes: 3),
        targetBssid: 'aa:bb:cc:dd:ee:ff',
        targetSsid: 'MiRed',
        channel: 6,
        exitCode: 0,
        hashPath: '/tmp/a.hc22000',
        hashCount: 3,
        eapolCount: 1,
        pmkidCount: 2,
        accessPointCount: 4,
        clientCount: 5,
        networks: const [network],
        error: 'nada',
      );
      final map = record.toMap();
      expect(map['schemaVersion'], 2);
      final restored = HandshakeRecord.fromMap(map);
      expect(restored, record);
      expect(record.targetLabel, 'MiRed');
      expect(record.hasHashes, isTrue);
    });

    test('uses fallbacks and rejects documents without identity', () {
      expect(HandshakeRecord.fromMap(null), isNull);
      expect(HandshakeRecord.fromMap('x'), isNull);
      expect(HandshakeRecord.fromMap({}), isNull);
      final restored = HandshakeRecord.fromMap({
        'id': '1',
        'interfaceName': 'wlan1',
        'startedAt': started.toIso8601String(),
        'finishedAt': finished.toIso8601String(),
        'outcome': 'unknown',
        'durationMs': 'bad',
        'networks': [
          'bad',
          {'ssid': 'sin bssid'},
          {'bssid': 'aa'},
        ],
      });
      expect(restored, isNotNull);
      expect(restored!.outcome, HandshakeOutcome.none);
      expect(restored.passive, isTrue);
      expect(restored.duration, Duration.zero);
      expect(restored.networks.single.ssid, '(red oculta)');
      expect(restored.targetLabel, 'Todas las redes');

      final bssidOnly = HandshakeRecord.fromMap({
        'id': '2',
        'interfaceName': 'wlan1',
        'startedAt': started.toIso8601String(),
        'finishedAt': finished.toIso8601String(),
        'targetBssid': 'aa:bb:cc:dd:ee:ff',
      });
      expect(bssidOnly!.targetLabel, 'aa:bb:cc:dd:ee:ff');
    });
  });

  test('HcxCommand quotes arguments and exposes tool info', () {
    const command = HcxCommand(
      executable: 'hcxdumptool',
      arguments: ['-i', 'wlan1', '-w', '/tmp/a b.pcapng'],
      summary: 'resumen',
    );
    expect(command.display, "hcxdumptool -i wlan1 -w '/tmp/a b.pcapng'");
    expect(command.summary, 'resumen');
    expect(
      command,
      const HcxCommand(
        executable: 'hcxdumptool',
        arguments: ['-i', 'wlan1', '-w', '/tmp/a b.pcapng'],
        summary: 'resumen',
      ),
    );
    expect(
      command,
      isNot(const HcxCommand(executable: 'otro', arguments: [], summary: '')),
    );
    const info = HcxToolInfo(
      version: HcxVersion.v7,
      dumpToolVersion: 'd',
      convertToolVersion: 'c',
    );
    expect(info.version, HcxVersion.v7);
    expect(
      info,
      const HcxToolInfo(
        version: HcxVersion.v7,
        dumpToolVersion: 'd',
        convertToolVersion: 'c',
      ),
    );
    expect(
      info,
      isNot(
        const HcxToolInfo(
          version: HcxVersion.v6,
          dumpToolVersion: 'd',
          convertToolVersion: 'c',
        ),
      ),
    );
  });

  test('HandshakeBackend and HandshakeToolInfo expose labels and equality', () {
    expect(HandshakeBackend.hcx6.hcxVersion, HcxVersion.v6);
    expect(HandshakeBackend.hcx7.hcxVersion, HcxVersion.v7);
    expect(HandshakeBackend.airmon.hcxVersion, isNull);
    expect(HandshakeBackend.airmon.isHcx, isFalse);
    expect(HandshakeBackend.hcx7.isHcx, isTrue);

    const hcx = HcxToolInfo(
      version: HcxVersion.v7,
      dumpToolVersion: 'd',
      convertToolVersion: 'c',
    );
    const both = HandshakeToolInfo(
      hcx: hcx,
      convertToolVersion: 'c',
      airmonAvailable: true,
      airodumpAvailable: true,
      availableBackends: [HandshakeBackend.hcx7, HandshakeBackend.airmon],
    );
    expect(both.hasAny, isTrue);
    expect(both.summary, 'HCX 7.x · airmon-ng');
    expect(both.props, hasLength(5));
    expect(
      both,
      const HandshakeToolInfo(
        hcx: hcx,
        convertToolVersion: 'c',
        airmonAvailable: true,
        airodumpAvailable: true,
        availableBackends: [HandshakeBackend.hcx7, HandshakeBackend.airmon],
      ),
    );

    const none = HandshakeToolInfo(
      convertToolVersion: 'c',
      airmonAvailable: false,
      airodumpAvailable: false,
      availableBackends: [],
    );
    expect(none.hasAny, isFalse);
    expect(none.summary, 'Sin herramientas de captura');
  });

  test('sessions expose backend-specific defaults', () {
    final scan = HandshakeScanSession(
      stdoutLines: Stream<String>.empty(),
      stderrLines: Stream<String>.empty(),
      exitCode: Future<int>.value(0),
      stop: () {},
    );
    expect(scan.accessPoints, isEmpty);
    expect(scan.mode, WirelessInterfaceMode.monitor);

    final capture = HandshakeSession(
      pcapngPath: '/tmp/a.pcap',
      hashPath: '/tmp/a.hc22000',
      stdoutLines: Stream<String>.empty(),
      stderrLines: Stream<String>.empty(),
      exitCode: Future<int>.value(0),
      stop: () {},
    );
    expect(capture.monitorInterface, isNull);
    expect(capture.injectionStatus, isNull);

    final injection = HandshakeInjectionStatusNotifier(
      const HandshakeInjectionStatus.unknown(),
    );
    addTearDown(injection.dispose);
    final withInjection = HandshakeSession(
      pcapngPath: '/tmp/a.pcap',
      hashPath: '/tmp/a.hc22000',
      stdoutLines: Stream<String>.empty(),
      stderrLines: Stream<String>.empty(),
      exitCode: Future<int>.value(0),
      stop: () {},
      injectionStatus: injection,
    );
    expect(withInjection.injectionStatus, same(injection));
  });
}
