import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/i_field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/read_field_status_query.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/run_field_action_query.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

/// `IFieldControlService` implementation.
///
/// Delegates to [IFieldControlRepository] and translates its `Result` into the
/// typed service output. No business rules live here.
final class FieldControlService implements IFieldControlService {
  FieldControlService({required IFieldControlRepository repository})
    : _repository = repository;

  final IFieldControlRepository _repository;

  @override
  Future<ReadFieldStatusOutput> readStatus(ReadFieldStatusInput input) async {
    final result = await _repository.readStatus(
      ReadFieldStatusQuery(input.service),
    );
    return result.fold(
      onSuccess: ReadFieldStatusSuccess.new,
      onFailure: ReadFieldStatusFailed.new,
    );
  }

  @override
  Future<RunFieldActionOutput> runAction(RunFieldActionInput input) async {
    final result = await _repository.run(
      RunFieldActionQuery(
        service: input.service,
        action: input.action,
        seconds: input.seconds,
      ),
    );
    return result.fold(
      onSuccess: (_) => const RunFieldActionSuccess(),
      onFailure: RunFieldActionFailed.new,
    );
  }

  @override
  Future<PrepareFieldOutput> prepareField(PrepareFieldInput input) async {
    final result = await _repository.run(
      const RunFieldActionQuery(service: FieldService.field, action: 'prepare'),
    );
    return result.fold(
      onSuccess: (_) => const PrepareFieldSuccess(),
      onFailure: PrepareFieldFailed.new,
    );
  }
}
