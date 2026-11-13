import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';

/// Result of probing the DoS capabilities.
sealed class CheckDosCapabilitiesOutput {
  const CheckDosCapabilitiesOutput();
}

final class CheckDosCapabilitiesSuccess extends CheckDosCapabilitiesOutput {
  const CheckDosCapabilitiesSuccess(this.capabilities);

  final DosCapabilities capabilities;
}

final class CheckDosCapabilitiesFailed extends CheckDosCapabilitiesOutput {
  const CheckDosCapabilitiesFailed(this.error);

  final AppError error;
}
