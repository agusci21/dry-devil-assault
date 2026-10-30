/// Entrada de [IHashcatService.readStatus].
final class ReadHashcatStatusInput {
  const ReadHashcatStatusInput({required this.jobId, this.fromLine = 0});

  final String jobId;
  final int fromLine;
}
