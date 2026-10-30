import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/profile_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => ProfileStep(state: state, cubit: cubit),
      ),
    ),
  );
}

HashcatOptionCard _card(WidgetTester tester, String id) {
  return tester.widget<HashcatOptionCard>(
    find.byKey(ValueKey<String>('profile-$id')),
  );
}

void main() {
  testWidgets('renders the four profiles with -w, -O and rules', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    for (final profile in HashcatEffortProfile.values) {
      expect(
        find.text('${profile.label} · -w ${profile.workloadProfile}'),
        findsOneWidget,
      );
    }
    expect(find.text('-O activado · Reglas: Básicas'), findsNWidgets(2));
    expect(find.text('-O desactivado · Reglas: Básicas, Años'), findsOneWidget);
    expect(find.text('-O desactivado · Reglas: Combinaciones'), findsOneWidget);
    expect(
      find.textContaining('Bajo consumo: el equipo se mantiene responsivo'),
      findsOneWidget,
    );
    expect(
      find.text('Cobertura máxima: el equipo trabaja a plena carga.'),
      findsOneWidget,
    );
  });

  testWidgets('highlights the selected profile and applies a new one', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(_card(tester, 'balanced').selected, isTrue);
    expect(_card(tester, 'maximum').selected, isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('profile-maximum')));
    await tester.pumpAndSettle();

    expect(cubit.state.profile, HashcatEffortProfile.maximum);
    expect(_card(tester, 'maximum').selected, isTrue);
    expect(_card(tester, 'balanced').selected, isFalse);
    expect(cubit.state.selectedRuleIds, ['combo']);
  });

  testWidgets('keeps custom rules when changing profile', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);
    cubit.toggleRule('leet');

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(
      find.text('Tus reglas personalizadas se mantienen al cambiar de perfil.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey<String>('profile-light')));
    await tester.pumpAndSettle();

    expect(cubit.state.profile, HashcatEffortProfile.light);
    expect(cubit.state.selectedRuleIds, containsAll(['basic', 'leet']));
  });
}
