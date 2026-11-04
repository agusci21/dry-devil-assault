/// Input for `IBtShellService.setEnabled`.
final class SetBtShellEnabledInput {
  const SetBtShellEnabledInput(this.enabled);

  /// `true` enables and starts the unit; `false` disables and stops it.
  final bool enabled;
}
