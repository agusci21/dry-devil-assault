// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/process/process_runner.dart';

/// Estado del adaptador Bluetooth local visto desde BlueZ.
///
/// [ready] es la condición que necesita el puente RFCOMM para aceptar y
/// originar conexiones: adaptador presente, encendido, connectable y sin
/// bloqueo de rfkill. No incluye el estado del puente en sí.
final class BtAdapterState {
  const BtAdapterState({
    required this.present,
    required this.powered,
    required this.pairable,
    required this.connectable,
    required this.blocked,
    this.address,
    this.detail = '',
  });

  static const BtAdapterState unknown = BtAdapterState(
    present: false,
    powered: false,
    pairable: false,
    connectable: false,
    blocked: false,
    detail: 'sin datos',
  );

  final bool present;
  final bool powered;
  final bool pairable;

  /// El adaptador acepta conexiones entrantes (page scan / connectable).
  final bool connectable;

  /// `rfkill` tiene un bloqueo soft o hard para Bluetooth.
  final bool blocked;

  final String? address;
  final String detail;

  bool get ready => present && powered && connectable && !blocked;

  Map<String, Object?> toMap() => <String, Object?>{
    'present': present,
    'powered': powered,
    'pairable': pairable,
    'connectable': connectable,
    'blocked': blocked,
    'address': address,
    'detail': detail,
  };

  @override
  String toString() =>
      'BtAdapterState(present: $present, powered: $powered, '
      'pairable: $pairable, connectable: $connectable, blocked: $blocked, '
      'address: $address, detail: $detail)';
}

/// Lee y prepara el adaptador Bluetooth local.
///
/// Es una integración de sistema: ejecuta `bluetoothctl`, `btmgmt` y
/// `hciconfig` sin shell y nunca lanza. `ensureReady` es best-effort porque
/// `btmgmt connectable on` requiere privilegios; si no puede, devuelve el
/// estado real para que la capa superior lo explique.
abstract interface class IBtAdapter {
  /// Consulta el estado sin modificar el adaptador.
  Future<BtAdapterState> read();

  /// Enciende (si [powerOn]), deja connectable y devuelve el estado real.
  ///
  /// No toca `pairable` ni `discoverable`: eso queda para la ventana de pareo
  /// explícita. Con [powerOn] en `false` (puente pasivo) igual reafirma
  /// connectable si el adaptador ya está encendido, porque sin page scan el
  /// RFCOMM entrante falla con `EHOSTUNREACH`.
  Future<BtAdapterState> ensureReady({bool powerOn = true});
}

/// Implementación con las herramientas estándar de BlueZ/Linux.
final class BtAdapter implements IBtAdapter {
  BtAdapter({
    IProcessRunner? runner,
    this.bluetoothctl = 'bluetoothctl',
    this.btmgmt = 'btmgmt',
    this.hciconfig = 'hciconfig',
    this.rfkillRoot = '/sys/class/rfkill',
    this.commandTimeout = const Duration(seconds: 3),
    IAppLogger logger = const NoopAppLogger(),
  }) : _runner = runner ?? ProcessRunner(),
       _logger = logger;

  final IProcessRunner _runner;
  final IAppLogger _logger;

  /// Binarios de BlueZ/Linux; configurables para entornos no estándar.
  final String bluetoothctl;
  final String btmgmt;
  final String hciconfig;
  final String rfkillRoot;

  /// Tope para cada comando, para que un BlueZ colgado no bloquee el pareo.
  final Duration commandTimeout;

  static const String notReadyCode = 'trust_bt_adapter_not_ready';

  @override
  Future<BtAdapterState> read() async {
    final blocked = await _rfkillBlocked();
    final show = await _run(bluetoothctl, const <String>['show']);
    // `btmgmt info` se cuelga en algunos escritorios con rfkill y no puede
    // cambiar nada sin privilegios. Solo se consulta como root (Pi/daemon);
    // en escritorio se usa `hciconfig` como fuente de page scan.
    final mgmt = await _isRoot()
        ? await _run(btmgmt, const <String>['info'])
        : null;
    // `hciconfig` es el fallback cuando bluetoothctl no existe, cuando btmgmt
    // no puede leer (usuario sin privilegios) o cuando no reporta settings.
    final hci = (show == null || !(mgmt?.isSuccess ?? false))
        ? await _run(hciconfig, const <String>['hci0'])
        : null;
    return parse(
      show: show?.stdout ?? '',
      showOk: show?.isSuccess ?? false,
      mgmt: mgmt?.stdout ?? '',
      mgmtOk: mgmt?.isSuccess ?? false,
      hci: hci?.stdout ?? '',
      blocked: blocked,
    );
  }

