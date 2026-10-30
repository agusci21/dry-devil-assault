import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/wizard_header.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

import '../../hashcat_test_helpers.dart';

Widget _header(HashcatCubit cubit) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => WizardHeader(state: state, cubit: cubit),
      ),
    ),
  );
}

DdButton _button(WidgetTester tester, String label) {
  return tester.widget<DdButton>(find.widgetWithText(DdButton, label));
}

void main() {
  testWidgets('labels every step in Spanish with its position', (tester) async {
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_header(cubit));
    await tester.pump();

    for (var index = 0; index < HashcatWizardStep.values.length; index++) {
      final step = HashcatWizardStep.values[index];
      cubit.goToStep(step);
      await tester.pumpAndSettle();

      expect(find.text('Paso ${index + 1}/7 · ${step.label}'), findsOneWidget);
    }
  });

  testWidgets('disables back on the first step', (tester) async {
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_header(cubit));
    await tester.pump();

    expect(cubit.state.step, HashcatWizardStep.hashSource);
    expect(_button(tester, 'Atrás').onPressed, isNull);
    expect(_button(tester, 'Siguiente').onPressed, isNotNull);
  });

  testWidgets('taps delegate navigation to the cubit', (tester) async {
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_header(cubit));
    await tester.pump();

    await tester.tap(find.text('Siguiente'));
    await tester.pump();

    expect(cubit.state.step, HashcatWizardStep.profile);

    await tester.tap(find.text('Atrás'));
    await tester.pump();

    expect(cubit.state.step, HashcatWizardStep.hashSource);
  });

  testWidgets('disables next on the review step', (tester) async {
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_header(cubit));
    await tester.pump();

    cubit.goToStep(HashcatWizardStep.review);
    await tester.pumpAndSettle();

    expect(_button(tester, 'Siguiente').onPressed, isNull);
    expect(_button(tester, 'Atrás').onPressed, isNotNull);
  });

  testWidgets('keeps every navigation target at least 48 lpx tall', (
    tester,
  ) async {
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_header(cubit));
    await tester.pump();

    for (final label in ['Atrás', 'Siguiente']) {
      final size = tester.getSize(find.widgetWithText(DdButton, label));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });
}
