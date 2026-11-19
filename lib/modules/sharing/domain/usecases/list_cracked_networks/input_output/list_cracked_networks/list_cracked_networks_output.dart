import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';

/// Resultado de `ListCrackedNetworks`.
sealed class ListCrackedNetworksOutput {
  const ListCrackedNetworksOutput();
}

final class ListCrackedNetworksSuccess extends ListCrackedNetworksOutput {
  const ListCrackedNetworksSuccess(this.networks);

  final List<CrackedNetwork> networks;
}

final class ListCrackedNetworksFailed extends ListCrackedNetworksOutput {
  const ListCrackedNetworksFailed(this.error);

  final AppError error;
}
