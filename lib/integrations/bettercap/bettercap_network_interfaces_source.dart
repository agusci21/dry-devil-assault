import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

/// Comprueba si existe una ruta del sistema (test seam de `/sys/class/net`).
typedef InterfacePathProbe = Future<bool> Function(String path);

/// [INetworkInterfacesSource] respaldado por `ip` y `dart:io`.
///
/// Se apoya en tres consultas (`ip -o link show`, `ip -o -4 addr show` y
/// `ip -o -4 route show default`) para no depender de plugins ni de `dart:io`
/// fuera de la integración. Importa la entidad pura del módulo: no arrastra
/// Flutter ni I/O, así que no invierte la dependencia de capas.
final class BettercapNetworkInterfacesSource
    implements INetworkInterfacesSource {
  BettercapNetworkInterfacesSource({
    required IProcessRunner processRunner,
    InterfacePathProbe? fileExists,
  }) : _processRunner = processRunner,
       _fileExists = fileExists ?? _defaultFileExists;

  final IProcessRunner _processRunner;
  final InterfacePathProbe _fileExists;

  static final RegExp _namePattern = RegExp(r'^\d+:\s+([^:@\s]+)(?:@\S+)?');
  static final RegExp _flagsPattern = RegExp(r'<([^>]*)>');
  static final RegExp _macPattern = RegExp(
    r'link/(?:ether|loopback)\s+([0-9a-fA-F:]{17})',
  );
  static final RegExp _addressPattern = RegExp(
    r'^\d+:\s+([^:@\s]+)(?:@\S+)?\s+inet\s+'
    r'(\d{1,3}(?:\.\d{1,3}){3})/(\d{1,2})\b',
  );

  @override
  Future<Result<List<BettercapInterface>>> list() async {
    try {
      final links = await _processRunner.run('ip', ['-o', 'link', 'show']);
      final addresses = await _processRunner.run('ip', [
        '-o',
        '-4',
        'addr',
        'show',
      ]);
      final routes = await _processRunner.run('ip', [
        '-o',
        '-4',
        'route',
        'show',
        'default',
      ]);

      if (!links.isSuccess || !addresses.isSuccess || !routes.isSuccess) {
        return Failure(
          CouldNotExecute(
            'bettercap_interfaces',
            details: _failureDetails([links, addresses, routes]),
          ),
        );
      }

      final linkInfo = _parseLinks(links.stdout);
      final defaults = _parseDefaults(routes.stdout);
      final interfaces = <BettercapInterface>[];
      final seen = <String>{};

      for (final line in const LineSplitter().convert(addresses.stdout)) {
        final match = _addressPattern.firstMatch(line);
        if (match == null) continue;

        final name = match.group(1)!;
        final ipv4 = match.group(2)!;
        if (seen.contains(name) || ipv4.startsWith('127.')) continue;

        final info = linkInfo[name];
        final flags = info?.flags ?? '';
        final monitor =
            flags.contains('MONITOR') || name.toLowerCase().contains('mon');
        final wireless = await _fileExists('/sys/class/net/$name/wireless');

        interfaces.add(
          BettercapInterface(
            name: name,
            ipv4: ipv4,
            prefixLength: int.parse(match.group(3)!),
            mac: info?.mac ?? '',
            isWireless: wireless,
            isMonitor: monitor,
            isDefault: defaults.contains(name),
          ),
        );
        seen.add(name);
      }

      return Success(List<BettercapInterface>.unmodifiable(interfaces));
    } catch (error) {
      return Failure(
        CouldNotExecute('bettercap_interfaces', details: '$error'),
      );
    }
  }

  static Future<bool> _defaultFileExists(String path) => File(path).exists();

  Map<String, _LinkInfo> _parseLinks(String stdout) {
    final links = <String, _LinkInfo>{};
    for (final line in const LineSplitter().convert(stdout)) {
      final nameMatch = _namePattern.firstMatch(line);
      if (nameMatch == null) continue;
      final name = nameMatch.group(1)!;
      links[name] = _LinkInfo(
        flags: _flagsPattern.firstMatch(line)?.group(1) ?? '',
        mac: _macPattern.firstMatch(line)?.group(1) ?? '',
      );
    }
    return links;
  }

  Set<String> _parseDefaults(String stdout) {
    final defaults = <String>{};
    for (final line in const LineSplitter().convert(stdout)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      final index = parts.indexOf('dev');
      if (index >= 0 && index + 1 < parts.length) {
        defaults.add(parts[index + 1]);
      }
    }
    return defaults;
  }

  String _failureDetails(List<CommandResult> results) {
    final messages = <String>[];
    for (final result in results) {
      if (result.isSuccess) continue;
      final message = result.stderrTrimmed;
      messages.add(message.isEmpty ? 'exit ${result.exitCode}' : message);
    }
    return messages.join(' | ');
  }
}

final class _LinkInfo {
  const _LinkInfo({required this.flags, required this.mac});

  final String flags;
  final String mac;
}
