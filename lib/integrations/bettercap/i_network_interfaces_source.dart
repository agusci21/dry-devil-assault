import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

/// Fuente de interfaces de red con IPv4 para el motor Bettercap.
abstract interface class INetworkInterfacesSource {
  /// Lista las interfaces no loopback con IPv4, su MAC y flags habituales.
  Future<Result<List<BettercapInterface>>> list();
}
