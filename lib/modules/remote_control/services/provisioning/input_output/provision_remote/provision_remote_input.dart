import 'package:equatable/equatable.dart';

/// Entrada de [IRemoteProvisioningService.provision].
final class ProvisionRemoteInput extends Equatable {
  const ProvisionRemoteInput({this.enabled});

  /// Si la API por WiFi debe quedar activada tras la provisión.
  ///
  /// `null` deja la configuración intacta: solo se lee (por ejemplo para
  /// imprimir el token sin desactivar la API por accidente).
  final bool? enabled;

  @override
  List<Object?> get props => [enabled];
}
