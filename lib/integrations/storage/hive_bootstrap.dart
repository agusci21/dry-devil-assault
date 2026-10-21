import 'package:hive_flutter/hive_flutter.dart';

/// Bootstraps the Hive persistence layer.
///
/// Hive is the app's local (NoSQL) store for scan results, captured
/// handshakes, settings, etc. Each feature that persists data registers and
/// opens its own box; this helper only initialises the storage directory.
abstract final class HiveBootstrap {
  static void init(String path) {
    Hive.init(path);
  }
}
