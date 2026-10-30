import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/widgets/jobs_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';

import '../../../../test_helpers.dart';
import '../../hashcat_test_helpers.dart';

Widget _host(HashcatCubit cubit, {HashcatState? state}) {
  return wrap(
    SizedBox(
      width: 1000,
      height: 600,
      child: DdScrollArea(
        child: BlocBuilder<HashcatCubit, HashcatState>(
          bloc: cubit,
          builder: (context, next) =>
              JobsView(state: state ?? next, cubit: cubit),
        ),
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

DdIconButton _iconButton(WidgetTester tester, String key) {
  return tester.widget<DdIconButton>(find.byKey(ValueKey<String>(key)));
}

Finder _details(String jobId) {
  return find.descendant(
    of: find.byKey(ValueKey<String>('job-details-$jobId')),
    matching: find.text('Detalles'),
  );
}

void main() {
  testWidgets('shows a loading indicator while jobs load', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final gate = Completer<void>();
    final service = FakeHashcatService()..gate = gate;
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pump();
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Cargando trabajos…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('shows the empty state when there are no saved jobs', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = const HashcatJobsSuccess([]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('jobs-empty')), findsOneWidget);
    expect(find.textContaining('No hay trabajos guardados'), findsOneWidget);
  });

  testWidgets('shows the history error and retries the refresh', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    const failure = NotFound('jobs_down');
    final service = FakeHashcatService()
      ..jobsOutput = const HashcatJobsFailed(failure);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.text('jobs_down'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('jobs-error')), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    final calls = service.loadCalls;
    await _tap(tester, find.text('Reintentar'));

    expect(service.loadCalls, calls + 1);
  });

  testWidgets('lists active and paused jobs with their persisted summary', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final active = buildJob(id: 'job-1', status: HashcatJobStatus.running);
    final paused = buildJob(
      id: 'job-2',
      status: HashcatJobStatus.paused,
      profileId: 'intense',
      deviceName: 'GeForce GTX 1050',
      deviceType: HashcatDeviceType.gpu,
      progressDone: 500,
      progressTotal: 1000,
      updatedAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
      findings: const [HashcatFinding(hash: 'hash-1', password: 'secreto')],
    ).copyWith(targetLabel: 'Oficina', maxTemperatureC: 72.5);
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([active, paused]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Oficina'), findsOneWidget);
    expect(find.text('Ejecutando'), findsOneWidget);
    expect(find.text('Pausado'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('job-status-job-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('job-status-job-2')),
      findsOneWidget,
    );
    expect(find.text('500 / 1000 (50%)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('job-progress-job-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('job-progress-job-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('job-progress-bar-job-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('job-progress-bar-job-1')),
      findsNothing,
    );

    // The metadata starts collapsed so the card stays short.
    expect(find.text('Intenso'), findsNothing);
    expect(find.text('GeForce GTX 1050 · GPU'), findsNothing);
    expect(find.text(Format.dateTime(paused.updatedAt)), findsNothing);
    expect(find.text('72.5 °C'), findsNothing);
    expect(find.text('Hallazgos'), findsNothing);
    expect(find.text('a.hc22000'), findsNothing);

    await _tap(tester, _details('job-2'));

    expect(find.text('Intenso'), findsOneWidget);
    expect(find.text('GeForce GTX 1050 · GPU'), findsOneWidget);
    expect(find.text(Format.dateTime(paused.updatedAt)), findsOneWidget);
    expect(find.text('72.5 °C'), findsOneWidget);
    expect(find.text('Hallazgos'), findsOneWidget);
    expect(find.text('a.hc22000'), findsOneWidget);

    await _tap(tester, _details('job-1'));

    expect(find.text('a.hc22000'), findsNWidgets(2));

    final activeCard = tester.widget<Container>(
      find.byKey(const ValueKey<String>('job-card-job-1')),
    );
    final decoration = activeCard.decoration! as BoxDecoration;
    expect(decoration.border!.top.color, AppColors.primary);

    expect(
      find.byKey(const ValueKey<String>('job-resume-job-1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('job-delete-job-1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('job-resume-job-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('job-delete-job-2')),
      findsOneWidget,
    );
    expect(find.text('Trabajo activo: no se puede eliminar.'), findsOneWidget);
  });

  testWidgets('blocks deleting while thermally paused', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-hot', status: HashcatJobStatus.pausedThermal),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('job-delete-job-hot')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('job-resume-job-hot')),
      findsOneWidget,
    );
    expect(find.text('Trabajo activo: no se puede eliminar.'), findsOneWidget);
  });

  testWidgets('resumes a paused job with the right id', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey<String>('job-resume-job-2')));

    expect(service.restoreCalls, 1);
    expect(service.lastRestoreInput!.jobId, 'job-2');
  });

  testWidgets('shows a resume failure and retries that job', (tester) async {
    setViewport(tester, const Size(1024, 768));
    const failure = NotFound('restore_missing');
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ])
      ..restoreOutput = const HashcatRestoreFailed(failure);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey<String>('job-resume-job-2')));

    expect(cubit.state.error, same(failure));
    expect(find.text('restore_missing'), findsOneWidget);
    expect(cubit.state.phase, isNot(HashcatPhase.running));

    await _tap(tester, find.text('Reintentar'));

    expect(service.restoreCalls, 2);
    expect(service.lastRestoreInput!.jobId, 'job-2');
  });

  testWidgets('deletes only after a second confirming tap', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(_iconButton(tester, 'job-delete-job-2').icon, Icons.delete_outline);

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));

    expect(service.deleteCalls, 0);
    expect(_iconButton(tester, 'job-delete-job-2').icon, Icons.check);
    expect(find.text('Tocá otra vez para confirmar.'), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));

    expect(service.deleteCalls, 1);
    expect(service.lastDeleteInput!.jobId, 'job-2');
  });

  testWidgets('moves the confirmation when another job is tapped', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-1', status: HashcatJobStatus.paused),
        buildJob(id: 'job-2', status: HashcatJobStatus.stopped),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-1')));
    expect(_iconButton(tester, 'job-delete-job-1').icon, Icons.check);

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));

    expect(_iconButton(tester, 'job-delete-job-1').icon, Icons.delete_outline);
    expect(_iconButton(tester, 'job-delete-job-2').icon, Icons.check);
    expect(service.deleteCalls, 0);
  });

  testWidgets('drops the pending confirmation when the job disappears', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));
    expect(_iconButton(tester, 'job-delete-job-2').icon, Icons.check);

    service.jobsOutput = const HashcatJobsSuccess(<HashcatJob>[]);
    await cubit.refreshJobs();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('jobs-confirm-hint')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey<String>('jobs-empty')), findsOneWidget);
  });

  testWidgets('shows a delete failure and retries that job', (tester) async {
    setViewport(tester, const Size(1024, 768));
    const failure = NotFound('delete_failed');
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ])
      ..deleteOutput = const HashcatDeleteFailed(failure);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));
    await _tap(tester, find.byKey(const ValueKey<String>('job-delete-job-2')));

    expect(cubit.state.error, same(failure));
    expect(find.text('delete_failed'), findsOneWidget);

    final calls = service.deleteCalls;
    await _tap(tester, find.text('Reintentar'));

    expect(service.deleteCalls, calls + 1);
  });

  testWidgets('refreshes the history from the global action', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService();
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();
    expect(service.loadCalls, 1);

    final refresh = tester.widget<DdIconButton>(
      find.byKey(const ValueKey<String>('jobs-refresh')),
    );
    expect(refresh.icon, Icons.refresh);

    await _tap(tester, find.byKey(const ValueKey<String>('jobs-refresh')));

    expect(service.loadCalls, 2);
  });

  testWidgets('opens the results of a finished job', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-3', status: HashcatJobStatus.completed),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('job-resume-job-3')),
      findsNothing,
    );

    await _tap(tester, find.byKey(const ValueKey<String>('job-results-job-3')));

    expect(cubit.state.job?.id, 'job-3');
    expect(cubit.state.phase, HashcatPhase.finished);
  });

  testWidgets('renders every persisted status label', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final jobs = [
      for (final status in HashcatJobStatus.values)
        buildJob(id: status.name, status: status),
    ];
    final service = FakeHashcatService()..jobsOutput = HashcatJobsSuccess(jobs);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    for (final status in HashcatJobStatus.values) {
      expect(find.text(status.label), findsOneWidget, reason: status.name);
    }
  });

  testWidgets('falls back when progress, file and device data are missing', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final empty = buildJob(
      id: 'job-empty',
      status: HashcatJobStatus.queued,
      deviceName: '',
      progressDone: 0,
      progressTotal: 0,
    ).copyWith(targetLabel: '', hashPath: '');
    final partial = buildJob(
      id: 'job-partial',
      status: HashcatJobStatus.stopped,
      progressDone: 5,
      progressTotal: 0,
    ).copyWith(hashPath: 'capture.hc22000');
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([empty, partial]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(_host(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Sin objetivo'), findsOneWidget);
    expect(find.text('Sin progreso guardado'), findsOneWidget);
    expect(find.text('5 procesados'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('job-progress-bar-job-partial')),
      findsNothing,
    );
    expect(find.text('CPU'), findsNothing);
    expect(find.text('capture.hc22000'), findsNothing);

    await _tap(tester, _details('job-empty'));
    await _tap(tester, _details('job-partial'));

    expect(find.text('CPU'), findsOneWidget);
    expect(find.text('capture.hc22000'), findsOneWidget);
    expect(find.text('Archivo'), findsOneWidget);
  });

  testWidgets('fits the saved jobs inside the 320x480 kiosk', (tester) async {
    setViewport(tester, const Size(320, 480));
    final service = FakeHashcatService()
      ..jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-2', status: HashcatJobStatus.paused),
      ]);
    final cubit = buildHashcatCubit(service: service);
    addTearDown(cubit.close);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 480,
          child: DdScrollArea(
            child: BlocBuilder<HashcatCubit, HashcatState>(
              bloc: cubit,
              builder: (context, state) => JobsView(state: state, cubit: cubit),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(JobsView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
