/// Supported hcxdumptool command-line generations.
///
/// `6.x` is the version shipped by Raspberry Pi OS / Debian bookworm.
/// `7.x` is the current upstream version and the primary target of this
/// feature. The command builder and status parser select their dialect at
/// runtime from the installed binary.
enum HcxVersion {
  v6('6.x'),
  v7('7.x');

  const HcxVersion(this.label);

  /// Short human-readable label.
  final String label;

  /// Maps a major version number to a supported dialect, or `null`.
  static HcxVersion? fromMajor(int major) {
    if (major >= 7) return HcxVersion.v7;
    if (major == 6) return HcxVersion.v6;
    return null;
  }
}
