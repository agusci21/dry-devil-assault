import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/hash_source_step.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/option_card.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _network = HandshakeNetwork(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  eapolCount: 1,
  pmkidCount: 1,
);

const _seed = HashcatLaunchData(
  targetLabel: 'MiRed',
  hashPath: '/tmp/mi.hc22000',
  hashCount: 2,
  networks: [_network],
  autoStopped: false,
);

HashcatCubit _cubit({
  HashcatLaunchData? seed = _seed,
  bool withHistory = true,
}) {
  final history = FakeHashcatHistoryService();
  if (withHistory) {
    history.loadOutput = GetHandshakeHistorySuccess([
      buildHashcatRecord(
        id: 'second',
        hashPath: '/tmp/vecina.hc22000',
        targetSsid: 'Vecina',
        targetBssid: '11:22:33:44:55:66',
        hashCount: 3,
      ),
      buildHashcatRecord(
        id: 'broken',
        hashPath: null,
        targetSsid: null,
        targetBssid: '22:33:44:55:66:77',
        hashCount: 0,
      ),
    ]);
  }
  return buildHashcatCubit(seed: seed, history: history);
}

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => HashSourceStep(state: state, cubit: cubit),
      ),
    ),
  );
}

HashcatOptionCard _card(WidgetTester tester, String key) {
  return tester.widget<HashcatOptionCard>(find.byKey(ValueKey<String>(key)));
}

void main() {
  testWidgets('lists captures and highlights the preselected one', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('MiRed'), findsOneWidget);
    expect(find.text('Vecina'), findsOneWidget);
    expect(find.text('(sin SSID)'), findsOneWidget);
    expect(find.textContaining('BSSID: aa:bb:cc:dd:ee:ff'), findsOneWidget);
    expect(find.textContaining('BSSID: 11:22:33:44:55:66'), findsOneWidget);
    expect(find.text('No disponible: falta el .hc22000'), findsOneWidget);

    expect(_card(tester, 'hash-source-0').selected, isTrue);
    expect(_card(tester, 'hash-source-1').selected, isFalse);
  });

  testWidgets('taps an available capture and selects its index', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('hash-source-1')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedHashIndex, 1);
    expect(_card(tester, 'hash-source-1').selected, isTrue);
  });

  testWidgets('blocks a capture without a hash file', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(_card(tester, 'hash-source-2').onTap, isNull);

    await tester.tap(find.byKey(const ValueKey<String>('hash-source-2')));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedHashIndex, 0);
  });

  testWidgets('shows an alert when there are no captures', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit(seed: null, withHistory: false);
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.textContaining('No hay capturas con hashes'), findsOneWidget);
    expect(find.byType(HashcatOptionCard), findsNothing);
  });

  testWidgets('warns when the capture stopped automatically', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit(
      seed: const HashcatLaunchData(
        targetLabel: 'MiRed',
        hashPath: '/tmp/mi.hc22000',
        hashCount: 2,
        networks: [_network],
        autoStopped: true,
      ),
      withHistory: false,
    );
    addTearDown(cubit.close);
    await cubit.load();

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.textContaining('se detuvo automáticamente'), findsOneWidget);
  });
}
