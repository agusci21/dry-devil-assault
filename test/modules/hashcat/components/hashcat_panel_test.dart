import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/hashcat_panel.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashes_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/jobs_view.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/run_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';

import '../../../test_helpers.dart';
import '../hashcat_test_helpers.dart';

const _network = HandshakeNetwork(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  eapolCount: 1,
  pmkidCount: 1,
);

const _capture = HashcatLaunchData(
  targetLabel: 'MiRed',
  hashPath: '/tmp/a.hc22000',
  hashCount: 2,
  networks: [_network],
  autoStopped: true,
);

const _rockyou = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
);

const _catalog = HashcatWordlistCatalog(
  wordlists: [_rockyou],
  ssidCandidates: ['MiRed'],
);

FakeHashcatService _service() {
  return FakeHashcatService()
    ..wordlistsOutput = const HashcatWordlistsSuccess(_catalog);
}

HashcatCubit _cubit({
  FakeHashcatService? service,
  HashcatLaunchData? seed = _capture,
}) {
  return buildHashcatCubit(service: service ?? _service(), seed: seed);
}

Widget _panel({
  required HashcatCubit cubit,
  HashcatLaunchData? data = _capture,
  VoidCallback? onReconnect,
  bool monitorMode = false,
  String? message,
}) {
  return wrap(
    SizedBox(
      height: 600,
      child: HashcatPanel(
        cubit: cubit,
        data: data,
        onReconnect: onReconnect,
        monitorMode: monitorMode,
        message: message,
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _scrollKey(WidgetTester tester) {
  final area = tester.widget<DdScrollArea>(find.byType(DdScrollArea));
  return (area.key! as ValueKey<String>).value;
}

bool _navSelected(WidgetTester tester, String key) {
  return tester.widget<DdButton>(find.byKey(ValueKey<String>(key))).selected;
}

void main() {
  testWidgets('shows the loading indicator while the draft has no data', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final gate = Completer<void>();
    final service = _service()..gate = gate;
    final cubit = _cubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit, data: null));
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Cargando hashcat…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('shows a retry alert when starting fails without a job', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = _cubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    service.startOutput = const HashcatStartFailed(
      CouldNotExecute('hashcat_no_disponible'),
    );
    cubit.goToStep(HashcatWizardStep.review);
    await tester.pump();
    await cubit.start();
    await tester.pumpAndSettle();

    expect(find.text('hashcat_no_disponible'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    await _tap(tester, find.text('Reintentar'));

    expect(service.startCalls, 2);
  });

  testWidgets('renders the wizard seeded with the capture context', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    expect(find.text('Paso 1/7 · Hash'), findsOneWidget);
    expect(find.text('Origen de hashes'), findsOneWidget);
    expect(find.text('Objetivo: MiRed'), findsOneWidget);
    expect(find.text('2 hashes · 1 red'), findsOneWidget);
    expect(find.text('/tmp/a.hc22000'), findsOneWidget);
  });

  testWidgets('navigates forward and backward through the wizard', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Siguiente'));
    expect(find.text('Paso 2/7 · Perfil'), findsOneWidget);
    expect(find.text('Perfil de esfuerzo'), findsOneWidget);

    await _tap(tester, find.text('Atrás'));
    expect(find.text('Paso 1/7 · Hash'), findsOneWidget);
    expect(find.text('Origen de hashes'), findsOneWidget);
  });

  testWidgets('renders the dictionary step', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    cubit.goToStep(HashcatWizardStep.dictionary);
    await tester.pumpAndSettle();

    expect(find.text('Paso 3/7 · Diccionario'), findsOneWidget);
    expect(find.text('Diccionario basado en el SSID'), findsOneWidget);
  });

  testWidgets('shows message, monitor mode and reconnects', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);
    var reconnects = 0;

    await tester.pumpWidget(
      _panel(
        cubit: cubit,
        onReconnect: () => reconnects++,
        monitorMode: true,
        message: 'Adaptador restaurado',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Modo monitor activo'), findsOneWidget);
    expect(find.text('Adaptador restaurado'), findsOneWidget);
    expect(find.text('Volver a modo gestionado'), findsOneWidget);

    await _tap(tester, find.text('Volver a modo gestionado'));

    expect(reconnects, 1);
  });

  testWidgets('uses the reconnect label in managed mode', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit, onReconnect: () {}));
    await tester.pumpAndSettle();

    expect(find.text('Reconectar WiFi'), findsOneWidget);
    expect(find.text('Modo monitor activo'), findsNothing);
  });

  testWidgets('navigates between wizard, hashes and saved jobs', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = _cubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();
    expect(service.loadCalls, 1);

    expect(find.byType(HashesView), findsNothing);
    expect(find.byType(JobsView), findsNothing);
    expect(_scrollKey(tester), 'hashcat-hashSource-idle-wizard');
    expect(_navSelected(tester, 'hashcat-nav-wizard'), isTrue);

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-hashes')));
    await tester.pumpAndSettle();
    expect(find.byType(HashesView), findsOneWidget);
    expect(find.byKey(const ValueKey('hash-card-0')), findsOneWidget);
    expect(_scrollKey(tester), 'hashcat-hashSource-idle-hashes');
    expect(_navSelected(tester, 'hashcat-nav-hashes'), isTrue);
    expect(_navSelected(tester, 'hashcat-nav-wizard'), isFalse);
    // Opening the view refreshes sources and jobs exactly once.
    final loadsAfterHashes = service.loadCalls;
    expect(loadsAfterHashes, 2);
    await tester.pump();
    await tester.pump();
    expect(service.loadCalls, loadsAfterHashes);

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-jobs')));
    await tester.pumpAndSettle();
    expect(find.byType(JobsView), findsOneWidget);
    expect(find.byKey(const ValueKey('jobs-empty')), findsOneWidget);
    expect(_scrollKey(tester), 'hashcat-hashSource-idle-jobs');
    expect(_navSelected(tester, 'hashcat-nav-jobs'), isTrue);
    // Opening the view refreshes the history exactly once.
    final loadsAfterJobs = service.loadCalls;
    expect(loadsAfterJobs, loadsAfterHashes + 1);
    await tester.pump();
    await tester.pump();
    expect(service.loadCalls, loadsAfterJobs);

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-wizard')));
    await tester.pumpAndSettle();
    expect(find.byType(JobsView), findsNothing);
    expect(find.byType(HashesView), findsNothing);
    expect(find.text('Paso 1/7 · Hash'), findsOneWidget);
    expect(_scrollKey(tester), 'hashcat-hashSource-idle-wizard');
    expect(_navSelected(tester, 'hashcat-nav-wizard'), isTrue);
  });

  testWidgets('shows start blockers in the review step', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit(service: FakeHashcatService());
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    cubit.goToStep(HashcatWizardStep.review);
    await tester.pumpAndSettle();

    expect(find.text('Seleccioná un diccionario.'), findsOneWidget);
  });

  testWidgets('shows the run view once the job starts', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = _cubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    service.startOutput = HashcatStartSuccess(
      buildJob(status: HashcatJobStatus.running),
    );
    cubit.goToStep(HashcatWizardStep.review);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Iniciar'));

    expect(find.byType(RunView), findsOneWidget);
  });

  testWidgets('opens hashes and jobs during a run and returns to it', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = _cubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    service.startOutput = HashcatStartSuccess(
      buildJob(status: HashcatJobStatus.running),
    );
    cubit.goToStep(HashcatWizardStep.review);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Iniciar'));
    expect(find.byType(RunView), findsOneWidget);
    expect(_scrollKey(tester), 'hashcat-review-running-wizard');

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-hashes')));
    await tester.pumpAndSettle();
    expect(find.byType(HashesView), findsOneWidget);
    expect(find.byType(RunView), findsNothing);
    expect(_scrollKey(tester), 'hashcat-review-running-hashes');

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-jobs')));
    await tester.pumpAndSettle();
    expect(find.byType(JobsView), findsOneWidget);
    expect(_scrollKey(tester), 'hashcat-review-running-jobs');

    await _tap(tester, find.byKey(const ValueKey('hashcat-nav-wizard')));
    await tester.pumpAndSettle();
    expect(find.byType(RunView), findsOneWidget);
    expect(find.byType(HashesView), findsNothing);
    expect(_scrollKey(tester), 'hashcat-review-running-wizard');
  });

  testWidgets('does not close an injected cubit', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(cubit.isClosed, isFalse);
    await cubit.close();
  });

  testWidgets('closes the cubit resolved from the IoC container', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    final cubit = _cubit();
    injector.registerFactory<HashcatCubit>(() => cubit);
    addTearDown(IoCManager.reset);

    await tester.pumpWidget(
      wrap(const SizedBox(height: 600, child: HashcatPanel())),
    );
    await tester.pumpAndSettle();
    expect(cubit.isClosed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(cubit.isClosed, isTrue);
  });

  testWidgets('header buttons keep the minimum touch target', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = _cubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_panel(cubit: cubit));
    await tester.pumpAndSettle();

    for (final label in ['Atrás', 'Siguiente']) {
      final size = tester.getSize(find.widgetWithText(DdButton, label));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });
}
