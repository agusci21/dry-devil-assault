import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Resultado de refrescar la lista de hosts.
sealed class RefreshBettercapHostsOutput {
  const RefreshBettercapHostsOutput();
}

final class RefreshBettercapHostsSuccess extends RefreshBettercapHostsOutput {
  const RefreshBettercapHostsSuccess(this.hosts);

  /// Hosts ordenados y acotados por el repositorio.
  final List<BettercapHost> hosts;
}

final class RefreshBettercapHostsFailed extends RefreshBettercapHostsOutput {
  const RefreshBettercapHostsFailed(this.error);

  final AppError error;
}
