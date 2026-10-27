import 'package:equatable/equatable.dart';

/// Input for [IDebugHttpService.start].
final class StartDebugHttpInput extends Equatable {
  const StartDebugHttpInput({this.host = '0.0.0.0', required this.port});

  /// Interface to bind. `0.0.0.0` exposes the console on the whole LAN.
  final String host;

  /// Port to bind. `0` asks the OS for a free port (resolved in the output).
  final int port;

  @override
  List<Object?> get props => <Object?>[host, port];
}
