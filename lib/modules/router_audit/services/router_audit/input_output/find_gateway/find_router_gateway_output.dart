import 'package:dry_devil/core/errors/app_error.dart';

/// Salida de la detección del gateway.
sealed class FindRouterGatewayOutput {
  const FindRouterGatewayOutput();
}

final class FindRouterGatewaySuccess extends FindRouterGatewayOutput {
  const FindRouterGatewaySuccess(this.gateway);

  final String gateway;
}

final class FindRouterGatewayFailed extends FindRouterGatewayOutput {
  const FindRouterGatewayFailed(this.error);

  final AppError error;
}
