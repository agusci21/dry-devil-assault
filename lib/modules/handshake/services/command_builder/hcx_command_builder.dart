import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/capture_command_builder.dart';

/// `hcxdumptool` 6.3.x dialect.
///
/// 6.3 kept major version 6 but replaced the legacy `--do_rcascan`/`-o`/
/// `--enable_status` CLI with the new `--rcascan`/`-w` one. Using the legacy
/// flags on 6.3.x makes the scan and capture exit with code 1.
final class HcxCommandBuilderV63 implements ICaptureCommandBuilder {
  const HcxCommandBuilderV63();

  @override
  HandshakeBackend get backend => HandshakeBackend.hcx6;

  HcxVersion get version => HcxVersion.v63;

  @override
  HcxCommand buildScan(HandshakeConfig config) {
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: [
        '-i',
        config.interfaceName,
        '--rcascan=active',
        '--rds=3',
        '-F',
      ],
      summary:
          'Escucha y sondea todos los canales para descubrir redes. '
          'El sondeo activo envía probe requests, no ataca clientes.',
    );
  }

  @override
  HcxCommand buildCapture(HandshakeConfig config, String pcapngPath) {
    final arguments = <String>[
      '-i',
      config.interfaceName,
      '-w',
      pcapngPath,
      '--rds=4',
      // 10 was too low for a global capture that hops channels on brcmfmac:
      // a burst of channel-switch errors made hcxdumptool exit before any
      // handshake. Keep the upstream default (100) and dwell longer.
      '--errormax=100',
    ];
    final target = config.target;
    if (target != null) {
      arguments.addAll(['-f', '${target.frequencyMhz}']);
    } else {
      switch (config.band) {
        case HandshakeBand.auto:
          arguments.add('-F');
        case HandshakeBand.only24:
          arguments.addAll(['-c', '1a,6a,11a']);
        case HandshakeBand.only5:
          arguments.addAll(['-c', '36b,40b,44b,48b,149b,153b,157b,161b,165b']);
      }
      // Give the adapter time to hear a full exchange before hopping again.
      arguments.addAll(['-t', '10']);
    }
    if (config.passive) {
      // attemptapmax=0 also disables deauth/probe-request/association, and
      // attemptclientmax=0 disables the client-attack vector.
      arguments.addAll(['--attemptapmax=0', '--attemptclientmax=0']);
    } else {
      arguments.addAll(['--attemptclientmax=3', '--proberesponsetx=1']);
    }
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: arguments,
      summary: _summary(config),
    );
  }

  String _summary(HandshakeConfig config) {
    final mode = config.passive
        ? 'Pasivo: no asocia, no desautentica y no responde a clientes.'
        : 'Activo: puede asociarse y desautenticar clientes para forzar el handshake.';
    final target = config.target;
    final scope = target == null
        ? 'Sin objetivo: todas las redes del canal/banda.'
        : 'Objetivo: «${target.displayName}» (${target.bssid}), '
              'canal ${target.channel}.';
    return '$scope $mode';
  }
}

/// Current upstream dialect (primary target).
///
/// Uses `--rds=4` (waterfall) so only EAPOL/PMKID events are printed, and
/// `-f <MHz>` to lock the selected AP without relying on band suffixes.
final class HcxCommandBuilderV7 implements ICaptureCommandBuilder {
  const HcxCommandBuilderV7();

  @override
  HandshakeBackend get backend => HandshakeBackend.hcx7;

  HcxVersion get version => HcxVersion.v7;

