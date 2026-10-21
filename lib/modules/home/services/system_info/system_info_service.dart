import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/query/get_system_info_query.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

/// `ISystemInfoService` implementation.
///
/// Translates the repository `Result` into the service output union.
final class SystemInfoService implements ISystemInfoService {
  SystemInfoService({required ISystemInfoRepository repository})
    : _repository = repository;

  final ISystemInfoRepository _repository;

  @override
  Future<GetSystemInfoOutput> getSystemInfo(GetSystemInfoInput input) async {
    final result = await _repository.getSystemInfo(const GetSystemInfoQuery());
    return result.fold(
      onSuccess: GetSystemInfoSuccess.new,
      onFailure: GetSystemInfoFailed.new,
    );
  }
}
