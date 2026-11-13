/// Input to stop the active DoS run.
final class StopDosAttackInput {
  const StopDosAttackInput({this.sessionId});

  /// Session the caller wants to stop. `null` means "the active session".
  final String? sessionId;
}
