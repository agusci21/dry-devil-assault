import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

sealed class ListWirelessInterfacesOutput {
  const ListWirelessInterfacesOutput();
}

final class ListWirelessInterfacesSuccess
    extends ListWirelessInterfacesOutput {
  const ListWirelessInterfacesSuccess(this.interfaces);

  final List<WirelessInterface> interfaces;
}

final class ListWirelessInterfacesFailed extends ListWirelessInterfacesOutput {
  const ListWirelessInterfacesFailed(this.error);

  final AppError error;
}
