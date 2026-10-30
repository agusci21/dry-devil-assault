import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/dictionary_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _rockyou = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
  sizeBytes: 2 * 1024 * 1024,
);

const _common = HashcatWordlist(
  name: 'common.txt',
  path: '/words/common.txt',
  source: HashcatWordlistSource.bundled,
);

const _custom = HashcatWordlist(
  name: 'mi_lista.txt',
  path: '/home/pi/mi_lista.txt',
  source: HashcatWordlistSource.custom,
  sizeBytes: 1024,
);

FakeHashcatService _service({List<String> ssidCandidates = const ['MiRed']}) {
  return FakeHashcatService()
    ..wordlistsOutput = HashcatWordlistsSuccess(
      HashcatWordlistCatalog(
        wordlists: const [_rockyou, _common, _custom],
        ssidCandidates: ssidCandidates,
      ),
    );
}

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => DictionaryStep(state: state, cubit: cubit),
      ),
    ),
  );
}

HashcatOptionCard _card(WidgetTester tester, String key) {
  return tester.widget<HashcatOptionCard>(find.byKey(ValueKey<String>(key)));
}

void main() {
  testWidgets('lists system, bundled and custom dictionaries', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service());
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('rockyou.txt'), findsOneWidget);
    expect(find.text('Origen: Sistema'), findsOneWidget);
    expect(find.text('Tamaño: 2.0 MB'), findsOneWidget);
    expect(
      find.text('Origen: Incluido (recomendado para empezar)'),
      findsOneWidget,
    );
    expect(find.text('Origen: Personalizado'), findsOneWidget);
    expect(find.text('Tamaño: desconocido'), findsOneWidget);
    expect(find.text('Candidatos generados: 1'), findsOneWidget);
    expect(_card(tester, 'wordlist-0').selected, isTrue);
  });

  testWidgets('selects a dictionary by index', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service());
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('wordlist-2')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedWordlistIndex, 2);
    expect(_card(tester, 'wordlist-2').selected, isTrue);
    expect(_card(tester, 'wordlist-0').selected, isFalse);
  });

  testWidgets('toggles the SSID dictionary on and off', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: _service());
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('ssid-dictionary')));
    await tester.pumpAndSettle();

    expect(cubit.state.useSsidDictionary, isTrue);
    expect(_card(tester, 'ssid-dictionary').selected, isTrue);
    expect(_card(tester, 'wordlist-0').selected, isFalse);

    await tester.tap(find.byKey(const ValueKey<String>('ssid-dictionary')));
    await tester.pumpAndSettle();

    expect(cubit.state.useSsidDictionary, isFalse);
    expect(_card(tester, 'wordlist-0').selected, isTrue);
  });

  testWidgets('warns when the SSID generated no candidates', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(
      service: _service(ssidCandidates: const []),
    );
    addTearDown(cubit.close);
    await cubit.load();
    cubit.setUseSsidDictionary(true);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Candidatos generados: 0'), findsOneWidget);
    expect(find.textContaining('No se generaron candidatos'), findsOneWidget);
  });

  testWidgets('shows an alert when there are no dictionaries', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: FakeHashcatService());
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.textContaining('No hay diccionarios'), findsOneWidget);
    expect(find.textContaining('/usr/share/wordlists'), findsOneWidget);
  });

  testWidgets('shows the loading state while listing dictionaries', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final gate = Completer<void>();
    final service = _service()..gate = gate;
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    unawaited(cubit.load());
    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Buscando diccionarios…'), findsOneWidget);
    expect(_card(tester, 'ssid-dictionary').selected, isFalse);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Buscando diccionarios…'), findsNothing);
  });

  testWidgets('shows the service error for dictionaries', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..wordlistsOutput = const HashcatWordlistsFailed(GenericError());
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('unexpected_error'), findsOneWidget);
  });
}
