import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';

/// Enlaza un `ServerSocket` en loopback con puerto `0` y devuelve el asignado.
typedef LoopbackBinder = Future<ServerSocket> Function();

/// [IPortAllocator] respaldado por `dart:io`.
///
/// El socket se cierra inmediatamente: el puerto queda libre para que Bettercap
/// lo use. Existe una carrera teórica entre cerrar y arrancar el motor, cubierta
/// por el reintento de readiness del repositorio.
final class BettercapPortAllocator implements IPortAllocator {
  BettercapPortAllocator({LoopbackBinder? binder})
    : _binder = binder ?? _bindLoopback;

  final LoopbackBinder _binder;

  @override
  Future<int> allocate() async {
    try {
      final socket = await _binder();
      final port = socket.port;
      await socket.close();
      return port;
    } catch (error) {
      throw CouldNotExecute('bettercap_api_port', details: '$error');
    }
  }

  static Future<ServerSocket> _bindLoopback() =>
      ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
}
