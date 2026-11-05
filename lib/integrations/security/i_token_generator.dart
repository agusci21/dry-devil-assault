/// Boundary that produces cryptographically secure opaque tokens.
abstract interface class ITokenGenerator {
  /// Returns a fresh URL-safe token with no padding.
  String generate();
}
