import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

/// Capture toolchain selectable in the adapter step.
///
/// The backend is chosen per session and never persisted.
enum HandshakeBackend {
  hcx6('HCX 6.x', 'hcxdumptool 6 + hcxpcapngtool'),
  hcx7('HCX 7.x', 'hcxdumptool 7+ + hcxpcapngtool'),
  airmon('airmon-ng', 'airmon-ng + airodump-ng');

  const HandshakeBackend(this.label, this.description);

  /// Short human-readable label.
  final String label;

  /// One-line description shown in the selector tile.
  final String description;

  /// hcxdumptool dialect used by this backend, or `null` for airmon.
  HcxVersion? get hcxVersion => switch (this) {
    HandshakeBackend.hcx6 => HcxVersion.v6,
    HandshakeBackend.hcx7 => HcxVersion.v7,
    HandshakeBackend.airmon => null,
  };

  bool get isHcx => hcxVersion != null;
}
