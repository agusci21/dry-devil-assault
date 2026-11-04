import 'dart:io';

/// Input of [IControlServer.start].
///
/// Defaults to the loopback interface and the v1 control port so the kiosk
/// never listens beyond the local machine unless a caller opts in.
final class StartControlServerInput {
  StartControlServerInput({InternetAddress? address, this.port = 8765})
    : address = address ?? InternetAddress.loopbackIPv4;

  /// Interface to bind. Defaults to `127.0.0.1`.
  final InternetAddress address;

  /// TCP port to bind. `0` asks the OS for a free port.
  final int port;
}
