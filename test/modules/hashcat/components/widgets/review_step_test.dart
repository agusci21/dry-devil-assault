import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/steps/review_step.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _network = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 2,
  pmkidCount: 1,
);

const _seed = HashcatLaunchData(
  targetLabel: 'Casa',
  hashPath: '/tmp/a.hc22000',
  hashCount: 2,
  networks: [_network],
  autoStopped: false,
);

const _rockyou = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
);

FakeHashcatService _service() {
  return FakeHashcatService()
    ..wordlistsOutput = const HashcatWordlistsSuccess(
      HashcatWordlistCatalog(wordlists: [_rockyou], ssidCandidates: ['Casa']),
    );
}

Future<HashcatCubit> _ready({FakeHashcatService? service}) async {
  final cubit = buildHashcatCubit(service: service ?? _service(), seed: _seed);
  await cubit.load();
  cubit.goToStep(HashcatWizardStep.review);
  return cubit;
}

Widget _host(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => ReviewStep(state: state, cubit: cubit),
      ),
    ),
  );
}

DdButton _startButton(WidgetTester tester) {
  return tester.widget<DdButton>(
    find.byKey(const ValueKey<String>('review-start')),
  );
}

String _commandText(WidgetTester tester) {
  return tester
      .widget<DdText>(find.byKey(const ValueKey<String>('review-command')))
      .text;
}

void main() {
  testWidgets('summarizes the draft and shows the command with rules', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _ready();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(find.text('Casa · AA:BB:CC:DD:EE:FF · 2 hashes'), findsOneWidget);
    expect(find.text('Equilibrado · -w 2 · -O activado'), findsOneWidget);
    expect(find.text('rockyou.txt · Sistema'), findsOneWidget);
    expect(find.text('Básicas'), findsOneWidget);
    expect(find.text('Cortex-A53 · CPU'), findsOneWidget);
    expect(find.text('22000 · WPA/PMKID'), findsOneWidget);
    expect(find.text('Desactivada · umbral conservado: 80 °C'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(_startButton(tester).onPressed, isNotNull);
    expect(
      find.textContaining('se puede reanudar desde "Jobs guardados"'),
      findsOneWidget,
    );

    final command = _commandText(tester);
    expect(command, startsWith('hashcat '));
    expect(command, contains('-m 22000'));
    expect(
      command,
      matches(RegExp(r'(^|\s)-r\s+<resources>/rules/dd_basic\.rule')),
    );
    expect(
      command,
      isNot(matches(RegExp(r'(^|\s)-r\s+<resources>/rules/dd_years\.rule'))),
    );
  });

  testWidgets('omits -r when no rules are selected', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _ready();
    addTearDown(cubit.close);
    cubit.toggleRule('basic');

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(cubit.state.selectedRuleIds, isEmpty);
    expect(find.text('Sin reglas'), findsOneWidget);
    expect(_commandText(tester), isNot(matches(RegExp(r'(^|\s)-r(\s|$)'))));
  });

  testWidgets('shows the enabled auto-pause and the SSID dictionary', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _ready();
    addTearDown(cubit.close);
    cubit.setAutoPause(true);
    cubit.setUseSsidDictionary(true);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(
      find.text('Activada · pausa a 80 °C · aviso a 75 °C'),
      findsOneWidget,
    );
    expect(
      find.text(
        'SSID del objetivo · ${cubit.state.ssidCandidates.length} candidatos',
      ),
      findsOneWidget,
    );
  });

  testWidgets('lists capture, dictionary and device blockers without keys', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit(service: FakeHashcatService());
    addTearDown(cubit.close);
    cubit.goToStep(HashcatWizardStep.review);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    expect(
      find.textContaining('Seleccioná una captura con hashes.'),
      findsOneWidget,
    );
    expect(find.textContaining('Seleccioná un diccionario.'), findsOneWidget);
    expect(find.textContaining('Seleccioná un dispositivo.'), findsOneWidget);
    expect(find.textContaining('_required'), findsNothing);
    expect(find.textContaining('Completá la captura'), findsOneWidget);
    expect(_startButton(tester).onPressed, isNull);
  });

  testWidgets('lists the invalid configuration blocker', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = await _ready();
    addTearDown(cubit.close);
    cubit.setTempThreshold(10);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('La configuración tiene valores inválidos.'),
      findsOneWidget,
    );
    expect(_startButton(tester).onPressed, isNull);
  });

  testWidgets('starts once and blocks a second tap while starting', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = await _ready(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('review-start')));
    await tester.tap(
      find.byKey(const ValueKey<String>('review-start')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(service.startCalls, 1);
  });

  testWidgets('shows the running state and disables the start button', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = await _ready(service: service);
    addTearDown(cubit.close);
    service.startOutput = HashcatStartSuccess(
      buildJob(status: HashcatJobStatus.running),
    );

    await tester.pumpWidget(_host(cubit));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('review-start')));
    await tester.pumpAndSettle();

    expect(service.startCalls, 1);
    expect(cubit.state.isRunning, isTrue);
    expect(find.text('En ejecución'), findsOneWidget);
    expect(
      find.textContaining('El trabajo ya está en ejecución'),
      findsOneWidget,
    );
    expect(_startButton(tester).onPressed, isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('review-start')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(service.startCalls, 1);
  });
}
