import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/services/command_builder/dos_argv_support.dart';
import 'package:dry_devil/modules/dos/services/command_builder/i_dos_argv_builder.dart';

/// Builds L4 flood invocations (hping3 for SYN/UDP/ICMP, nping for TCP
/// connect).
final class TransportFloodArgvBuilder implements IDosArgvBuilder {
  const TransportFloodArgvBuilder();

  @override
  Result<List<String>> build(DosRunConfig config) {
    return switch (config.techniqueId) {
      'syn_flood' => _hping(config, _HpingMode.syn),
      'udp_flood' => _hping(config, _HpingMode.udp),
      'icmp_flood' => _hping(config, _HpingMode.icmp),
      'tcp_connect_flood' => _nping(config),
      _ => DosArgvSupport.invalid('technique'),
    };
  }

  Result<List<String>> _hping(DosRunConfig config, _HpingMode mode) {
    final target = DosArgvSupport.asString(config.target);
    if (target == null || !DosArgvSupport.isHost(target)) {
      return DosArgvSupport.invalid('target');
    }

    final flood = DosArgvSupport.boolParam(config, 'flood');
    int? rate;
    if (!flood) {
      final rawRate = config.param('rate');
      rate = DosArgvSupport.intParam(config, 'rate');
      if (rawRate != null && rate == null) {
        return DosArgvSupport.invalid('rate');
      }
      if (rate != null && !DosArgvSupport.inRange(rate, min: 1, max: 1000000)) {
        return DosArgvSupport.invalid('rate');
      }
    }

    final argv = <String>['hping3'];
    switch (mode) {
      case _HpingMode.syn:
        final flag = _tcpFlag(config);
        if (flag == null) return DosArgvSupport.invalid('tcpFlag');
        argv.add(flag);
      case _HpingMode.udp:
        argv.add('--udp');
      case _HpingMode.icmp:
        argv.add('--icmp');
    }

    if (mode != _HpingMode.icmp) {
      final portSweep = DosArgvSupport.boolParam(config, 'portSweep');
      if (portSweep) {
        argv.addAll(['-p', '++1']);
      } else {
        final port = DosArgvSupport.intParam(config, 'port', fallback: 80);
        if (!DosArgvSupport.isPort(port)) {
          return DosArgvSupport.invalid('port');
        }
        argv.addAll(['-p', '$port']);
      }
    }

    if (DosArgvSupport.boolParam(config, 'randSource')) {
      argv.add('--rand-source');
    }

    if (flood) {
      argv.add('--flood');
    } else {
      argv.addAll(DosArgvSupport.hpingRateArgs(rate));
    }

    final invalidField = _appendHpingExtras(argv, config, mode);
    if (invalidField != null) {
      return DosArgvSupport.invalid(invalidField);
    }

    argv.add(target);
    return Success<List<String>>(argv);
  }

  String? _appendHpingExtras(
    List<String> argv,
    DosRunConfig config,
    _HpingMode mode,
  ) {
    final dataSize = DosArgvSupport.intParam(config, 'dataSize', fallback: 0);
    if (!DosArgvSupport.inRange(dataSize, min: 0, max: 65495)) {
      return 'dataSize';
    }
    if (dataSize! > 0) argv.addAll(['-d', '$dataSize']);

    final ttl = DosArgvSupport.intParam(config, 'ttl', fallback: 0);
    if (!DosArgvSupport.inRange(ttl, min: 0, max: 255)) return 'ttl';
    if (ttl! > 0) argv.addAll(['--ttl', '$ttl']);

    if (mode == _HpingMode.syn || mode == _HpingMode.udp) {
      final sourcePort = DosArgvSupport.intParam(
        config,
        'sourcePort',
        fallback: 0,
      );
      if (!DosArgvSupport.inRange(sourcePort, min: 0, max: 65535)) {
        return 'sourcePort';
      }
      if (sourcePort! > 0) argv.addAll(['-s', '$sourcePort']);
    }

    if (mode == _HpingMode.syn) {
      final window = DosArgvSupport.intParam(config, 'window', fallback: 0);
      if (!DosArgvSupport.inRange(window, min: 0, max: 65535)) {
        return 'window';
      }
      if (window! > 0) argv.addAll(['-w', '$window']);
    }

    if (DosArgvSupport.boolParam(config, 'fragment')) {
      argv.add('-f');
    }

    final tos = DosArgvSupport.intParam(config, 'tos', fallback: 0);
    if (!DosArgvSupport.inRange(tos, min: 0, max: 255)) return 'tos';
    if (tos! > 0) argv.addAll(['--tos', '$tos']);

    return null;
  }

  Result<List<String>> _nping(DosRunConfig config) {
    final target = DosArgvSupport.asString(config.target);
    if (target == null || !DosArgvSupport.isHost(target)) {
      return DosArgvSupport.invalid('target');
    }

    final port = DosArgvSupport.intParam(config, 'port', fallback: 80);
    if (!DosArgvSupport.isPort(port)) {
      return DosArgvSupport.invalid('port');
    }

    final rate = DosArgvSupport.intParam(config, 'rate', fallback: 100);
    if (!DosArgvSupport.inRange(rate, min: 1, max: 1000000)) {
      return DosArgvSupport.invalid('rate');
    }

    final duration = DosArgvSupport.intParam(config, 'duration', fallback: 30);
    if (config.param('duration') != null &&
        !DosArgvSupport.inRange(duration, min: 1, max: 86400)) {
      return DosArgvSupport.invalid('duration');
    }

    final sourceIp = DosArgvSupport.stringParam(config, 'sourceIp');
    if (sourceIp != null && !DosArgvSupport.isIpv4(sourceIp)) {
      return DosArgvSupport.invalid('sourceIp');
    }

    final sourcePort = DosArgvSupport.intParam(
      config,
      'sourcePort',
      fallback: 0,
    );
    if (!DosArgvSupport.inRange(sourcePort, min: 0, max: 65535)) {
      return DosArgvSupport.invalid('sourcePort');
    }

    final ttl = DosArgvSupport.intParam(config, 'ttl', fallback: 0);
    if (!DosArgvSupport.inRange(ttl, min: 0, max: 255)) {
      return DosArgvSupport.invalid('ttl');
    }

    final dataLength = DosArgvSupport.intParam(
      config,
      'dataLength',
      fallback: 0,
    );
    if (!DosArgvSupport.inRange(dataLength, min: 0, max: 65507)) {
      return DosArgvSupport.invalid('dataLength');
    }

    final count = (rate! * duration!).clamp(1, 10000000).toInt();

    return Success<List<String>>([
      'nping',
      '--tcp-connect',
      '-p',
      '$port',
      '--rate',
      '$rate',
      '--count',
      '$count',
      if (sourceIp != null) ...['--source-ip', sourceIp],
      if (sourcePort! > 0) ...['--source-port', '$sourcePort'],
      if (ttl! > 0) ...['--ttl', '$ttl'],
      if (dataLength! > 0) ...['--data-length', '$dataLength'],
      target,
    ]);
  }

  String? _tcpFlag(DosRunConfig config) {
    final flag = DosArgvSupport.stringParam(
      config,
      'tcpFlag',
      fallback: 'syn',
    )?.toLowerCase();
    return switch (flag) {
      'syn' => '-S',
      'ack' => '-A',
      'fin' => '-F',
      'rst' => '-R',
      'push' => '-P',
      'urg' => '-U',
      'xmas' => '-X',
      'ymas' => '-Y',
      _ => null,
    };
  }
}

enum _HpingMode { syn, udp, icmp }
