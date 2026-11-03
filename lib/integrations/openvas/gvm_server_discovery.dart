import 'dart:async';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_server_discovery.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';

/// Descubrimiento de bridges OpenVAS en la LAN.
///
/// Estrategia:
/// 1. elige la interfaz por defecto con IPv4 privada (o la primera privada);
/// 2. sondea `127.0.0.1:9391` y los 254 hosts de la subred /24 de esa
///    interfaz con connect TCP acotado por el parámetro `maxConcurrency`;
/// 3. para cada host que acepta la conexión consulta `/health` y mide latencia.
///
/// No sale de RFC1918: una interfaz con IP pública, CGNAT o loopback se
/// ignora. Cualquier fallo se devuelve como [Failure], nunca como excepción.
final class GvmServerDiscovery implements IGvmServerDiscovery {
  GvmServerDiscovery({
    required INetworkInterfacesSource interfacesSource,
    required IGvmBridgeClient client,
    int maxConcurrency = defaultMaxConcurrency,
  }) : _interfacesSource = interfacesSource,
       _client = client,
       _maxConcurrency = maxConcurrency < 1 ? 1 : maxConcurrency;

  /// Sondeos TCP simultáneos. Acotado para no saturar la Pi Zero 2 W.
  static const int defaultMaxConcurrency = 16;

  static const String loopbackHost = '127.0.0.1';

  final INetworkInterfacesSource _interfacesSource;
  final IGvmBridgeClient _client;
  final int _maxConcurrency;

  @override
  Future<Result<List<GvmServer>>> discover({
    Duration timeout = const Duration(milliseconds: 250),
  }) async {
    try {
      final interfaces = await _interfacesSource.list();
      if (interfaces.isFailure) {
        return Failure(interfaces.errorOrNull!);
      }

      final local = await _probeLocal(timeout);
      final selected = _selectInterface(interfaces.valueOrNull ?? const []);
      final servers = <GvmServer>[
        ?local,
        if (selected != null) ...await _probeSubnet(selected, timeout),
      ];

      servers.sort(_compareServers);
      return Success(List<GvmServer>.unmodifiable(servers));
    } catch (error) {
      return Failure(
        CouldNotExecute('openvas_discovery_failed', details: '$error'),
      );
    }
  }

  /// Elige la interfaz por defecto con IPv4 RFC1918; si no hay, la primera
  /// privada no loopback. Las interfaces públicas o virtuales de VPN no se
  /// escanean.
  BettercapInterface? _selectInterface(List<BettercapInterface> interfaces) {
    BettercapInterface? fallback;
    for (final networkInterface in interfaces) {
      if (networkInterface.ipv4.startsWith('127.')) continue;
      if (!_isPrivateIpv4(networkInterface.ipv4)) continue;
      if (networkInterface.isDefault) return networkInterface;
      fallback ??= networkInterface;
    }
    return fallback;
  }

  Future<GvmServer?> _probeLocal(Duration timeout) async {
    if (!await _canConnect(loopbackHost, timeout)) return null;
    return _withHealth(
      const GvmServer(host: loopbackHost, mode: GvmServerMode.local),
    );
  }

  Future<List<GvmServer>> _probeSubnet(
    BettercapInterface networkInterface,
    Duration timeout,
  ) async {
    final octets = networkInterface.ipv4.split('.');
    if (octets.length != 4) return const <GvmServer>[];
    final prefix = '${octets[0]}.${octets[1]}.${octets[2]}';
    final candidates = <String>[
      for (var host = 1; host <= 254; host++) '$prefix.$host',
    ];

    final reachable = <String>[];
    await _forEachLimited(candidates, (host) async {
      if (await _canConnect(host, timeout)) reachable.add(host);
    });

    final servers = <GvmServer>[];
    await _forEachLimited(reachable, (host) async {
      final server = await _withHealth(
        GvmServer(host: host, mode: GvmServerMode.lan),
      );
      if (server != null) servers.add(server);
    });
    return servers;
  }

  /// Consulta `/health` y adjunta la latencia medida. Devuelve `null` si el
  /// host no es un bridge válido.
  Future<GvmServer?> _withHealth(GvmServer server) async {
    final stopwatch = Stopwatch()..start();
    final Result<GvmHealth> result;
    try {
      result = await _client.health(server);
    } catch (_) {
      return null;
    }
    stopwatch.stop();
    if (result.isFailure) return null;
    return GvmServer(
      host: server.host,
      port: server.port,
      health: result.valueOrNull,
      latencyMs: stopwatch.elapsedMilliseconds,
      mode: server.mode,
    );
  }

  Future<bool> _canConnect(String host, Duration timeout) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        host,
        GvmServer.defaultPort,
        timeout: timeout,
      );
      return true;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    } finally {
      socket?.destroy();
    }
  }

  /// Aplica [action] a cada elemento con concurrencia acotada.
  Future<void> _forEachLimited<T>(
    List<T> items,
    Future<void> Function(T item) action,
  ) async {
    if (items.isEmpty) return;
    var next = 0;

    Future<void> worker() async {
      while (true) {
        final index = next;
        next += 1;
        if (index >= items.length) return;
        await action(items[index]);
      }
    }

    final workers = items.length < _maxConcurrency
        ? items.length
        : _maxConcurrency;
    await Future.wait(<Future<void>>[
      for (var i = 0; i < workers; i++) worker(),
    ]);
  }

  int _compareServers(GvmServer a, GvmServer b) {
    if (a.mode != b.mode) {
      return a.mode == GvmServerMode.local ? -1 : 1;
    }
    return _compareIpv4(a.host, b.host);
  }

  int _compareIpv4(String a, String b) {
    final left = a.split('.').map(_octetOrZero).toList();
    final right = b.split('.').map(_octetOrZero).toList();
    for (var i = 0; i < 4; i++) {
      if (left[i] != right[i]) return left[i] - right[i];
    }
    return 0;
  }

  int _octetOrZero(String value) => int.tryParse(value) ?? 0;

  bool _isPrivateIpv4(String ip) {
    final values = <int>[];
    for (final octet in ip.split('.')) {
      final value = int.tryParse(octet);
      if (value == null || value < 0 || value > 255) return false;
      values.add(value);
    }
    if (values.length != 4) return false;
    final first = values[0];
    final second = values[1];
    if (first == 10) return true;
    if (first == 172 && second >= 16 && second <= 31) return true;
    if (first == 192 && second == 168) return true;
    return false;
  }
}
