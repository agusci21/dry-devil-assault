import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

sealed class RestoreManagedInterfaceOutput {
  const RestoreManagedInterfaceOutput();
}

final class RestoreManagedInterfaceSuccess
    extends RestoreManagedInterfaceOutput {
  const RestoreManagedInterfaceSuccess(this.result);

  final InterfaceRestoreResult result;
}

final class RestoreManagedInterfaceFailed
    extends RestoreManagedInterfaceOutput {
  const RestoreManagedInterfaceFailed(this.error);

  final AppError error;
}
