import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';

/// Descubre bridges OpenVAS accesibles en la LAN del equipo.
abstract interface class IGvmServerDiscovery {
  /// Sondea loopback y la subred /24 de la interfaz por defecto.
  ///
  /// [timeout] es el tiempo máximo del connect TCP por host. Los servers se
  /// devuelven con loopback primero y luego por IPv4 ascendente.
  Future<Result<List<GvmServer>>> discover({
    Duration timeout = const Duration(milliseconds: 250),
  });
}
