import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_metric_dial.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/run_view.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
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

const _wordlist = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
);

FakeHashcatService _service() {
  return FakeHashcatService()
    ..wordlistsOutput = const HashcatWordlistsSuccess(
      HashcatWordlistCatalog(wordlists: [_wordlist], ssidCandidates: ['Casa']),
    );
}

Future<HashcatCubit> _loadCubit({FakeHashcatService? service}) async {
  final cubit = buildHashcatCubit(service: service ?? _service(), seed: _seed);
  await cubit.load();
  cubit.goToStep(HashcatWizardStep.review);
  return cubit;
}

void main() {
  testWidgets('shows a readable status for every phase', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    final cases = <(HashcatPhase, HashcatJobStatus, String)>[
      (HashcatPhase.starting, HashcatJobStatus.running, 'Iniciando…'),
      (HashcatPhase.running, HashcatJobStatus.running, 'Ejecutando'),
      (HashcatPhase.paused, HashcatJobStatus.paused, 'Pausado'),
      (HashcatPhase.finished, HashcatJobStatus.completed, 'Completado'),
      (HashcatPhase.finished, HashcatJobStatus.exhausted, 'Agotado'),
      (HashcatPhase.finished, HashcatJobStatus.stopped, 'Detenido'),
      (HashcatPhase.failed, HashcatJobStatus.failed, 'Falló'),
    ];

    for (final (phase, jobStatus, label) in cases) {
      await tester.pumpWidget(
        _host(_state(phase: phase, jobStatus: jobStatus), cubit),
      );
      await tester.pump();

      expect(find.text(label), findsOneWidget, reason: '$phase/$jobStatus');
    }
  });

  testWidgets('shows the thermal pause status', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          phase: HashcatPhase.paused,
          jobStatus: HashcatJobStatus.pausedThermal,
          pausedByThermal: true,
          temperatureC: 82,
          tempThresholdC: 80,
          autoPauseEnabled: true,
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.text('Pausado por temperatura'), findsOneWidget);
    await _expand(tester, 'Detalles');
    expect(find.text('Pausado para proteger el equipo'), findsOneWidget);
    expect(find.text('Pausa automática a 80 °C'), findsOneWidget);
  });

  testWidgets('summarizes the active profile and device', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          job: buildJob(
            status: HashcatJobStatus.running,
            profileId: 'intense',
            deviceName: 'GeForce GTX 1050',
            deviceType: HashcatDeviceType.gpu,
          ),
        ),
        cubit,
      ),
    );
    await tester.pump();

    await _expand(tester, 'Detalles');
    expect(find.text('Intenso'), findsOneWidget);
    expect(find.text('GeForce GTX 1050 · GPU'), findsOneWidget);
  });

  testWidgets('falls back when there is no job or device', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(const HashcatState.initial(), cubit));
    await tester.pump();

    expect(find.text('En espera'), findsOneWidget);
    expect(find.text('Equilibrado'), findsNothing);
    await _expand(tester, 'Detalles');
    expect(find.text('Equilibrado'), findsOneWidget);
    expect(find.text('Sin dispositivo'), findsOneWidget);
    expect(find.text('No disponible'), findsOneWidget);
  });

  testWidgets('waits for the first status snapshot', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          phase: HashcatPhase.running,
          jobStatus: HashcatJobStatus.running,
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.text('Esperando datos…'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('run-percent')), findsNothing);
  });

  testWidgets('renders progress, speed and ETA from the snapshot', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          jobStatus: HashcatJobStatus.running,
          progressDone: 500,
          progressTotal: 1000,
          speedHps: 2.5e6,
          etaSeconds: 3661,
        ),
        cubit,
      ),
    );
    await tester.pump();

    final dial = tester.widget<DdMetricDial>(
      find.byKey(const ValueKey<String>('run-percent')),
    );
    expect(dial.value, 50);
    expect(_row(tester, 'run-progress').value, '500 / 1.000');
    expect(_row(tester, 'run-speed').value, '2.5 MH/s');
    expect(_row(tester, 'run-eta').value, '01:01:01');
    expect(find.text('Esperando datos…'), findsNothing);
  });

  testWidgets('formats hashes per second with the right unit', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    for (final (speed, expected) in <(double, String)>[
      (950, '950 H/s'),
      (1234, '1.2 kH/s'),
      (1.5e9, '1.5 GH/s'),
    ]) {
      await tester.pumpWidget(
        _host(
          _state(progressDone: 1, progressTotal: 2, speedHps: speed),
          cubit,
        ),
      );
      await tester.pump();

      expect(_row(tester, 'run-speed').value, expected);
    }
  });

  testWidgets('shows a dash for unknown speed and ETA', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(_state(progressDone: 1, progressTotal: 4), cubit),
    );
    await tester.pump();

    expect(_row(tester, 'run-speed').value, '—');
    expect(_row(tester, 'run-eta').value, '—');
  });

  testWidgets('masks findings and toggles the passwords', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          findings: const [HashcatFinding(hash: 'hash-1', password: 'secreto')],
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.text('Hallazgos (1)'), findsOneWidget);
    expect(find.text('se•••to'), findsOneWidget);
    expect(find.text('secreto'), findsNothing);

    await _tap(
      tester,
      find.byKey(const ValueKey<String>('run-toggle-passwords')),
    );

    expect(find.text('secreto'), findsOneWidget);
    expect(find.text('se•••to'), findsNothing);

    await _tap(
      tester,
      find.byKey(const ValueKey<String>('run-toggle-passwords')),
    );

    expect(find.text('se•••to'), findsOneWidget);
  });

  testWidgets('always shows the automatic-save note and restore state', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(_state(), cubit));
    await tester.pump();

    await _expand(tester, 'Detalles');
    expect(find.text('El progreso se guarda automáticamente.'), findsOneWidget);
    expect(find.text('Disponible'), findsOneWidget);
  });

  testWidgets('keeps details and console collapsed until expanded', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          autoPauseEnabled: true,
          temperatureC: 68,
          consoleLines: const [
            HashcatConsoleLine(text: 'Iniciando hashcat', isError: false),
          ],
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('run-details')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('run-console')), findsOneWidget);
    expect(find.text('El progreso se guarda automáticamente.'), findsNothing);
    expect(find.text('Pausa automática a 80 °C'), findsNothing);
    expect(find.text('1 líneas'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('hashcat-console-line-0')),
      findsNothing,
    );

    await _expand(tester, 'Detalles');

    expect(find.text('El progreso se guarda automáticamente.'), findsOneWidget);
    expect(find.text('Pausa automática a 80 °C'), findsOneWidget);

    await _expand(tester, 'Consola');

    expect(
      find.byKey(const ValueKey<String>('hashcat-console-line-0')),
      findsOneWidget,
    );

    await _expand(tester, 'Consola');

    expect(
      find.byKey(const ValueKey<String>('hashcat-console-line-0')),
      findsNothing,
    );
  });

  testWidgets('shows the terminal thermal banner with the threshold', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          phase: HashcatPhase.finished,
          jobStatus: HashcatJobStatus.stopped,
          thermalLevel: HashcatThermalLevel.critical,
          temperatureC: 85,
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('run-thermal-banner')),
      findsOneWidget,
    );
    expect(find.textContaining('umbral 80 °C'), findsOneWidget);
  });

  testWidgets('pauses, resumes and stops through the cubit', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = await _loadCubit(service: service);
    addTearDown(cubit.close);
    service.startOutput = HashcatStartSuccess(
      buildJob(status: HashcatJobStatus.running),
    );
    await cubit.start();

    await tester.pumpWidget(_liveHost(cubit));
    await tester.pump();

    await _tap(tester, find.byKey(const ValueKey<String>('run-pause')));

    expect(service.controlCalls, 1);
    expect(cubit.state.phase, HashcatPhase.paused);
    expect(find.text('Reanudar'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('run-resume')));

    expect(service.controlCalls, 2);
    expect(cubit.state.phase, HashcatPhase.running);

    await _tap(tester, find.byKey(const ValueKey<String>('run-stop')));

    expect(service.controlCalls, 2);
    expect(find.text('Confirmar detener'), findsOneWidget);
    expect(find.text('Tocá otra vez para confirmar.'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('run-stop')));

    expect(service.controlCalls, 3);
    expect(cubit.state.phase, HashcatPhase.finished);
    expect(cubit.state.job?.status, HashcatJobStatus.stopped);
    expect(find.text('Detenido'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('run-back')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('run-new')), findsOneWidget);
  });

  testWidgets('retries a failed job and returns to the wizard', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = _service();
    final cubit = await _loadCubit(service: service);
    addTearDown(cubit.close);
    service.startOutput = const HashcatStartFailed(
      CouldNotExecute('arranque falló'),
    );
    await cubit.start();
    expect(cubit.state.phase, HashcatPhase.failed);

    await tester.pumpWidget(_liveHost(cubit));
    await tester.pump();

    expect(find.text('Falló'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('run-retry')), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('run-retry')));

    expect(service.startCalls, 2);

    await _tap(tester, find.byKey(const ValueKey<String>('run-new')));

    expect(service.loadCalls, 2);
  });

  testWidgets('shortens long hashes in the findings list', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          findings: const [
            HashcatFinding(
              hash: '0123456789abcdef0123456789abcdef01234567',
              password: 'secreto',
            ),
          ],
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.text('0123456789abcdef0123456789abcdef…'), findsOneWidget);
  });

  testWidgets('resets masking and the armed stop when the job changes', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    const findings = [HashcatFinding(hash: 'hash-1', password: 'secreto')];

    await tester.pumpWidget(
      _host(
        _state(
          job: buildJob(id: 'job-1', status: HashcatJobStatus.running),
          findings: findings,
        ),
        cubit,
      ),
    );
    await tester.pump();

    await _tap(
      tester,
      find.byKey(const ValueKey<String>('run-toggle-passwords')),
    );
    expect(find.text('secreto'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('run-stop')));
    expect(find.text('Confirmar detener'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        _state(
          job: buildJob(id: 'job-2', status: HashcatJobStatus.running),
          findings: findings,
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.text('Ver contraseñas'), findsOneWidget);
    expect(find.text('se•••to'), findsOneWidget);
    expect(find.text('Detener'), findsOneWidget);
  });

  testWidgets('keeps a full run view inside the 320x480 kiosk', (tester) async {
    setViewport(tester, const Size(320, 480));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        _state(
          progressDone: 500,
          progressTotal: 1000,
          speedHps: 2.5e6,
          etaSeconds: 3661,
          temperatureC: 68,
          findings: const [HashcatFinding(hash: 'hash-1', password: 'secreto')],
          consoleLines: const [
            HashcatConsoleLine(text: 'Iniciando hashcat', isError: false),
          ],
        ),
        cubit,
      ),
    );
    await tester.pump();

    expect(find.byType(RunView), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Hallazgos (1)'), findsOneWidget);

    await _expand(tester, 'Detalles');
    expect(tester.takeException(), isNull);
    expect(
      find.text('Pausa automática desactivada · no se pausará por temperatura'),
      findsOneWidget,
    );

    await _expand(tester, 'Consola');
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('hashcat-console-line-0')),
      findsOneWidget,
    );
  });

  testWidgets('keeps the actions tappable on the 320x480 kiosk', (
    tester,
  ) async {
    setViewport(tester, const Size(320, 480));
    final service = _service();
    final cubit = await _loadCubit(service: service);
    addTearDown(cubit.close);
    service.startOutput = HashcatStartSuccess(
      buildJob(status: HashcatJobStatus.running),
    );
    await cubit.start();

    await tester.pumpWidget(_liveHost(cubit));
    await tester.pump();

    final pause = find.byKey(const ValueKey<String>('run-pause'));
    expect(pause, findsOneWidget);
    expect(tester.getSize(pause).height, greaterThanOrEqualTo(40));
    expect(find.byKey(const ValueKey<String>('run-stop')), findsOneWidget);

    await _tap(tester, pause);

    expect(cubit.state.phase, HashcatPhase.paused);
    expect(tester.takeException(), isNull);
  });
}

