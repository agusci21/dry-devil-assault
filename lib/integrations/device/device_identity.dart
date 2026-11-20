import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/integrations/device/i_device_identity.dart';

/// [IDeviceIdentity] respaldado por el directorio de soporte de la aplicación.
///
/// Igual que `HashcatFiles`, el resolver es inyectable y cae en
/// [Directory.systemTemp] cuando el plugin de `path_provider` no está
/// disponible (tests). No se hardcodea usuario ni ruta.
final class DeviceIdentity implements IDeviceIdentity {
  DeviceIdentity({
    Future<Directory> Function()? directoryResolver,
    Random? random,
    String? label,
  }) : _directoryResolver = directoryResolver,
       _random = random ?? Random.secure(),
       _label = label;

  static const String fileName = 'device_id';

  /// Variable de entorno para configurar la etiqueta sin tocar código.
  static const String labelEnvironmentKey = 'DRY_DEVIL_DEVICE_LABEL';

  /// 16 bytes aleatorios expresados como 32 caracteres hex.
  static const int idLength = 32;

  final Future<Directory> Function()? _directoryResolver;
  final Random _random;
  final String? _label;
  Future<String>? _cached;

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
    final file = File('${(await _root()).path}/$fileName');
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

  Future<Directory> _root() async {
    final root = Directory(await _resolveRootPath(_directoryResolver));
    await root.create(recursive: true);
    return root;
  }

  /// Raíz de datos de la app (`<soporte>/dry_devil`).
  ///
  /// Es la misma que usa la identidad de dispositivo y la identidad de
  /// confianza. Si `path_provider` no está disponible (tests), cae en
  /// [Directory.systemTemp].
  static Future<String> appDataRootPath() => _resolveRootPath(null);

  static Future<String> _resolveRootPath(
    Future<Directory> Function()? directoryResolver,
  ) async {
    Directory base;
    try {
      base = await (directoryResolver ?? getApplicationSupportDirectory)();
    } catch (_) {
      base = Directory.systemTemp;
    }
    return '${base.path}/dry_devil';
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
