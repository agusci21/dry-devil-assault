// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `IDeviceIdentity` puro sobre `dart:io`.
//
// Lo usa el daemon headless (`dart compile exe`), que no puede depender de
// Flutter ni de `path_provider`. El kiosco sigue usando `DeviceIdentity`.
//
// El `deviceId` es un valor aleatorio de 16 bytes (32 caracteres hex en
// minúsculas) generado una sola vez y persistido en `<rootPath>/device_id`
// con permisos `0600`.
import 'dart:io';
import 'dart:math';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/integrations/device/i_device_identity.dart';

/// [IDeviceIdentity] rooted at [rootPath], built only on `dart:io`.
final class DirectoryDeviceIdentity implements IDeviceIdentity {
  DirectoryDeviceIdentity({
    required this.rootPath,
    Random? random,
    String? label,
  }) : _random = random ?? Random.secure(),
       _label = label;

  /// Raíz de datos de la app; el id vive en `<rootPath>/device_id`.
  final String rootPath;

  final Random _random;
  final String? _label;
  Future<String>? _cached;

  static const String fileName = 'device_id';

  /// Variable de entorno para configurar la etiqueta sin tocar código.
  static const String labelEnvironmentKey = 'DRY_DEVIL_DEVICE_LABEL';

  /// 16 bytes aleatorios expresados como 32 caracteres hex.
  static const int idLength = 32;

  @override
  Future<String> deviceId() {
    final cached = _cached;
    if (cached != null) return cached;
    final future = _loadOrCreate();
    _cached = future;
    return future;
  }

  @override
  Future<String> hostname() async {
    try {
      return Platform.localHostname.trim();
    } catch (_) {
      return '';
    }
  }

  @override
  Future<String> deviceLabel() async {
    final configured = (_label ?? _environmentLabel()).trim();
    if (configured.isNotEmpty) return configured;
    final host = await hostname();
    return host.isEmpty ? AppConstants.appName : host;
  }

  String _environmentLabel() {
    try {
      return Platform.environment[labelEnvironmentKey] ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<String> _loadOrCreate() async {
    final root = Directory(rootPath);
    await root.create(recursive: true);
    final file = File('${root.path}/$fileName');
    try {
      final existing = (await file.readAsString()).trim().toLowerCase();
      if (_isValid(existing)) return existing;
    } catch (_) {
      // Archivo ausente o ilegible: se genera y se persiste uno nuevo.
    }

    final id = _generate();
    await file.parent.create(recursive: true);
    await file.writeAsString(id, flush: true);
    await _chmod0600(file.path);
    return id;
  }

  String _generate() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  bool _isValid(String value) =>
      value.length == idLength && RegExp(r'^[0-9a-f]+$').hasMatch(value);

  static Future<void> _chmod0600(String path) async {
    final result = await Process.run('chmod', <String>['600', path]);
    if (result.exitCode != 0) {
      throw FileSystemException('chmod 0600 failed', path);
    }
  }
}