  @override
  HcxCommand buildScan(HandshakeConfig config) {
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: [
        '-i',
        config.interfaceName,
        '--rcascan=active',
        '--rds=3',
        '--rdt',
        '-c',
        '1a,6a,11a,36b,40b,44b,48b,149b,153b,157b,161b,165b',
        // 7.1.x rejects `-t 1` with "hold time must be > 1 second" and exits
        // before scanning, so 2 s is the smallest accepted dwell.
        '-t',
        '2',
      ],
      summary:
          'Escucha y sondea 12 canales primarios 2.4/5 GHz (1, 6, 11 y '
          '36-165) a 2 s por canal para descubrir redes; no cubre DFS (52-144) '
          'ni canales atípicos. El sondeo activo envía probe requests, '
          'no ataca clientes.',
    );
  }

  @override
  HcxCommand buildCapture(HandshakeConfig config, String pcapngPath) {
    final arguments = <String>[
      '-i',
      config.interfaceName,
      '-w',
      pcapngPath,
      '--rds=4',
      '--rdt',
      '--errormax=100',
    ];
    final target = config.target;
    if (target != null) {
      arguments.addAll(['-f', '${target.frequencyMhz}']);
    } else {
      switch (config.band) {
        case HandshakeBand.auto:
          arguments.add('-F');
        case HandshakeBand.only24:
          arguments.addAll(['-c', '1a,6a,11a']);
        case HandshakeBand.only5:
          arguments.addAll(['-c', '36b,40b,44b,48b,149b,153b,157b,161b,165b']);
      }
      arguments.addAll(['-t', '10']);
    }
    if (config.stopAfterFirstHandshake && config.targets.length == 1) {
      // 1 = PMKID, 2 = M1M2M3, 4 = M1M2, 8 = M1M2ROGUE. hcxdumptool exits by
      // itself as soon as a usable handshake/PMKID is seen, even if the live
      // console cannot parse the line in time. 7.x supports this bitmask, and
      // active HCX captures usually produce M1M2ROGUE, so all four bits are
      // enabled (15 = 1+2+4+8).
      //
      // Only a single target can use this shortcut: for a global capture or
      // several targets, exiting on the first hash would stop before the
      // selection is complete.
      arguments.addAll(['--exitoneapol=15']);
    }
    if (config.passive) {
      arguments.addAll([
        '--m2max=0',
        '--associationmax=0',
        '--disable_disassociation',
        '--proberesponsetx=0',
      ]);
    } else {
      arguments.addAll([
        '--m2max=3',
        '--associationmax=3',
        '--proberesponsetx=1',
      ]);
    }
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: arguments,
      summary: _summary(config),
    );
  }

  String _summary(HandshakeConfig config) {
    final mode = config.passive
        ? 'Pasivo: no asocia, no desautentica y no responde a clientes.'
        : 'Activo: puede asociarse y desautenticar clientes para forzar el handshake.';
    final target = config.target;
    final scope = target == null
        ? 'Sin objetivo: todas las redes del canal/banda.'
        : 'Objetivo: «${target.displayName}» (${target.bssid}), '
              'canal ${target.channel}.';
    return '$scope $mode';
  }
}

/// Debian bookworm / Raspberry Pi OS dialect.
final class HcxCommandBuilderV6 implements ICaptureCommandBuilder {
  const HcxCommandBuilderV6();

  @override
  HandshakeBackend get backend => HandshakeBackend.hcx6;

  HcxVersion get version => HcxVersion.v6;

  @override
  HcxCommand buildScan(HandshakeConfig config) {
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: ['-i', config.interfaceName, '--do_rcascan', '-s', '4'],
      summary:
          'Escucha y sondea canales 2,4/5 GHz para descubrir redes. '
          'El sondeo activo envía probe requests, no ataca clientes.',
    );
  }

  @override
  HcxCommand buildCapture(HandshakeConfig config, String pcapngPath) {
    final arguments = <String>[
      '-i',
      config.interfaceName,
      '-o',
      pcapngPath,
      '--enable_status=65',
    ];
    final target = config.target;
    if (target != null) {
      arguments.addAll(['-c', '${target.frequencyMhz}']);
    } else {
      arguments.addAll([
        '-s',
        switch (config.band) {
          HandshakeBand.auto => '4',
          HandshakeBand.only24 => '2',
          HandshakeBand.only5 => '3',
        },
      ]);
    }
    if (config.passive) {
      arguments.addAll([
        '--disable_deauthentication',
        '--disable_ap_attacks',
        '--disable_client_attacks',
      ]);
    }
    return HcxCommand(
      executable: 'hcxdumptool',
      arguments: arguments,
      summary: _summary(config),
    );
  }

  String _summary(HandshakeConfig config) {
    final mode = config.passive
        ? 'Pasivo: sin desautenticación ni ataques de asociación.'
        : 'Activo: puede asociarse y desautenticar clientes para forzar el handshake.';
    final target = config.target;
    final scope = target == null
        ? 'Sin objetivo: todas las redes del canal/banda.'
        : 'Objetivo: «${target.displayName}» (${target.bssid}), '
              'canal ${target.channel}.';
    return '$scope $mode';
  }
}
