import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';

/// `dos.history`: most recent DoS runs, newest first.
final class DosHistoryOperation implements IControlOperation {
  const DosHistoryOperation(this._service);

  final IDosService _service;

  static const _descriptor = ControlActionDescriptor(
    id: 'history',
    label: 'Historial DoS',
    arguments: [
      ControlArgumentSchema(
        name: 'limit',
        label: 'Cantidad',
        type: ControlArgumentType.integer,
        defaultValue: 20,
        min: 1,
        max: 50,
      ),
    ],
  );

  @override
  String get module => 'dos';

  @override
  String get action => 'history';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Reading history has no side effects and cannot be cancelled.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final limitResult = context.arguments.integer(
      'limit',
      fallback: 20,
      min: 1,
      max: 50,
    );
    if (limitResult is Failure<int>) return Failure(limitResult.error);
    final limit = (limitResult as Success<int>).value;

    final result = await _service.history(limit: limit);
    return switch (result) {
      Success(:final value) => Success({
        'runs': [for (final record in value) record.toJson()],
      }),
      Failure(:final error) => Failure(error),
    };
  }
}
