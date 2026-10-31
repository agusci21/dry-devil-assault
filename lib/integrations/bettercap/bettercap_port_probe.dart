import 'dart:io';

import 'package:dry_devil/integrations/bettercap/i_port_probe.dart';

/// [IPortProbe] respaldado por `dart:io`.
///
/// Un bind exitoso indica que el puerto está libre; cualquier fallo (socket
/// ocupado, puerto inválido, sin privilegios) se trata como ocupado para no
/// arriesgar una colisión con la API del motor.
final class BettercapPortProbe implements IPortProbe {
  const BettercapPortProbe();

  @override
  Future<bool> isBusy(int port) async {
    try {
      final socket = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      );
      await socket.close();
      return false;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<Set<int>> busyPorts(Iterable<int> ports) async {
    final busy = <int>{};
    for (final port in ports) {
      if (await isBusy(port)) busy.add(port);
    }
    return busy;
  }
}
