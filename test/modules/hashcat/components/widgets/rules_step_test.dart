import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/rules_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => RulesStep(state: state, cubit: cubit),
      ),
    ),
  );
}

HashcatOptionCard _card(WidgetTester tester, String id) {
  return tester.widget<HashcatOptionCard>(
    find.byKey(ValueKey<String>('rule-$id')),
  );
}

void main() {
  testWidgets('lists every rule and preselects the profile default', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Reglas del perfil Equilibrado'), findsOneWidget);
    for (final rule in HashcatRuleCatalog.all) {
      expect(find.text(rule.label), findsOneWidget);
      expect(find.text(rule.fileName), findsOneWidget);
    }
    expect(
      find.text('Añade sufijos y variantes del nombre de la red al SSID.'),
      findsOneWidget,
    );
    expect(find.text('Restablecer reglas del perfil'), findsNothing);

    expect(_card(tester, 'basic').selected, isTrue);
    expect(_card(tester, 'years').selected, isFalse);
  });

  testWidgets('toggles a rule on and off', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('rule-years')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedRuleIds, contains('years'));
    expect(cubit.state.rulesCustomized, isTrue);
    expect(_card(tester, 'years').selected, isTrue);
    expect(find.text('Reglas personalizadas'), findsOneWidget);
    expect(find.text('Restablecer reglas del perfil'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('rule-years')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedRuleIds, isNot(contains('years')));
    expect(_card(tester, 'years').selected, isFalse);
  });

  testWidgets('warns without rules and resets to the profile rules', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('rule-basic')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedRuleIds, isEmpty);
    expect(find.textContaining('No hay reglas seleccionadas'), findsOneWidget);

    await tester.tap(find.text('Restablecer reglas del perfil'));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedRuleIds, ['basic']);
    expect(cubit.state.rulesCustomized, isFalse);
    expect(find.textContaining('No hay reglas seleccionadas'), findsNothing);
    expect(find.text('Restablecer reglas del perfil'), findsNothing);
  });
}
