import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';

/// Resultado de listar los dispositivos con `hashcat -I`.
sealed class DetectHashcatDevicesOutput {
  const DetectHashcatDevicesOutput();
}

final class HashcatDevicesSuccess extends DetectHashcatDevicesOutput {
  const HashcatDevicesSuccess(this.devices);

  final List<HashcatDevice> devices;
}

final class HashcatDevicesFailed extends DetectHashcatDevicesOutput {
  const HashcatDevicesFailed(this.error);

  final AppError error;
}
