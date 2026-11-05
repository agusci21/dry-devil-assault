import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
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
    this.remoteApiEnabled = false,
    this.remoteHttpsEnabled = false,
    this.remoteAuthEnabled = true,
    this.remoteApiToken = '',
    this.remoteHttpPort = defaultRemoteHttpPort,
    this.remoteHttpsPort = defaultRemoteHttpsPort,
    this.bettercapNmapAssistLevel = NmapAssistLevel.defaultLevel,
    this.openvasEndpoint,
  });

  /// Version written into every persisted document.
  static const int schemaVersion = 1;

  /// Port used when the stored value is missing or invalid.
  static const int defaultDebugHttpPort = 80;

  /// Port used by the remote control API over plain HTTP.
  static const int defaultRemoteHttpPort = 8766;

  /// Port used by the remote control API over HTTPS.
  static const int defaultRemoteHttpsPort = 8767;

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

  /// Whether the remote control API listener is enabled.
  final bool remoteApiEnabled;

  /// Whether the remote control API is served over HTTPS.
  final bool remoteHttpsEnabled;

  /// Whether the remote control API requires the bearer token.
  final bool remoteAuthEnabled;

  /// Bearer token for the remote control API.
  ///
  /// An empty value means "generate one on startup"; the generation itself is
  /// a service concern, never a parsing side effect.
  final String remoteApiToken;

  /// Plain HTTP port for the remote control API.
  ///
  /// Accepted only as an actual [int] in `1..65535`; anything else falls back
  /// to [defaultRemoteHttpPort].
  final int remoteHttpPort;

  /// HTTPS port for the remote control API.
  ///
  /// Accepted only as an actual [int] in `1..65535`; anything else falls back
  /// to [defaultRemoteHttpsPort].
  final int remoteHttpsPort;

  /// How much Nmap assistance the Bettercap module may use.
  ///
  /// Persisted values are accepted only as an actual [int] mapping to a
  /// [NmapAssistLevel]; anything else falls back to
  /// [NmapAssistLevel.defaultLevel].
  final NmapAssistLevel bettercapNmapAssistLevel;

  /// Endpoint OpenVAS elegido por el operador; `null` si aún no eligió uno.
  ///
  /// El bridge no usa autenticación, así que aquí no se persiste ningún
  /// secreto.
  final OpenVasEndpoint? openvasEndpoint;

  AppSettings copyWith({
    String? logDirectory,
    bool clearLogDirectory = false,
    AppLogLevel? logLevel,
    bool? debugHttpEnabled,
    int? debugHttpPort,
    bool? remoteApiEnabled,
    bool? remoteHttpsEnabled,
    bool? remoteAuthEnabled,
    String? remoteApiToken,
    int? remoteHttpPort,
    int? remoteHttpsPort,
    NmapAssistLevel? bettercapNmapAssistLevel,
    OpenVasEndpoint? openvasEndpoint,
    bool clearOpenvasEndpoint = false,
  }) {
    return AppSettings(
      logDirectory: clearLogDirectory
          ? null
          : (logDirectory ?? this.logDirectory),
      logLevel: logLevel ?? this.logLevel,
      debugHttpEnabled: debugHttpEnabled ?? this.debugHttpEnabled,
      debugHttpPort: debugHttpPort ?? this.debugHttpPort,
      remoteApiEnabled: remoteApiEnabled ?? this.remoteApiEnabled,
      remoteHttpsEnabled: remoteHttpsEnabled ?? this.remoteHttpsEnabled,
      remoteAuthEnabled: remoteAuthEnabled ?? this.remoteAuthEnabled,
      remoteApiToken: remoteApiToken ?? this.remoteApiToken,
      remoteHttpPort: remoteHttpPort ?? this.remoteHttpPort,
      remoteHttpsPort: remoteHttpsPort ?? this.remoteHttpsPort,
      bettercapNmapAssistLevel:
          bettercapNmapAssistLevel ?? this.bettercapNmapAssistLevel,
      openvasEndpoint: clearOpenvasEndpoint
          ? null
          : (openvasEndpoint ?? this.openvasEndpoint),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'schemaVersion': schemaVersion,
      if (logDirectory != null) 'logDirectory': logDirectory,
      'logLevel': logLevel.name,
      'debugHttpEnabled': debugHttpEnabled,
      'debugHttpPort': debugHttpPort,
      'remoteApiEnabled': remoteApiEnabled,
      'remoteHttpsEnabled': remoteHttpsEnabled,
      'remoteAuthEnabled': remoteAuthEnabled,
      'remoteApiToken': remoteApiToken,
      'remoteHttpPort': remoteHttpPort,
      'remoteHttpsPort': remoteHttpsPort,
      'bettercapNmapAssistLevel': bettercapNmapAssistLevel.value,
      if (openvasEndpoint != null) 'openvasEndpoint': openvasEndpoint!.toMap(),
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

    final rawRemoteApiEnabled = map['remoteApiEnabled'];
    final remoteApiEnabled = rawRemoteApiEnabled is bool && rawRemoteApiEnabled;

    final rawRemoteHttpsEnabled = map['remoteHttpsEnabled'];
    final remoteHttpsEnabled =
        rawRemoteHttpsEnabled is bool && rawRemoteHttpsEnabled;

    // Absent or invalid keeps authentication enabled: the safe default.
    final rawRemoteAuthEnabled = map['remoteAuthEnabled'];
    final remoteAuthEnabled = rawRemoteAuthEnabled is bool
        ? rawRemoteAuthEnabled
        : true;

    final rawRemoteApiToken = map['remoteApiToken'];
    final remoteApiToken = rawRemoteApiToken is String ? rawRemoteApiToken : '';

    final remoteHttpPort = _parsePort(
      map['remoteHttpPort'],
      defaultRemoteHttpPort,
    );
    final remoteHttpsPort = _parsePort(
      map['remoteHttpsPort'],
      defaultRemoteHttpsPort,
    );

    final rawNmapAssistLevel = map['bettercapNmapAssistLevel'];
    final bettercapNmapAssistLevel = NmapAssistLevel.fromValue(
      rawNmapAssistLevel is int ? rawNmapAssistLevel : null,
    );

    // Ausente o inválido se normaliza a `null`: no se elige un endpoint por
    // el operador.
    final openvasEndpoint = OpenVasEndpoint.fromMap(map['openvasEndpoint']);

    return AppSettings(
      logDirectory: logDirectory,
      logLevel: logLevel,
      debugHttpEnabled: debugHttpEnabled,
      debugHttpPort: debugHttpPort,
      remoteApiEnabled: remoteApiEnabled,
      remoteHttpsEnabled: remoteHttpsEnabled,
      remoteAuthEnabled: remoteAuthEnabled,
      remoteApiToken: remoteApiToken,
      remoteHttpPort: remoteHttpPort,
      remoteHttpsPort: remoteHttpsPort,
      bettercapNmapAssistLevel: bettercapNmapAssistLevel,
      openvasEndpoint: openvasEndpoint,
    );
  }

  /// Parses a port strictly: only an actual [int] in `1..65535` is accepted.
  static int _parsePort(Object? raw, int fallback) {
    return raw is int && raw >= 1 && raw <= 65535 ? raw : fallback;
  }

  @override
  List<Object?> get props => [
    logDirectory,
    logLevel,
    debugHttpEnabled,
    debugHttpPort,
    remoteApiEnabled,
    remoteHttpsEnabled,
    remoteAuthEnabled,
    remoteApiToken,
    remoteHttpPort,
    remoteHttpsPort,
    bettercapNmapAssistLevel,
    openvasEndpoint,
  ];
}