  @override
  Future<BtAdapterState> ensureReady({bool powerOn = true}) async {
    var state = await read();
    if (!state.present || state.blocked) {
      // Sin adaptador o con rfkill no hay nada que encender sin privilegios.
      return state;
    }

    if (!state.powered) {
      if (!powerOn) return state;
      await _run(bluetoothctl, const <String>['power', 'on']);
    }
    if (!state.connectable) {
      // `bluetoothctl` no expone connectable en todas las versiones; btmgmt
      // es la vía de BlueZ moderna (solo root) y hciconfig el fallback.
      if (await _isRoot()) {
        final mgmt = await _run(btmgmt, const <String>['connectable', 'on']);
        if (mgmt == null || !mgmt.isSuccess) {
          await _run(hciconfig, const <String>['hci0', 'pscan']);
        }
      } else {
        await _run(hciconfig, const <String>['hci0', 'pscan']);
      }
    }

    state = await read();
    if (!state.ready) {
      _logger.warning(
        notReadyCode,
        'El adaptador Bluetooth no quedó listo para el canal de confianza.',
        data: state.toMap(),
      );
    }
    return state;
  }

  /// Parsea la salida de las tres herramientas. Es pura y testeable.
  static BtAdapterState parse({
    required String show,
    required bool showOk,
    required String mgmt,
    required bool mgmtOk,
    required String hci,
    required bool blocked,
  }) {
    final address =
        _controllerAddress.firstMatch(show)?.group(1) ??
        _bdAddress.firstMatch(hci)?.group(1);

    final hasShow = showOk && show.trim().isNotEmpty;
    final hasHci = hci.trim().isNotEmpty;
    final present =
        address != null ||
        hasShow ||
        hasHci ||
        (mgmtOk && _hasToken(mgmt, 'hci0'));

    final bool powered;
    final showPowered = _yes(show, 'Powered');
    if (showPowered != null) {
      powered = showPowered;
    } else if (mgmtOk && _hasCurrentSettings(mgmt)) {
      powered = _hasToken(_currentSettings(mgmt), 'powered');
    } else {
      powered = _hasToken(hci, 'UP');
    }
    final pairable = _yes(show, 'Pairable') ?? false;

    // btmgmt es autoritativo cuando responde: si no lista `connectable`,
    // BlueZ cerró el page scan aunque `hciconfig` muestre PSCAN por caché.
    final bool connectable;
    if (mgmtOk && _hasCurrentSettings(mgmt)) {
      connectable = _hasToken(_currentSettings(mgmt), 'connectable');
    } else {
      connectable = _hasToken(hci, 'PSCAN');
    }

    final detail =
        'powered=$powered pairable=$pairable connectable=$connectable '
        'blocked=$blocked';

    return BtAdapterState(
      present: present,
      powered: powered || false,
      pairable: pairable,
      connectable: connectable,
      blocked: blocked,
      address: address,
      detail: detail,
    );
  }

  static bool? _yes(String text, String field) {
    final match = RegExp(
      '^\\s*$field:\\s*(\\w+)',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    if (match == null) return null;
    return match.group(1)?.toLowerCase() == 'yes';
  }

  static bool _hasCurrentSettings(String text) =>
      _currentSettings(text).trim().isNotEmpty;

  static String _currentSettings(String text) {
    final match = RegExp(
      r'^\s*current settings:\s*(.*)$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    return match?.group(1) ?? '';
  }

  static bool _hasToken(String text, String token) {
    return RegExp(
      '\\b${RegExp.escape(token)}\\b',
      caseSensitive: false,
    ).hasMatch(text);
  }

  Future<CommandResult?> _run(String executable, List<String> arguments) async {
    try {
      return await _runner.run(executable, arguments).timeout(commandTimeout);
    } on TimeoutException {
      return null;
    } on Object {
      return null;
    }
  }

  bool? _root;

  /// UID efectivo 0, leído de `/proc/self/status` sin lanzar procesos.
  ///
  /// `btmgmt` necesita privilegios; en un escritorio normal se omite para no
  /// dejarlo colgado con el adaptador bloqueado.
  Future<bool> _isRoot() async {
    final cached = _root;
    if (cached != null) return cached;
    var isRoot = false;
    try {
      final status = await File('/proc/self/status').readAsString();
      for (final line in status.split('\n')) {
        if (!line.startsWith('Uid:')) continue;
        final fields = line.split(RegExp(r'\s+'));
        isRoot = fields.length >= 3 && fields[2] == '0';
        break;
      }
    } on Object {
      isRoot = false;
    }
    _root = isRoot;
    return isRoot;
  }

  /// `true` si algún rfkill de tipo Bluetooth está bloqueado por soft/hard.
  Future<bool> _rfkillBlocked() async {
    try {
      final entries = await Directory(rfkillRoot).list().toList();
      for (final entry in entries) {
        final type = await _readText('${entry.path}/type');
        if (type?.trim().toLowerCase() != 'bluetooth') continue;
        final soft = await _readText('${entry.path}/soft');
        final hard = await _readText('${entry.path}/hard');
        if (soft?.trim() == '1' || hard?.trim() == '1') return true;
      }
    } on Object {
      // Sin sysfs legible no se puede afirmar que haya bloqueo.
    }
    return false;
  }

  Future<String?> _readText(String path) async {
    try {
      return await File(path).readAsString();
    } on Object {
      return null;
    }
  }

  static final RegExp _controllerAddress = RegExp(
    r'Controller\s+([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})',
  );

  static final RegExp _bdAddress = RegExp(
    r'BD Address:\s*([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})',
  );
}
