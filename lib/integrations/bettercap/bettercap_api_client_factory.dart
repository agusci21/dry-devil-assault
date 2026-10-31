import 'package:dry_devil/integrations/bettercap/bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';

/// Crea [IBettercapApiClient] con la configuración por defecto del spec.
///
/// Los timeouts quedan expuestos para que los tests de capas superiores puedan
/// inyectar una factory con valores cortos sin tocar la implementación.
final class BettercapApiClientFactory implements IBettercapApiClientFactory {
  const BettercapApiClientFactory({
    this.connectionTimeout = const Duration(seconds: 2),
    this.getTimeout = const Duration(seconds: 5),
    this.commandTimeout = const Duration(seconds: 10),
    this.proxyTimeout = const Duration(seconds: 20),
    this.maxResponseBytes = BettercapApiClient.defaultMaxResponseBytes,
  });

  final Duration connectionTimeout;
  final Duration getTimeout;
  final Duration commandTimeout;
  final Duration proxyTimeout;
  final int maxResponseBytes;

  @override
  IBettercapApiClient create({
    required int port,
    required String username,
    required String password,
  }) {
    return BettercapApiClient(
      port: port,
      username: username,
      password: password,
      connectionTimeout: connectionTimeout,
      getTimeout: getTimeout,
      commandTimeout: commandTimeout,
      proxyTimeout: proxyTimeout,
      maxResponseBytes: maxResponseBytes,
    );
  }
}
