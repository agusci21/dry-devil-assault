import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

/// Application service to read the host system snapshot.
abstract class ISystemInfoService {
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input);
}
