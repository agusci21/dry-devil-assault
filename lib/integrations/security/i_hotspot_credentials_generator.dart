/// Boundary that produces hotspot credentials with a CSPRNG.
abstract interface class IHotspotCredentialsGenerator {
  /// Generates a non-guessable SSID (`DryDevil-XXXXXX`).
  String generateSsid();

  /// Generates a 32-character password with all character classes.
  String generatePassword();
}
