import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

/// `ISoftwareService` implementation.
final class SoftwareService implements ISoftwareService {
  SoftwareService({required ISoftwareRepository repository})
    : _repository = repository;

  final ISoftwareRepository _repository;

  @override
  Future<CheckSoftwareOutput> check(CheckSoftwareInput input) async {
    final result = await _repository.check();
    return result.fold(
      onSuccess: CheckSoftwareSuccess.new,
      onFailure: CheckSoftwareFailed.new,
    );
  }

  @override
  Future<InstallSoftwareOutput> install(InstallSoftwareInput input) async {
    final result = await _repository.install(
      InstallSoftwareQuery(input.packages),
    );
    return result.fold(
      onSuccess: InstallSoftwareSuccess.new,
      onFailure: InstallSoftwareFailed.new,
    );
  }
}
