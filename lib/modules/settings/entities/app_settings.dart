import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';

/// Operator-configurable application settings.
///
/// The entity is persisted as a JSON-like map so unknown keys from newer
/// schemas are ignored instead of breaking the boot.
final class AppSettings extends Equatable {
  const AppSettings({
    this.logDirectory,
    this.logLevel = AppLogLevel.info,
    this.debugHttpEnabled = false,
    this.debugHttpPort = defaultDebugHttpPort,
    this.bettercapNmapAssistLevel = NmapAssistLevel.defaultLevel,
  });

  /// Version written into every persisted document.
  static const int schemaVersion = 1;

  /// Port used when the stored value is missing or invalid.
  static const int defaultDebugHttpPort = 80;

  /// Settings used when nothing has been persisted yet.
  static const AppSettings defaults = AppSettings();

  /// Directory for log files; `null` means the platform default.
  ///
  /// An empty or whitespace-only value is normalized to `null` while parsing.
  final String? logDirectory;

  final AppLogLevel logLevel;

  final bool debugHttpEnabled;

  /// Port for the debug HTTP listener.
  ///
  /// Persisted values are accepted only as an actual [int] in `1..65535`;
  /// numeric strings are deliberately rejected so the store keeps types
  /// strict. Invalid values fall back to [defaultDebugHttpPort].
  final int debugHttpPort;

  /// How much Nmap assistance the Bettercap module may use.
  ///
  /// Persisted values are accepted only as an actual [int] mapping to a
  /// [NmapAssistLevel]; anything else falls back to
  /// [NmapAssistLevel.defaultLevel].
  final NmapAssistLevel bettercapNmapAssistLevel;

  AppSettings copyWith({
    String? logDirectory,
    bool clearLogDirectory = false,
    AppLogLevel? logLevel,
    bool? debugHttpEnabled,
    int? debugHttpPort,
    NmapAssistLevel? bettercapNmapAssistLevel,
  }) {
    return AppSettings(
      logDirectory: clearLogDirectory
          ? null
          : (logDirectory ?? this.logDirectory),
      logLevel: logLevel ?? this.logLevel,
      debugHttpEnabled: debugHttpEnabled ?? this.debugHttpEnabled,
      debugHttpPort: debugHttpPort ?? this.debugHttpPort,
      bettercapNmapAssistLevel:
          bettercapNmapAssistLevel ?? this.bettercapNmapAssistLevel,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'schemaVersion': schemaVersion,
      if (logDirectory != null) 'logDirectory': logDirectory,
      'logLevel': logLevel.name,
      'debugHttpEnabled': debugHttpEnabled,
      'debugHttpPort': debugHttpPort,
      'bettercapNmapAssistLevel': bettercapNmapAssistLevel.value,
    };
  }

  /// Parses a persisted document tolerantly.
  ///
  /// Never throws: non-map values and wrong field types fall back to
  /// [defaults] (or the field default) so a corrupt box cannot block the app.
  /// `schemaVersion` is intentionally ignored while reading.
  factory AppSettings.fromMap(Object? raw) {
    if (raw is! Map) return defaults;

    final map = <String, Object?>{
      for (final entry in raw.entries) '${entry.key}': entry.value,
    };

    final rawLogDirectory = map['logDirectory'];
    final logDirectory =
        rawLogDirectory is String && rawLogDirectory.trim().isNotEmpty
        ? rawLogDirectory.trim()
        : null;

    final rawLogLevel = map['logLevel'];
    final logLevel = AppLogLevel.fromName(
      rawLogLevel is String ? rawLogLevel : null,
    );

    final rawDebugHttpEnabled = map['debugHttpEnabled'];
    final debugHttpEnabled = rawDebugHttpEnabled is bool && rawDebugHttpEnabled;

    final rawDebugHttpPort = map['debugHttpPort'];
    final debugHttpPort =
        rawDebugHttpPort is int &&
            rawDebugHttpPort >= 1 &&
            rawDebugHttpPort <= 65535
        ? rawDebugHttpPort
        : defaultDebugHttpPort;

    final rawNmapAssistLevel = map['bettercapNmapAssistLevel'];
    final bettercapNmapAssistLevel = NmapAssistLevel.fromValue(
      rawNmapAssistLevel is int ? rawNmapAssistLevel : null,
    );

    return AppSettings(
      logDirectory: logDirectory,
      logLevel: logLevel,
      debugHttpEnabled: debugHttpEnabled,
      debugHttpPort: debugHttpPort,
      bettercapNmapAssistLevel: bettercapNmapAssistLevel,
    );
  }

  @override
  List<Object?> get props => [
    logDirectory,
    logLevel,
    debugHttpEnabled,
    debugHttpPort,
    bettercapNmapAssistLevel,
  ];
}
