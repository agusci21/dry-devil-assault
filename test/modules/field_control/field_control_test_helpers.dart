import 'dart:async';

import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

/// Builds a [FieldServiceStatus] with explicit values for tests.
FieldServiceStatus fieldStatus(
  FieldService service, {
  bool installed = true,
  bool enabled = false,
  bool active = false,
  String detail = '',
  int remainingSeconds = 0,
}) {
  return FieldServiceStatus(
    service,
    installed: installed,
    enabled: enabled,
    active: active,
    detail: detail,
    remainingSeconds: remainingSeconds,
  );
}

/// Deterministic [IFieldControlService] for cubit/widget/DI tests.
///
/// It records every input and never touches `/usr/local/sbin`.
final class FakeFieldControlService implements IFieldControlService {
  FakeFieldControlService({
    Map<FieldService, ReadFieldStatusOutput>? readOutputs,
  }) : readOutputs = <FieldService, ReadFieldStatusOutput>{...?readOutputs};

  /// Output per service. Missing services answer as installed and inactive.
  final Map<FieldService, ReadFieldStatusOutput> readOutputs;

  /// Services whose read throws instead of returning an output.
  final Set<FieldService> throwingReads = <FieldService>{};

  final List<FieldService> readCalls = <FieldService>[];
  final List<RunFieldActionInput> actionCalls = <RunFieldActionInput>[];
  int prepareCalls = 0;

  RunFieldActionOutput actionOutput = const RunFieldActionSuccess();
  PrepareFieldOutput prepareOutput = const PrepareFieldSuccess();

  /// When `true`, [runAction] throws instead of returning [actionOutput].
  bool throwOnAction = false;

  /// When `true`, [prepareField] throws instead of returning [prepareOutput].
  bool throwOnPrepare = false;

  Completer<void>? readGate;
  Completer<void>? actionGate;
  Completer<void>? prepareGate;

  @override
  Future<ReadFieldStatusOutput> readStatus(ReadFieldStatusInput input) async {
    readCalls.add(input.service);
    final gate = readGate;
    if (gate != null) await gate.future;
    if (throwingReads.contains(input.service)) {
      throw StateError('read failed: ${input.service.id}');
    }
    return readOutputs[input.service] ??
        ReadFieldStatusSuccess(fieldStatus(input.service));
  }

  @override
  Future<RunFieldActionOutput> runAction(RunFieldActionInput input) async {
    actionCalls.add(input);
    final gate = actionGate;
    if (gate != null) await gate.future;
    if (throwOnAction) throw StateError('action failed');
    return actionOutput;
  }

  @override
  Future<PrepareFieldOutput> prepareField(PrepareFieldInput input) async {
    prepareCalls++;
    final gate = prepareGate;
    if (gate != null) await gate.future;
    if (throwOnPrepare) throw StateError('prepare failed');
    return prepareOutput;
  }
}
