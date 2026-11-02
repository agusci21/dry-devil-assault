import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/router_admin/i_router_gateway_source.dart';

/// Lee el gateway IPv4 por defecto con `ip route`.
final class RouterGatewaySource implements IRouterGatewaySource {
  RouterGatewaySource({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  final IProcessRunner _processRunner;

  @override
  Future<String?> defaultGateway() async {
    try {
      final result = await _processRunner.run('ip', [
        '-4',
        'route',
        'show',
        'default',
      ]);
      if (!result.isSuccess) return null;
      final match = RegExp(r'default\s+via\s+(\d{1,3}(?:\.\d{1,3}){3})')
          .firstMatch(result.stdout);
      return match?.group(1);
    } catch (_) {
      return null;
    }
  }
}
