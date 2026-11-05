import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

/// Result of generating and persisting fresh hotspot credentials.
sealed class RegenerateCredentialsOutput {
  const RegenerateCredentialsOutput();
}

final class RegenerateCredentialsSuccess extends RegenerateCredentialsOutput {
  const RegenerateCredentialsSuccess(this.config);

  final HotspotConfig config;
}

final class RegenerateCredentialsFailed extends RegenerateCredentialsOutput {
  const RegenerateCredentialsFailed(this.error);

  final AppError error;
}
