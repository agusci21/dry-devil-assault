import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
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

  ICaptureCommandBuilder? resolve(
    HandshakeBackend? backend, {
    HcxVersion? version,
  }) => switch (backend) {
    HandshakeBackend.hcx6 =>
      version == HcxVersion.v63
          ? const HcxCommandBuilderV63()
          : const HcxCommandBuilderV6(),
    HandshakeBackend.hcx7 => const HcxCommandBuilderV7(),
    HandshakeBackend.airmon => const AirMonCommandBuilder(),
    null => null,
  };
}

/// Continuous managed-mode discovery loop used by both the command preview
/// and the repository.
String airmonScanLoop(String interfaceName) =>
    'while :; do\n'
    '  nmcli -t -f BSSID,SSID,CHAN,SIGNAL,SECURITY device wifi list '
    'ifname $interfaceName --rescan yes\n'
    '  sleep 4\n'
    'done';

/// `airmon-ng` + `airodump-ng` dialect.
///
/// Discovery uses a continuous `nmcli` loop in managed mode and does not
/// require NetworkManager to be stopped. The capture runs `airodump-ng` on the
/// monitor interface created by `airmon-ng`.
final class AirMonCommandBuilder implements ICaptureCommandBuilder {
  const AirMonCommandBuilder();

  @override
  HandshakeBackend get backend => HandshakeBackend.airmon;

  @override
  HcxCommand buildScan(HandshakeConfig config) {
    return HcxCommand(
      executable: 'sh',
      arguments: ['-c', airmonScanLoop(config.interfaceName)],
      summary:
          'Búsqueda continua en modo gestionado con nmcli: no cambia a '
          'monitor, no detiene NetworkManager y no ataca redes.',
    );
  }

  @override
  HcxCommand buildCapture(HandshakeConfig config, String outputPath) {
    final targets = config.targets;
    final channels = _channels(targets);
    final arguments = <String>[
      for (final target in targets) ...['--bssid', target.bssid],
      if (channels.isNotEmpty) ...['--channel', channels.join(',')],
      if (targets.isEmpty) ...[
        '--band',
        switch (config.band) {
          HandshakeBand.auto => 'abg',
          HandshakeBand.only24 => 'bg',
          HandshakeBand.only5 => 'a',
        },
      ],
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
  /// repository launches one `aireplay-ng` per target beside it to force a
  /// handshake.
  HcxCommand? buildDeauth(
    HandshakeConfig config,
    String monitorInterface, {
    WifiAccessPoint? target,
  }) {
    if (config.passive || target == null) return null;
    return HcxCommand(
      executable: 'aireplay-ng',
      arguments: [
        '--deauth',
        '10',
        '-a',
        target.bssid,
        _monitorInterface(monitorInterface),
      ],
      summary:
          'Activo: envía 10 desautenticaciones a «${target.displayName}» para '
          'forzar el handshake mientras airodump-ng captura.',
    );
  }

  /// One-shot injection check for the monitor interface.
  ///
  /// `aireplay-ng --test` sends probe requests and reports whether the card can
  /// inject frames. The repository runs it once at the start of an active
  /// capture, without blocking `airodump-ng`.
  HcxCommand buildInjectionTest(
    HandshakeConfig config,
    String monitorInterface,
  ) {
    return HcxCommand(
      executable: 'aireplay-ng',
      arguments: ['--test', _monitorInterface(monitorInterface)],
      summary:
          'Comprobación de inyección con aireplay-ng --test sobre '
          '${_monitorInterface(monitorInterface)} antes de desautenticar.',
    );
  }

  /// Accepts both the base interface and the monitor interface resolved by the
  /// repository, so the command always targets a `…mon` device.
  String _monitorInterface(String interfaceName) {
    final trimmed = interfaceName.trim();
    return trimmed.toLowerCase().endsWith('mon') ? trimmed : '${trimmed}mon';
  }

  List<int> _channels(List<WifiAccessPoint> targets) {
    final channels = <int>{};
    for (final target in targets) {
      channels.add(target.channel);
    }
    return channels.toList();
  }

  String _summary(HandshakeConfig config) {
    final mode = config.passive
        ? 'Pasivo: no desautentica ni responde a clientes.'
        : 'Activo: puede desautenticar clientes para forzar el handshake.';
    final targets = config.targets;
    final scope = switch (targets.length) {
      0 => 'Sin objetivo: todas las redes del canal.',
      1 =>
        'Objetivo: «${targets.first.displayName}» (${targets.first.bssid}), '
            'canal ${targets.first.channel}.',
      _ =>
        '${targets.length} objetivos: canales '
            '${_channels(targets).join(', ')}.',
    };
    return '$scope $mode La captura se convierte a .22000 al terminar.';
  }
}
