import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Resultado de aprovisionar la API de control remoto.
sealed class ProvisionRemoteOutput extends Equatable {
  const ProvisionRemoteOutput();
}

/// La configuración se persistió correctamente.
final class ProvisionRemoteSuccess extends ProvisionRemoteOutput {
  const ProvisionRemoteSuccess({
    required this.config,
    required this.tokenGenerated,
  });

  /// Configuración efectiva, incluido el token resultante.
  final RemoteAccessConfig config;

  /// Si se generó un token nuevo durante esta provisión.
  final bool tokenGenerated;

  @override
  List<Object?> get props => [config, tokenGenerated];
}

/// La provisión falló; [error] ya está normalizado.
final class ProvisionRemoteFailed extends ProvisionRemoteOutput {
  const ProvisionRemoteFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
