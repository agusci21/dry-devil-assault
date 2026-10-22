import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

final class ScanAccessPointsInput {
  const ScanAccessPointsInput({
    required this.version,
    required this.interfaceName,
  });

  final HcxVersion version;
  final String interfaceName;
}
