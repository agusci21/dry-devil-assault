import 'package:equatable/equatable.dart';

/// Importance category of a live capture notification.
enum HandshakeEventKind {
  accessPoint,
  client,
  eapol,
  complete,
  pmkid,
  warning,
  error,
}

/// One readable notification shown in the live console.
///
/// Raw hcxdumptool output is never forwarded verbatim: the parser turns it
/// into these few high-value events to keep the 480x320 screen and the Pi Zero
/// memory usage under control.
final class HandshakeEvent extends Equatable {
  const HandshakeEvent({
    required this.text,
    required this.kind,
    required this.timestamp,
    this.bssid,
    this.client,
    this.ssid,
  });

  final String text;
  final HandshakeEventKind kind;
  final DateTime timestamp;

  final String? bssid;
  final String? client;
  final String? ssid;

  bool get isCapture =>
      kind == HandshakeEventKind.eapol ||
      kind == HandshakeEventKind.complete ||
      kind == HandshakeEventKind.pmkid;

  bool get isComplete => kind == HandshakeEventKind.complete;

  bool get isError => kind == HandshakeEventKind.error;

  @override
  List<Object?> get props => [text, kind, timestamp, bssid, client, ssid];
}
