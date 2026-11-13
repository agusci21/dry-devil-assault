/// Command to start a DoS process.
///
/// [arguments] is copied into an unmodifiable list so callers cannot mutate the
/// command after it has been validated.
final class DosStartCommand {
  DosStartCommand({required this.executable, required List<String> arguments})
    : arguments = List<String>.unmodifiable(arguments);

  final String executable;
  final List<String> arguments;
}
