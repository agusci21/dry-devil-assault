import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Remote control API configuration exposed to the UI and control server.
///
/// This is a projection of [AppSettings]; the token is kept verbatim so callers
/// can display whether one exists without generating secrets implicitly.
final class RemoteAccessConfig extends Equatable {
  const RemoteAccessConfig({
    this.enabled = false,
    this.httpsEnabled = false,
    this.authEnabled = true,
    this.token = '',
    this.httpPort = AppSettings.defaultRemoteHttpPort,
    this.httpsPort = AppSettings.defaultRemoteHttpsPort,
  });

  /// Builds the projection from the persisted application settings.
  factory RemoteAccessConfig.fromSettings(AppSettings settings) {
    return RemoteAccessConfig(
      enabled: settings.remoteApiEnabled,
      httpsEnabled: settings.remoteHttpsEnabled,
      authEnabled: settings.remoteAuthEnabled,
      token: settings.remoteApiToken,
      httpPort: settings.remoteHttpPort,
      httpsPort: settings.remoteHttpsPort,
    );
  }

  final bool enabled;
  final bool httpsEnabled;
  final bool authEnabled;

  /// Stored bearer token; may be empty when it still has to be generated.
  final String token;

  final int httpPort;
  final int httpsPort;

  /// Whether a non-blank token is already stored.
  bool get hasToken => token.trim().isNotEmpty;

  /// Token to use by default; empty values are resolved by the caller.
  ///
  /// It never generates a secret: token generation belongs to the service so
  /// parsing and projection stay pure.
  String get effectiveToken => token;

  RemoteAccessConfig copyWith({
    bool? enabled,
    bool? httpsEnabled,
    bool? authEnabled,
    String? token,
    int? httpPort,
    int? httpsPort,
  }) {
    return RemoteAccessConfig(
      enabled: enabled ?? this.enabled,
      httpsEnabled: httpsEnabled ?? this.httpsEnabled,
      authEnabled: authEnabled ?? this.authEnabled,
      token: token ?? this.token,
      httpPort: httpPort ?? this.httpPort,
      httpsPort: httpsPort ?? this.httpsPort,
    );
  }

  /// Writes this configuration onto [settings], preserving unrelated fields.
  AppSettings applyTo(AppSettings settings) {
    return settings.copyWith(
      remoteApiEnabled: enabled,
      remoteHttpsEnabled: httpsEnabled,
      remoteAuthEnabled: authEnabled,
      remoteApiToken: token,
      remoteHttpPort: httpPort,
      remoteHttpsPort: httpsPort,
    );
  }

  @override
  List<Object?> get props => [
    enabled,
    httpsEnabled,
    authEnabled,
    token,
    httpPort,
    httpsPort,
  ];
}
