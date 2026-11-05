import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/i_field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/read_field_status_query.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/run_field_action_query.dart';
import 'package:dry_devil/modules/field_control/services/field_control/field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

final class _FakeFieldControlRepository implements IFieldControlRepository {
  _FakeFieldControlRepository({this.statusResult, this.runResult});

  final Result<FieldServiceStatus>? statusResult;
  final Result<void>? runResult;
  ReadFieldStatusQuery? lastReadQuery;
  final List<RunFieldActionQuery> runQueries = <RunFieldActionQuery>[];

  @override
  Future<Result<FieldServiceStatus>> readStatus(
    ReadFieldStatusQuery query,
  ) async {
    lastReadQuery = query;
    return statusResult!;
  }

  @override
  Future<Result<void>> run(RunFieldActionQuery query) async {
    runQueries.add(query);
    return runResult!;
  }
}

void main() {
  group('FieldControlService.readStatus', () {
    test('maps a successful Result to ReadFieldStatusSuccess', () async {
      const status = FieldServiceStatus(
        FieldService.kiosk,
        installed: true,
        enabled: true,
        active: true,
        detail: 'ok',
      );
      final repository = _FakeFieldControlRepository(
        statusResult: const Success(status),
      );
      final service = FieldControlService(repository: repository);

      final output = await service.readStatus(
        const ReadFieldStatusInput(FieldService.kiosk),
      );

      expect(output, isA<ReadFieldStatusSuccess>());
      expect((output as ReadFieldStatusSuccess).status, same(status));
      expect(repository.lastReadQuery!.service, FieldService.kiosk);
    });

    test('maps a Failure to ReadFieldStatusFailed', () async {
      const error = CouldNotExecute('field_status_failed', details: 'boom');
      final service = FieldControlService(
        repository: _FakeFieldControlRepository(
          statusResult: const Failure(error),
        ),
      );

      final output = await service.readStatus(
        const ReadFieldStatusInput(FieldService.display),
      );

      expect(output, isA<ReadFieldStatusFailed>());
      expect((output as ReadFieldStatusFailed).error, same(error));
    });
  });

  group('FieldControlService.runAction', () {
    test('forwards the query and maps success', () async {
      final repository = _FakeFieldControlRepository(
        runResult: const Success<void>(null),
      );
      final service = FieldControlService(repository: repository);

      final output = await service.runAction(
        const RunFieldActionInput(
          service: FieldService.pairing,
          action: 'on',
          seconds: 30,
        ),
      );

      expect(output, isA<RunFieldActionSuccess>());
      final query = repository.runQueries.single;
      expect(query.service, FieldService.pairing);
      expect(query.action, 'on');
      expect(query.seconds, 30);
    });

    test('maps a Failure to RunFieldActionFailed', () async {
      const error = NotFound('field_action_unavailable');
      final service = FieldControlService(
        repository: _FakeFieldControlRepository(
          runResult: const Failure(error),
        ),
      );

      final output = await service.runAction(
        const RunFieldActionInput(
          service: FieldService.bluetooth,
          action: 'off',
        ),
      );

      expect(output, isA<RunFieldActionFailed>());
      expect((output as RunFieldActionFailed).error, same(error));
    });
  });

  group('FieldControlService.prepareField', () {
    test('runs prepare on the field script and maps success', () async {
      final repository = _FakeFieldControlRepository(
        runResult: const Success<void>(null),
      );
      final service = FieldControlService(repository: repository);

      final output = await service.prepareField(const PrepareFieldInput());

      expect(output, isA<PrepareFieldSuccess>());
      final query = repository.runQueries.single;
      expect(query.service, FieldService.field);
      expect(query.action, 'prepare');
      expect(query.seconds, isNull);
    });

    test('maps a Failure to PrepareFieldFailed', () async {
      const error = CouldNotExecute('field_action_failed', details: 'boom');
      final service = FieldControlService(
        repository: _FakeFieldControlRepository(
          runResult: const Failure(error),
        ),
      );

      final output = await service.prepareField(const PrepareFieldInput());

      expect(output, isA<PrepareFieldFailed>());
      expect((output as PrepareFieldFailed).error, same(error));
    });
  });
}
