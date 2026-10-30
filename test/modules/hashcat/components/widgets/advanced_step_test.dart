import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/advanced_step.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _seed = HashcatLaunchData(
  targetLabel: 'Casa',
  hashPath: '/tmp/a.hc22000',
  hashCount: 2,
  networks: [],
  autoStopped: false,
);

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => AdvancedStep(state: state, cubit: cubit),
      ),
    ),
  );
}

Future<HashcatCubit> _readyCubit() async {
  final cubit = buildHashcatCubit(seed: _seed);
  await cubit.load();
  return cubit;
}

DdButton _button(WidgetTester tester, String key) {
  return tester.widget<DdButton>(find.byKey(ValueKey<String>(key)));
}

Opacity _thresholdControl(WidgetTester tester) {
  return tester.widget<Opacity>(
    find.byKey(const ValueKey<String>('temp-threshold-control')),
  );
}

void main() {
  testWidgets('steps and resets the hash mode override', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('22000'), findsOneWidget);
    expect(find.textContaining('Detectado: 22000'), findsOneWidget);
    expect(
      find.text('Usando el modo detectado automáticamente.'),
      findsOneWidget,
    );
    expect(_button(tester, 'hash-mode-auto').onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey<String>('hash-mode-increment')));
    await tester.pumpAndSettle();

    expect(cubit.state.hashModeOverride, 22001);
    expect(find.text('22001'), findsOneWidget);
    expect(find.text('Modo forzado: 22001.'), findsOneWidget);
    expect(_button(tester, 'hash-mode-auto').onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey<String>('hash-mode-decrement')));
    await tester.pumpAndSettle();

    expect(cubit.state.hashModeOverride, 22000);

    await tester.tap(find.byKey(const ValueKey<String>('hash-mode-auto')));
    await tester.pumpAndSettle();

    expect(cubit.state.hashModeOverride, isNull);
    expect(find.text('22000'), findsOneWidget);

    cubit.setHashModeOverride(1);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('hash-mode-decrement')));
    await tester.pumpAndSettle();

    expect(cubit.state.hashModeOverride, isNull);
  });

  testWidgets('toggles the thermal auto-pause and keeps the threshold', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(_button(tester, 'auto-pause-toggle').selected, isFalse);
    expect(find.text('Auto-pausa térmica: desactivada'), findsOneWidget);
    expect(_thresholdControl(tester).opacity, 0.5);
    expect(find.textContaining('el umbral se conserva'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('auto-pause-toggle')));
    await tester.pumpAndSettle();

    expect(cubit.state.autoPauseEnabled, isTrue);
    expect(_button(tester, 'auto-pause-toggle').selected, isTrue);
    expect(find.text('Auto-pausa térmica: activada'), findsOneWidget);
    expect(_thresholdControl(tester).opacity, 1);
    expect(find.textContaining('el umbral se conserva'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-decrement')),
    );
    await tester.pumpAndSettle();

    expect(cubit.state.tempThresholdC, 79);

    await tester.tap(find.byKey(const ValueKey<String>('auto-pause-toggle')));
    await tester.pumpAndSettle();

    expect(cubit.state.autoPauseEnabled, isFalse);
    expect(cubit.state.tempThresholdC, 79);
  });

  testWidgets('clamps the threshold to 40 and 100 °C', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);
    cubit.setAutoPause(true);
    cubit.setTempThreshold(41);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-decrement')),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.tempThresholdC, 40);

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-decrement')),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.tempThresholdC, 40);

    cubit.setTempThreshold(99);
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-increment')),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.tempThresholdC, 100);

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-increment')),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.tempThresholdC, 100);
  });

  testWidgets('ignores threshold taps while auto-pause is off', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('temp-threshold-increment')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(cubit.state.tempThresholdC, 80);
  });

  testWidgets('toggles force and always shows the driver warning', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.textContaining('inestabilizar el driver'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('force-toggle')));
    await tester.pumpAndSettle();

    expect(cubit.state.force, isTrue);
    expect(find.text('Forzar (--force): activado'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('force-toggle')));
    await tester.pumpAndSettle();

    expect(cubit.state.force, isFalse);
    expect(find.text('Forzar (--force)'), findsOneWidget);
  });

  testWidgets('shows the SoC thermal_zone0 row and the status timer', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _readyCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('sensor del SoC (thermal_zone0)'), findsOneWidget);
    expect(find.textContaining('hwmon es solo informativo'), findsOneWidget);
    expect(find.text('cada 2 s'), findsOneWidget);
    expect(find.textContaining('Aviso a 75 °C'), findsOneWidget);
  });
}
