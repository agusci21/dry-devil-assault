import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

/// Builds the CLI dialect of one hcxdumptool generation.
abstract interface class IHcxCommandBuilder {
  HcxVersion get version;

  HcxCommand buildScan(HandshakeConfig config);

  HcxCommand buildCapture(HandshakeConfig config, String pcapngPath);
}

/// Selects the builder for the version reported by the installed binary.
final class HcxCommandBuilderResolver {
  const HcxCommandBuilderResolver();

  IHcxCommandBuilder? resolve(HcxVersion? version) => switch (version) {
    HcxVersion.v6 => const HcxCommandBuilderV6(),
    HcxVersion.v7 => const HcxCommandBuilderV7(),
    null => null,
  };
}

/// Current upstream dialect (primary target).
///
/// Uses `--rds=4` (waterfall) so only EAPOL/PMKID events are printed, and
/// `-f <MHz>` to lock the selected AP without relying on band suffixes.
final class HcxCommandBuilderV7 implements IHcxCommandBuilder {
  const HcxCommandBuilderV7();

  @override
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
      '--rdt',
      '--errormax=10',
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
          arguments.addAll([
            '-c',
            '36b,40b,44b,48b,149b,153b,157b,161b,165b',
          ]);
      }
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
final class HcxCommandBuilderV6 implements IHcxCommandBuilder {
  const HcxCommandBuilderV6();

  @override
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
