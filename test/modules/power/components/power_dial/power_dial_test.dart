import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_state.dart';
import 'package:dry_devil/modules/power/components/power_dial/power_dial.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';

import '../../../../test_helpers.dart';

final class _FakePowerService implements IPowerService {
  _FakePowerService({this.output = const RunPowerActionSuccess()});

  final RunPowerActionOutput output;
  final List<PowerAction> actions = [];

  @override
  Future<RunPowerActionOutput> runPowerAction(RunPowerActionInput input) async {
    actions.add(input.action);
    return output;
  }
}

void _noop() {}

Widget _wrap(PowerCubit cubit, {VoidCallback? onExit}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.all(DdSpacing.sm),
          child: PowerDial(cubit: cubit, onExit: onExit ?? _noop, size: 40),
        ),
      ),
    ),
  );
}

Future<void> _openDial(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('power-dial')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens the dial with exit, shutdown, app restart and reboot', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = PowerCubit(service: _FakePowerService());

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Salir'), findsNothing);

    await _openDial(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Apagar'), findsOneWidget);
    expect(find.text('Reiniciar app'), findsOneWidget);
    expect(find.text('Reiniciar dispositivo'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('power-action-exit')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('power-action-shutdown')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('power-action-restart-app')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('power-action-reboot')),
      findsOneWidget,
    );
  });

  testWidgets('Salir invokes onExit without calling the power service', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakePowerService();
    final cubit = PowerCubit(service: service);
    var exitCalls = 0;

    await tester.pumpWidget(_wrap(cubit, onExit: () => exitCalls++));
    await tester.pumpAndSettle();
    await _openDial(tester);

    await tester.tap(find.byKey(const ValueKey<String>('power-action-exit')));
    await tester.pumpAndSettle();

    expect(exitCalls, 1);
    expect(service.actions, isEmpty);
    expect(find.text('Salir'), findsNothing);
  });

  testWidgets('Apagar requests a shutdown', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakePowerService();
    final cubit = PowerCubit(service: service);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await _openDial(tester);

    await tester.tap(
      find.byKey(const ValueKey<String>('power-action-shutdown')),
    );
    await tester.pumpAndSettle();

    expect(service.actions, [PowerAction.shutdown]);
    expect(cubit.state, const PowerRunning(PowerAction.shutdown));
  });

  testWidgets('Reiniciar app requests an app restart and returns to idle', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakePowerService();
    final cubit = PowerCubit(service: service);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await _openDial(tester);

    await tester.tap(
      find.byKey(const ValueKey<String>('power-action-restart-app')),
    );
    await tester.pumpAndSettle();

    expect(service.actions, [PowerAction.restartApp]);
    expect(cubit.state, const PowerIdle());
  });

  testWidgets('Reiniciar dispositivo requests a reboot', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakePowerService();
    final cubit = PowerCubit(service: service);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await _openDial(tester);

    await tester.tap(find.byKey(const ValueKey<String>('power-action-reboot')));
    await tester.pumpAndSettle();

    expect(service.actions, [PowerAction.reboot]);
    expect(cubit.state, const PowerRunning(PowerAction.reboot));
  });

  testWidgets('shows a modal alert on failure and dismisses it afterwards', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    const error = CouldNotExecute('power_action_failed');
    final cubit = PowerCubit(
      service: _FakePowerService(output: const RunPowerActionFailed(error)),
    );

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await _openDial(tester);

    await tester.tap(
      find.byKey(const ValueKey<String>('power-action-shutdown')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('power_action_failed'), findsOneWidget);
    expect(cubit.state, const PowerFailed(error));

    await tester.tap(find.byKey(const ValueKey<String>('power-error-dismiss')));
    await tester.pumpAndSettle();

    expect(find.byType(DdAlert), findsNothing);
    expect(cubit.state, const PowerIdle());
  });
}
