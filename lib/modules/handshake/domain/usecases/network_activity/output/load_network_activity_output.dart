import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/network_activity.dart';

/// Índice de actividad por red, con dos vistas del mismo cálculo.
///
/// [byBssid] y [bySsid] comparten la misma instancia de [NetworkActivity] para
/// una red conocida por ambos datos. Una red capturada una vez con BSSID y otra
/// vez solo con SSID puede aparecer como dos entradas: sin BSSID no hay forma
/// fiable de saber que es la misma (limitación documentada en el caso de uso).
final class NetworkActivityIndex {
  const NetworkActivityIndex({
    this.byBssid = const {},
    this.bySsid = const {},
  });

  /// Actividad por BSSID normalizado.
  final Map<String, NetworkActivity> byBssid;

  /// Actividad por SSID normalizado (clave en minúsculas).
  final Map<String, NetworkActivity> bySsid;

  bool get isEmpty => byBssid.isEmpty && bySsid.isEmpty;

  /// Busca la actividad de una red: primero por BSSID y luego por SSID.
  ///
  /// Devuelve `null` si no hay actividad registrada para esa identidad.
  NetworkActivity? find({String? bssid, String? ssid}) {
    final bssidKey = normalizeBssid(bssid);
    if (bssidKey != null) {
      final byBssidHit = byBssid[bssidKey];
      if (byBssidHit != null) return byBssidHit;
    }
    final ssidKey = normalizeSsid(ssid);
    if (ssidKey != null) return bySsid[ssidKey];
    return null;
  }
}

/// Resultado de `LoadNetworkActivity`.
sealed class LoadNetworkActivityOutput {
  const LoadNetworkActivityOutput();
}

final class LoadNetworkActivitySuccess extends LoadNetworkActivityOutput {
  const LoadNetworkActivitySuccess(this.index);

  final NetworkActivityIndex index;
}

final class LoadNetworkActivityFailed extends LoadNetworkActivityOutput {
  const LoadNetworkActivityFailed(this.error);

  final AppError error;
}
