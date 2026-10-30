import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/hashes_view.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_hash_catalog.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

const _network = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 2,
  pmkidCount: 0,
);

const _finding = HashcatFinding(
  hash: '1234567890abcdef1234',
  password: 'secreto',
);

HashcatHashSource _source({
  String id = 'src',
  String path = '/hashes/a.hc22000',
  String? ssid = 'Casa',
  String? bssid,
  int hashCount = 2,
  DateTime? captureAt,
  int? channel,
  List<HandshakeNetwork> networks = const [],
}) {
  return HashcatHashSource(
    id: id,
    label: ssid ?? 'Captura',
    subtitle: '',
    hashPath: path,
    hashCount: hashCount,
    ssid: ssid,
    networks: networks,
    bssid: bssid,
    captureAt: captureAt,
    channel: channel,
  );
}

HashcatState _state({
  List<HashcatHashSource> sources = const [],
  List<HashcatJob> jobs = const [],
  bool jobsLoading = false,
  AppError? error,
}) {
  return HashcatState.initial().copyWith(
    hashSources: sources,
    jobs: jobs,
    jobsLoading: jobsLoading,
    error: error,
  );
}

/// Two captures, four hashes, one cracked, one pending and three attempts.
HashcatState _summaryState() {
  final older = DateTime.utc(2026, 2, 1, 8);
  final newest = DateTime.utc(2026, 2, 2, 10);
  return _state(
    sources: [
      _source(
        id: 'a',
        path: '/hashes/a.hc22000',
        ssid: 'Casa',
        hashCount: 2,
        captureAt: newest,
        channel: 6,
        networks: const [_network],
      ),
      _source(
        id: 'b',
        path: '/hashes/b.hc22000',
        ssid: 'Vecina',
        hashCount: 2,
        captureAt: older,
      ),
    ],
    jobs: [
      buildJob(
        id: 'job-a',
        status: HashcatJobStatus.completed,
        hashPath: '/hashes/a.hc22000',
        findings: const [_finding],
        createdAt: newest.add(const Duration(minutes: 1)),
      ),
      buildJob(
        id: 'job-b1',
        status: HashcatJobStatus.exhausted,
        hashPath: '/hashes/b.hc22000',
        createdAt: older.add(const Duration(hours: 1)),
      ),
      buildJob(
        id: 'job-b2',
        status: HashcatJobStatus.exhausted,
        hashPath: '/hashes/b.hc22000',
        createdAt: older,
      ),
    ],
  );
}

