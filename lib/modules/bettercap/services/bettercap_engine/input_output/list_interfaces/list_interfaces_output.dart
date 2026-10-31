import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

/// Resultado de listar las interfaces de red disponibles.
sealed class ListBettercapInterfacesOutput {
  const ListBettercapInterfacesOutput();
}

final class ListBettercapInterfacesSuccess
    extends ListBettercapInterfacesOutput {
  const ListBettercapInterfacesSuccess(this.interfaces);

  /// Interfaces no loopback con IPv4.
  final List<BettercapInterface> interfaces;
}

final class ListBettercapInterfacesFailed
    extends ListBettercapInterfacesOutput {
  const ListBettercapInterfacesFailed(this.error);

  final AppError error;
}
