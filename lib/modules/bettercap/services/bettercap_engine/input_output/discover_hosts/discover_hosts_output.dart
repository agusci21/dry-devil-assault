import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';

/// Resultado de un descubrimiento activo de hosts.
sealed class DiscoverBettercapHostsOutput {
  const DiscoverBettercapHostsOutput();
}

final class DiscoverBettercapHostsSuccess extends DiscoverBettercapHostsOutput {
  const DiscoverBettercapHostsSuccess(this.report);

  /// Hosts encontrados y si la espera se canceló.
  final BettercapDiscoveryReport report;
}

final class DiscoverBettercapHostsFailed extends DiscoverBettercapHostsOutput {
  const DiscoverBettercapHostsFailed(this.error);

  final AppError error;
}
