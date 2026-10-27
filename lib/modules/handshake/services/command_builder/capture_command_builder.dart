import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/hcx_command_builder.dart';

/// Builds the CLI dialect of one capture backend.
abstract interface class ICaptureCommandBuilder {
  HandshakeBackend get backend;

  HcxCommand buildScan(HandshakeConfig config);

  HcxCommand buildCapture(HandshakeConfig config, String outputPath);
}

/// Selects the builder for the backend chosen in the adapter step.
final class CaptureCommandBuilderResolver {
  const CaptureCommandBuilderResolver();

  ICaptureCommandBuilder? resolve(HandshakeBackend? backend) =>
      switch (backend) {
        HandshakeBackend.hcx6 => const HcxCommandBuilderV6(),
        HandshakeBackend.hcx7 => const HcxCommandBuilderV7(),
        HandshakeBackend.airmon => const AirMonCommandBuilder(),
        null => null,
      };
}

/// `airmon-ng` + `airodump-ng` dialect.
///
/// Discovery uses `iw dev <iface> scan`, which works in managed mode and does
/// not require NetworkManager to be stopped. The capture runs `airodump-ng`
/// on the monitor interface created by `airmon-ng`.
final class AirMonCommandBuilder implements ICaptureCommandBuilder {
  const AirMonCommandBuilder();

  @override
  HandshakeBackend get backend => HandshakeBackend.airmon;

  @override
  HcxCommand buildScan(HandshakeConfig config) {
    return HcxCommand(
      executable: 'iw',
      arguments: ['dev', config.interfaceName, 'scan'],
      summary:
          'Escucha los canales y lista las redes cercanas sin cambiar el '
          'adaptador a modo monitor ni atacar clientes.',
    );
  }

  @override
  HcxCommand buildCapture(HandshakeConfig config, String outputPath) {
    final target = config.target;
    final arguments = <String>[
      if (target != null) ...['--bssid', target.bssid],
      if (target != null) ...['--channel', '${target.channel}'],
      '--write',
      outputPath,
      '--output-format',
      'pcap',
      '--write-interval',
      '1',
      _monitorInterface(config.interfaceName),
    ];
    return HcxCommand(
      executable: 'airodump-ng',
      arguments: arguments,
      summary: _summary(config),
    );
  }

  /// Optional active companion for the airmon backend.
  ///
  /// `airodump-ng` is passive and has no `--deauth` option; in active mode the
  /// repository launches `aireplay-ng` beside it to force a handshake.
  HcxCommand? buildDeauth(HandshakeConfig config, String monitorInterface) {
    final target = config.target;
    if (config.passive || target == null) return null;
    return HcxCommand(
      executable: 'aireplay-ng',
      arguments: [
        '--deauth',
        '5',
        '-a',
        target.bssid,
        _monitorInterface(monitorInterface),
      ],
      summary:
          'Activo: envía desautenticaciones a «${target.displayName}» para '
          'forzar el handshake mientras airodump-ng captura.',
    );
  }

  /// Accepts both the base interface and the monitor interface resolved by the
  /// repository, so the command always targets a `…mon` device.
  String _monitorInterface(String interfaceName) {
    final trimmed = interfaceName.trim();
    return trimmed.toLowerCase().endsWith('mon') ? trimmed : '${trimmed}mon';
  }

  String _summary(HandshakeConfig config) {
    final mode = config.passive
        ? 'Pasivo: no desautentica ni responde a clientes.'
        : 'Activo: puede desautenticar clientes para forzar el handshake.';
    final target = config.target;
    final scope = target == null
        ? 'Sin objetivo: todas las redes del canal.'
        : 'Objetivo: «${target.displayName}» (${target.bssid}), '
              'canal ${target.channel}.';
    return '$scope $mode La captura se convierte a .22000 al terminar.';
  }
}
