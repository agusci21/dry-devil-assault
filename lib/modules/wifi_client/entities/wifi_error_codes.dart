/// Stable error codes emitted by the WiFi client feature.
///
/// They are compared at the presentation boundary (panel and SDUI) to decide
/// the next step; the human-readable text is never used for branching.
abstract final class WifiErrorCodes {
  /// NetworkManager needs a passphrase that the current process cannot read.
  ///
  /// Typical case: no interactive session user could be resolved (headless
  /// daemon), so the saved profile's agent-owned PSK is unreachable.
  static const String secretsRequired = 'wifi_secrets_required';
}
