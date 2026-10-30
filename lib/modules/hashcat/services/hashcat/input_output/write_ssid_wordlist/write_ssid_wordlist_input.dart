/// Entrada de [IHashcatService.writeSsidWordlist].
final class WriteSsidWordlistInput {
  const WriteSsidWordlistInput({
    required this.jobId,
    required this.candidates,
  });

  final String jobId;
  final List<String> candidates;
}