Widget _host(
  HashcatCubit cubit, {
  HashcatState? state,
  Size size = const Size(1000, 700),
}) {
  return wrap(
    SizedBox(
      width: size.width,
      height: size.height,
      child: DdScrollArea(
        child: state == null
            ? BlocBuilder<HashcatCubit, HashcatState>(
                bloc: cubit,
                builder: (context, next) =>
                    HashesView(state: next, cubit: cubit),
              )
            : HashesView(state: state, cubit: cubit),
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

void main() {
  testWidgets('shows a loading indicator while hashes load', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final gate = Completer<void>();
    final service = FakeHashcatService()..gate = gate;
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('hashes-loading')),
      findsOneWidget,
    );
    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Cargando hashes…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('shows the history error and retries the refresh', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    const failure = NotFound('hashes_down');
    final service = FakeHashcatService()
      ..jobsOutput = const HashcatJobsFailed(failure);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('hashes-error')), findsOneWidget);
    expect(find.text('hashes_down'), findsOneWidget);

    final calls = service.loadCalls;
    await _tap(tester, find.text('Reintentar'));

    expect(service.loadCalls, calls + 1);
  });

  testWidgets('shows the empty state when there are no captures', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('hashes-empty')), findsOneWidget);
    expect(find.textContaining('No hay hashes capturados'), findsOneWidget);
  });

  testWidgets('summarizes captures, hashes, status and attempts', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: _summaryState()));
    await tester.pumpAndSettle();

    expect(find.text('Capturas 2'), findsOneWidget);
    expect(find.text('Hashes 4'), findsOneWidget);
    expect(find.text('Crackeados 1'), findsOneWidget);
    expect(find.text('Pendientes 1'), findsOneWidget);
    expect(find.text('Intentos 3'), findsOneWidget);
  });

  testWidgets('keeps capture details collapsed until requested', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: _summaryState()));
    await tester.pumpAndSettle();

    expect(find.text('Detalles de la captura'), findsNWidgets(2));
    expect(find.text('Archivo, canal y redes'), findsNWidgets(2));
    expect(find.text('a.hc22000'), findsNothing);
    expect(find.text('Canal'), findsNothing);

    await _tap(tester, find.text('Detalles de la captura').first);

    expect(find.text('a.hc22000'), findsOneWidget);
    expect(find.text('Canal'), findsOneWidget);
    expect(find.text('Hashes'), findsOneWidget);
    expect(find.text('b.hc22000'), findsNothing);
  });

  testWidgets('renders every capture status with semantics', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final semantics = tester.ensureSemantics();
    final base = DateTime.utc(2026, 2, 1, 8);
    final paths = {
      for (final status in HashcatCaptureStatus.values)
        status: '/hashes/${status.name}.hc22000',
    };
    final jobs = <HashcatJob>[
      buildJob(
        id: 'cracked',
        status: HashcatJobStatus.completed,
        hashPath: paths[HashcatCaptureStatus.cracked]!,
        findings: const [_finding],
        createdAt: base,
      ),
      buildJob(
        id: 'running',
        status: HashcatJobStatus.running,
        hashPath: paths[HashcatCaptureStatus.inProgress]!,
        createdAt: base,
      ),
      buildJob(
        id: 'paused',
        status: HashcatJobStatus.paused,
        hashPath: paths[HashcatCaptureStatus.paused]!,
        createdAt: base,
      ),
      buildJob(
        id: 'exhausted',
        status: HashcatJobStatus.exhausted,
        hashPath: paths[HashcatCaptureStatus.unsuccessful]!,
        createdAt: base,
      ),
    ];
    final sources = [
      for (final status in HashcatCaptureStatus.values)
        _source(
          id: status.name,
          path: paths[status]!,
          ssid: 'Red ${status.name}',
          hashCount: 1,
          captureAt: base.add(Duration(hours: status.index)),
        ),
    ];
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(
        cubit,
        state: _state(sources: sources, jobs: jobs),
      ),
    );
    await tester.pumpAndSettle();

    for (final status in HashcatCaptureStatus.values) {
      expect(
        find.bySemanticsLabel('Estado: ${status.label}'),
        findsOneWidget,
        reason: status.name,
      );
      expect(find.text(status.label), findsWidgets, reason: status.name);
    }
    semantics.dispose();
  });

  testWidgets('masks the password until the operator reveals it', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: _summaryState()));
    await tester.pumpAndSettle();

    expect(find.text('Contraseña encontrada'), findsOneWidget);
    expect(find.text(_finding.maskedPassword), findsOneWidget);
    expect(find.text(_finding.password), findsNothing);

    await _tap(tester, find.byKey(const ValueKey<String>('hash-reveal-0')));

    expect(find.text(_finding.password), findsOneWidget);
    expect(find.text('Ocultar contraseña'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('hash-reveal-0')));

    expect(find.text(_finding.password), findsNothing);
    expect(find.text(_finding.maskedPassword), findsOneWidget);
    expect(find.text('Ver contraseña'), findsOneWidget);
  });

  testWidgets('shows old and new attempts without leaking the password', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    const path = '/hashes/two.hc22000';
    final old = buildJob(
      id: 'old',
      status: HashcatJobStatus.exhausted,
      hashPath: path,
      createdAt: DateTime.utc(2026, 2, 1, 8),
    );
    final fresh = buildJob(
      id: 'new',
      status: HashcatJobStatus.completed,
      hashPath: path,
      findings: const [_finding],
      createdAt: DateTime.utc(2026, 2, 2, 8),
      wordlistPath: '/words/otra.txt',
      ruleIds: const [],
    );
    final state = _state(
      sources: [_source(path: path)],
      jobs: [old, fresh],
    );
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: state));
    await tester.pumpAndSettle();

    expect(find.text('Intentos (2)'), findsOneWidget);

    await _tap(tester, find.text('Intentos (2)'));

    expect(
      find.byKey(const ValueKey<String>('hash-attempt-0-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('hash-attempt-0-1')),
      findsOneWidget,
    );
    expect(find.text('rockyou.txt'), findsOneWidget);
    expect(find.text('Básicas'), findsOneWidget);
    expect(find.text('Agotado · sin éxito'), findsOneWidget);
    expect(find.text('Crackeado · contraseña encontrada'), findsOneWidget);
    expect(find.text(_finding.password), findsNothing);
  });

  testWidgets('shows an in-progress attempt without a success suffix', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    const path = '/hashes/running.hc22000';
    final state = _state(
      sources: [_source(path: path)],
      jobs: [
        buildJob(
          id: 'running',
          status: HashcatJobStatus.running,
          hashPath: path,
          createdAt: DateTime.utc(2026, 2, 1),
        ),
      ],
    );
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: state));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Intentos (1)'));

    expect(find.text('En curso'), findsNWidgets(2));
    expect(find.textContaining('· sin éxito'), findsNothing);
  });

  testWidgets('renders an orphan job with fallback labels', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final orphan = buildJob(
      id: 'orphan',
      status: HashcatJobStatus.exhausted,
      hashPath: '/hashes/orphan.hc22000',
    ).copyWith(ssid: null, targetLabel: '');
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: _state(jobs: [orphan])));
    await tester.pumpAndSettle();

    expect(find.text('Red desconocida'), findsOneWidget);
    expect(find.textContaining('Desconocido'), findsOneWidget);
    expect(find.text('Sin éxito'), findsOneWidget);

    // Los detalles arrancan plegados: el archivo no se ve.
    expect(find.text('Detalles de la captura'), findsOneWidget);
    expect(find.text('orphan.hc22000'), findsNothing);

    await _tap(tester, find.text('Detalles de la captura'));

    expect(find.text('orphan.hc22000'), findsOneWidget);
    expect(find.text('Desconocido'), findsOneWidget);
  });

  testWidgets('renders every null fallback without crashing', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final recovered = buildJob(
      id: 'recovered',
      status: HashcatJobStatus.completed,
      hashPath: '/hashes/recovered.hc22000',
    ).copyWith(recoveredHashes: 3, ssid: null, targetLabel: '');
    final state = _state(
      sources: [
        _source(
          id: 'empty',
          path: '/hashes/empty.hc22000',
          ssid: null,
          bssid: null,
          hashCount: 0,
          captureAt: null,
          channel: null,
        ),
      ],
      jobs: [recovered],
    );
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: state));
    await tester.pumpAndSettle();

    expect(find.text('Red desconocida'), findsNWidgets(2));
    expect(find.text('Desconocido'), findsNothing);
    expect(find.textContaining('Desconocido'), findsNWidgets(2));
    expect(find.textContaining('Fecha desconocida'), findsOneWidget);
    expect(find.text('Sin intentos todavía'), findsOneWidget);
    expect(
      find.text('Contraseña recuperada (no disponible en el registro)'),
      findsOneWidget,
    );

    // Los detalles se expanden bajo demanda.
    expect(find.text('empty.hc22000'), findsNothing);
    await _tap(tester, find.text('Detalles de la captura').first);
    await _tap(tester, find.text('Detalles de la captura').at(1));

    expect(find.text('Desconocido'), findsNWidgets(2));
    expect(find.text('empty.hc22000'), findsOneWidget);
    expect(find.text('Canal'), findsNothing);
  });

  testWidgets('lists every network when the capture has several', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final state = _state(
      sources: [
        _source(
          id: 'multi',
          path: '/hashes/multi.hc22000',
          ssid: 'Principal',
          captureAt: DateTime.utc(2026, 2, 1),
          networks: const [
            HandshakeNetwork(
              bssid: 'AA:BB:CC:DD:EE:01',
              ssid: 'Casa',
              eapolCount: 2,
              pmkidCount: 0,
            ),
            HandshakeNetwork(
              bssid: 'AA:BB:CC:DD:EE:02',
              ssid: 'Vecina',
              eapolCount: 1,
              pmkidCount: 1,
            ),
          ],
        ),
      ],
    );
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit, state: state));
    await tester.pumpAndSettle();

    // Redes y datos de la captura viven en el panel de detalles.
    expect(find.text('Casa'), findsNothing);
    expect(find.textContaining('AA:BB:CC:DD:EE:01'), findsOneWidget);

    await _tap(tester, find.text('Detalles de la captura'));

    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Vecina'), findsOneWidget);
    expect(find.textContaining('AA:BB:CC:DD:EE:01'), findsNWidgets(3));
    expect(find.textContaining('AA:BB:CC:DD:EE:02'), findsOneWidget);
  });

  testWidgets('refreshes once on mount and once from the button', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService();
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();
    expect(service.loadCalls, 1);

    await _tap(tester, find.byKey(const ValueKey<String>('hashes-refresh')));

    expect(service.loadCalls, 2);
  });

  testWidgets('fits the hashes view inside the 320x480 kiosk', (tester) async {
    setViewport(tester, const Size(320, 480));
    const path = '/hashes/kiosk.hc22000';
    final state = _state(
      sources: [
        _source(path: path, captureAt: DateTime.utc(2026, 2, 1), channel: 11),
      ],
      jobs: [
        buildJob(
          id: 'kiosk',
          status: HashcatJobStatus.completed,
          hashPath: path,
          findings: const [_finding],
          createdAt: DateTime.utc(2026, 2, 2),
        ),
      ],
    );
    final cubit = buildHashcatCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      _host(cubit, state: state, size: const Size(320, 480)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HashesView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
