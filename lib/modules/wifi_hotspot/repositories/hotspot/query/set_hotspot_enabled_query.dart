/// Query to start or stop the hotspot unit on demand.
final class SetHotspotEnabledQuery {
  const SetHotspotEnabledQuery(this.enabled);

  /// `true` starts the unit; `false` stops it. It never enables it at boot.
  final bool enabled;
}
