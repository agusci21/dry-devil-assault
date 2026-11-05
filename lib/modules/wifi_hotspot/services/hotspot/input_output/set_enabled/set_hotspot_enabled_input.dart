/// Input for `IHotspotService.setEnabled`.
final class SetHotspotEnabledInput {
  const SetHotspotEnabledInput(this.enabled);

  /// `true` starts the hotspot; `false` stops it.
  final bool enabled;
}
