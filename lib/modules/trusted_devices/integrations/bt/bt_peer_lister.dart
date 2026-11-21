// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';

/// Lista los dispositivos Bluetooth que conoce BlueZ.
///
/// Es una integración de solo lectura: ejecuta `bluetoothctl` con binarios
/// directos (sin shell), nunca lanza y devuelve una lista vacía si el equipo no
/// tiene adaptador, BlueZ no responde o el binario no existe.
abstract interface class IBtPeerLister {
  /// Dispositivos ya conocidos/emparejados por el sistema.
  Future<List<BtPeer>> list();

  /// Escanea [seconds] segundos y devuelve la lista actualizada.
  ///
  /// El escaneo es best-effort: si falla, se devuelve lo que ya se conocía.
  Future<List<BtPeer>> scan({int seconds = 8});
}

/// Implementación con [Process.run] y `bluetoothctl`.
///
/// No usa `sh -c`, no fija adaptador y no depende de Flutter. Los tiempos son
/// acotados para que una llamada lenta de BlueZ no bloquee al daemon.
final class BtPeerLister implements IBtPeerLister {
  const BtPeerLister({this.bluetoothctl = 'bluetoothctl'});

  /// Binario de BlueZ; configurable para pruebas o instalaciones no estándar.
  final String bluetoothctl;

  /// Tope para `bluetoothctl devices` y las consultas `info`.
  static const Duration listTimeout = Duration(seconds: 3);

  /// Tope para `bluetoothctl --timeout N scan on`.
  static const Duration scanTimeout = Duration(seconds: 10);

  @override
  Future<List<BtPeer>> list() async {
    final output = await _run(bluetoothctl, const <String>[
      'devices',
    ], listTimeout);
    if (output == null) return const <BtPeer>[];

    final devices = parseDevices(output);
    if (devices.isEmpty) return const <BtPeer>[];

    // Las consultas van en paralelo: cada una tiene su propio timeout y el
    // listado completo queda acotado a [listTimeout].
    final infos = await Future.wait(<Future<String?>>[
      for (final peer in devices)
        _run(bluetoothctl, <String>['info', peer.address], listTimeout),
    ]);

    final merged = <BtPeer>[
      for (var index = 0; index < devices.length; index++)
        _mergeInfo(devices[index], infos[index] ?? ''),
    ]..sort(_compare);
    return merged;
  }

  @override
  Future<List<BtPeer>> scan({int seconds = 8}) async {
    await _run(bluetoothctl, <String>[
      '--timeout',
      '$seconds',
      'scan',
      'on',
    ], scanTimeout);
    return list();
  }

  /// Parsea la salida de `bluetoothctl devices`.
  ///
  /// Cada línea válida tiene la forma `Device AA:BB:CC:DD:EE:FF Nombre`. Las
  /// direcciones se normalizan a mayúsculas y se deduplican por MAC.
  static List<BtPeer> parseDevices(String output) {
    final byAddress = <String, BtPeer>{};
    for (final line in output.split('\n')) {
      final match = _deviceLine.firstMatch(line);
      if (match == null) continue;
      final address = match.group(1)!.toUpperCase();
      final name = (match.group(2) ?? '').trim();
      byAddress[address] = BtPeer(address: address, name: name);
    }
    return byAddress.values.toList(growable: false);
  }

  /// Completa [base] con `Paired`/`Connected`/`Trusted` y `Name` de `info`.
  static BtPeer _mergeInfo(BtPeer base, String output) {
    if (output.isEmpty) return base;

    final name = _nameLine.firstMatch(output)?.group(1)?.trim();
    return base.copyWith(
      name: name == null || name.isEmpty ? base.name : name,
      paired: base.paired || _yes(_pairedLine, output),
      connected: base.connected || _yes(_connectedLine, output),
      trusted: base.trusted || _yes(_trustedLine, output),
    );
  }

  static bool _yes(RegExp pattern, String output) {
    final value = pattern.firstMatch(output)?.group(1);
    return value?.toLowerCase() == 'yes';
  }

  /// Ejecuta un binario directo y devuelve stdout (o stderr si está vacío).
  ///
  /// Cualquier error de proceso, timeout o ejecutable ausente se traduce a
  /// `null`: el listado de pares nunca rompe el servidor de confianza.
  Future<String?> _run(
    String executable,
    List<String> arguments,
    Duration timeout,
  ) async {
    try {
      final result = await Process.run(
        executable,
        arguments,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(timeout);
      final stdoutText = result.stdout is String ? result.stdout as String : '';
      if (stdoutText.trim().isNotEmpty) return stdoutText;
      return result.stderr is String ? result.stderr as String : '';
    } on Object {
      return null;
    }
  }

  /// Emparejados/conectados primero; después por nombre y MAC.
  static int _compare(BtPeer left, BtPeer right) {
    final rank = _rank(left).compareTo(_rank(right));
    if (rank != 0) return rank;
    final byName = left.displayName.toLowerCase().compareTo(
      right.displayName.toLowerCase(),
    );
    if (byName != 0) return byName;
    return left.address.compareTo(right.address);
  }

  static int _rank(BtPeer peer) {
    if (peer.connected) return 0;
    if (peer.paired) return 1;
    return 2;
  }

  static final RegExp _deviceLine = RegExp(
    r'^\s*Device\s+([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})\s*(.*)$',
  );

  static final RegExp _nameLine = RegExp(r'^\s*Name:\s*(.*)$', multiLine: true);

  static final RegExp _pairedLine = RegExp(
    r'^\s*Paired:\s*(\w+)',
    caseSensitive: false,
    multiLine: true,
  );

  static final RegExp _connectedLine = RegExp(
    r'^\s*Connected:\s*(\w+)',
    caseSensitive: false,
    multiLine: true,
  );

  static final RegExp _trustedLine = RegExp(
    r'^\s*Trusted:\s*(\w+)',
    caseSensitive: false,
    multiLine: true,
  );
}
