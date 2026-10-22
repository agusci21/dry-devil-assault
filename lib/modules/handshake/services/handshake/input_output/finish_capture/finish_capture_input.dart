final class FinishHandshakeCaptureInput {
  const FinishHandshakeCaptureInput({
    required this.pcapngPath,
    required this.hashPath,
    this.targetBssid,
  });

  final String pcapngPath;
  final String hashPath;
  final String? targetBssid;
}
