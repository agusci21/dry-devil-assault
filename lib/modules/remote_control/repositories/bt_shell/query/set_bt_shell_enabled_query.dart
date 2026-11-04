/// Query to enable or disable the Bluetooth shell unit.
final class SetBtShellEnabledQuery {
  const SetBtShellEnabledQuery(this.enabled);

  /// `true` enables and starts the unit; `false` disables and stops it.
  final bool enabled;
}