HashcatState _state({
  HashcatPhase phase = HashcatPhase.running,
  HashcatJobStatus jobStatus = HashcatJobStatus.running,
  HashcatJob? job,
  int progressDone = 0,
  int progressTotal = 0,
  double? speedHps,
  int? etaSeconds,
  List<HashcatFinding> findings = const [],
  double? temperatureC,
  HashcatThermalLevel thermalLevel = HashcatThermalLevel.normal,
  bool pausedByThermal = false,
  int tempThresholdC = 80,
  bool autoPauseEnabled = false,
  List<HashcatConsoleLine> consoleLines = const [],
  bool consoleTruncated = false,
}) {
  return const HashcatState.initial().copyWith(
    phase: phase,
    job: job ?? buildJob(status: jobStatus),
    progressDone: progressDone,
    progressTotal: progressTotal,
    speedHps: speedHps,
    etaSeconds: etaSeconds,
    findings: findings,
    temperatureC: temperatureC,
    thermalLevel: thermalLevel,
    pausedByThermal: pausedByThermal,
    tempThresholdC: tempThresholdC,
    autoPauseEnabled: autoPauseEnabled,
    consoleLines: consoleLines,
    consoleTruncated: consoleTruncated,
  );
}

Widget _host(HashcatState state, HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: RunView(state: state, cubit: cubit),
    ),
  );
}

Widget _liveHost(HashcatCubit cubit) {
  return wrap(
    SingleChildScrollView(
      child: BlocBuilder<HashcatCubit, HashcatState>(
        bloc: cubit,
        builder: (context, state) => RunView(state: state, cubit: cubit),
      ),
    ),
  );
}

DdInfoRow _row(WidgetTester tester, String key) {
  return tester.widget<DdInfoRow>(find.byKey(ValueKey<String>(key)));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Expands/collapses a collapsed [DdExpansionPanel] by its header title.
Future<void> _expand(WidgetTester tester, String title) async {
  await _tap(tester, find.text(title).first);
}
