import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/repositories/power/i_power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/query/power_action_query.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';
import 'package:dry_devil/modules/power/services/power/power_service.dart';

final class _FakeRepository implements IPowerRepository {
  _FakeRepository({required this.result, this.events});

  final Result<void> result;
  final List<String>? events;
  PowerActionQuery? lastQuery;

  @override
  Future<Result<void>> run(PowerActionQuery query) async {
    lastQuery = query;
    events?.add('repository');
    return result;
  }
}

final class _FakeCoordinator implements IAppShutdownCoordinator {
  _FakeCoordinator({this.events, this.error});

  final List<String>? events;
  final Object? error;

  @override
  void register(ShutdownCallback callback) {}

  @override
  void unregister(ShutdownCallback callback) {}

  @override
  Future<void> run() async {
    events?.add('coordinator');
    if (error != null) throw error!;
  }
}

void main() {
  group('PowerService', () {
    test('runs the shutdown coordinator before the repository', () async {
      final events = <String>[];
      final repository = _FakeRepository(
        result: const Success<void>(null),
        events: events,
      );
      final service = PowerService(
        repository: repository,
        shutdownCoordinator: _FakeCoordinator(events: events),
      );

      final output = await service.runPowerAction(
        const RunPowerActionInput(PowerAction.reboot),
      );

      expect(output, isA<RunPowerActionSuccess>());
      expect(events, ['coordinator', 'repository']);
      expect(repository.lastQuery!.action, PowerAction.reboot);
    });

    test('runs the shutdown coordinator for shutdown', () async {
      final events = <String>[];
      final repository = _FakeRepository(
        result: const Success<void>(null),
        events: events,
      );
      final service = PowerService(
        repository: repository,
        shutdownCoordinator: _FakeCoordinator(events: events),
      );

      final output = await service.runPowerAction(
        const RunPowerActionInput(PowerAction.shutdown),
      );

      expect(output, isA<RunPowerActionSuccess>());
      expect(events, ['coordinator', 'repository']);
      expect(repository.lastQuery!.action, PowerAction.shutdown);
    });

    test('skips the shutdown coordinator for restartApp', () async {
      final events = <String>[];
      final repository = _FakeRepository(
        result: const Success<void>(null),
        events: events,
      );
      final service = PowerService(
        repository: repository,
        shutdownCoordinator: _FakeCoordinator(events: events),
      );

      final output = await service.runPowerAction(
        const RunPowerActionInput(PowerAction.restartApp),
      );

      expect(output, isA<RunPowerActionSuccess>());
      expect(events, ['repository']);
      expect(repository.lastQuery!.action, PowerAction.restartApp);
    });

    test('maps a repository Failure to RunPowerActionFailed', () async {
      const error = CouldNotExecute('power_action_failed', details: 'denied');
      final service = PowerService(
        repository: _FakeRepository(result: const Failure<void>(error)),
        shutdownCoordinator: _FakeCoordinator(),
      );

      final output = await service.runPowerAction(
        const RunPowerActionInput(PowerAction.shutdown),
      );

      expect(output, isA<RunPowerActionFailed>());
      expect((output as RunPowerActionFailed).error, same(error));
    });

    test(
      'normalizes a thrown coordinator error without calling the repo',
      () async {
        final repository = _FakeRepository(result: const Success<void>(null));
        final service = PowerService(
          repository: repository,
          shutdownCoordinator: _FakeCoordinator(
            error: StateError('flush failed'),
          ),
        );

        final output = await service.runPowerAction(
          const RunPowerActionInput(PowerAction.shutdown),
        );

        expect(output, isA<RunPowerActionFailed>());
        final error = (output as RunPowerActionFailed).error;
        expect(error, isA<CouldNotExecute>());
        expect(error.code, 'power_action_failed');
        expect(repository.lastQuery, isNull);
      },
    );
  });
}
