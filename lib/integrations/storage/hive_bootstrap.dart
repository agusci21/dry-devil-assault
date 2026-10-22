import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

/// Bootstraps the Hive persistence layer.
///
/// Hive is the app's local (NoSQL) store for scan results, captured
/// handshakes, settings, etc. Each feature that persists data registers and
/// opens its own box; this helper only initialises the storage directory.
abstract final class HiveBootstrap {
  static void init(String path) {
    Hive.init(path);
  }

  /// Initialises Hive in the platform application-support directory.
  ///
  /// Widget tests do not have the path_provider plugin, so they fall back to
  /// the system temporary directory and still exercise the boot path.
  static Future<void> initForApp({
    Future<Directory> Function()? directoryResolver,
  }) async {
    try {
      final directory =
          await (directoryResolver ?? getApplicationSupportDirectory)();
      init(directory.path);
    } catch (_) {
      init(Directory.systemTemp.path);
    }
  }
}
