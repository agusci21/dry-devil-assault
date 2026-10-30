/// Entrada de [IHashcatService.listWordlists].
final class ListHashcatWordlistsInput {
  const ListHashcatWordlistsInput({
    this.customDirectory,
    this.ssids = const [],
  });

  final String? customDirectory;
  final List<String> ssids;
}
