/// Line-oriented transport consumed by `ControlSession`.
///
/// Implementations frame nothing: [sendLine] receives a complete line, already
/// terminated with its `\n`. This lets TCP, HTTP and WebSocket adapters share
/// the exact same protocol state machine.
abstract interface class IControlLineChannel {
  /// Writes [line] to the peer and waits until it is flushed.
  Future<void> sendLine(String line);

  /// Flushes pending output and closes the transport.
  ///
  /// Implementations must be idempotent and must not throw on an already
  /// closed peer.
  Future<void> close();
}
