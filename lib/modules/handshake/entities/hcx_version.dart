/// Supported hcxdumptool command-line generations.
///
/// `6.x` (before 6.3) is the legacy dialect shipped by older Raspberry Pi OS /
/// Debian releases. `6.3.x` introduced the new `--rcascan`/`-w` CLI while still
/// reporting major version 6. `7.x` is the current upstream version.
enum HcxVersion {
  v6('6.x'),
  v63('6.3.x'),
  v7('7.x');

  const HcxVersion(this.label);

  /// Short human-readable label.
  final String label;

  /// Maps a major version number to a supported dialect, or `null`.
  ///
  /// Major-only detection is kept for callers that do not have the minor part;
  /// prefer [fromVersion] when it is available.
  static HcxVersion? fromMajor(int major) {
    if (major >= 7) return HcxVersion.v7;
    if (major == 6) return HcxVersion.v6;
    return null;
  }

  /// Maps a `major.minor` pair to the dialect used by that release.
  static HcxVersion? fromVersion(int major, int? minor) {
    if (major >= 7) return HcxVersion.v7;
    if (major == 6) {
      if (minor != null && minor >= 3) return HcxVersion.v63;
      return HcxVersion.v6;
    }
    return null;
  }
}
