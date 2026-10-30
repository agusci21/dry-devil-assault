import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';

import '../hashcat_test_helpers.dart';

final class RepoFixture {
  RepoFixture({DateTime? now, String Function()? idGenerator})
    : now = now ?? defaultNow {
    repository = HashcatRepository(
      processRunner: runner,
      files: files,
      resources: resources,
      jobStore: store,
      clock: () => this.now,
      idGenerator: idGenerator ?? () => 'generated-id',
    );
  }

  DateTime now;
  final FakeProcessRunner runner = FakeProcessRunner();
  final FakeHashcatFiles files = FakeHashcatFiles();
  final FakeHashcatResources resources = FakeHashcatResources();
  final FakeHashcatJobStore store = FakeHashcatJobStore();
  late final HashcatRepository repository;

  void seedInputs() {
    files.files['/hashes/a.hc22000'] = 'hash';
    files.files['/words/rockyou.txt'] = 'words';
  }

  Future<FakeProcessHandle> startRun({
    HashcatRunConfig? config,
    String jobId = 'job-1',
  }) async {
    seedInputs();
    final result = await repository.startJob(
      StartHashcatJobCommand(config: config ?? buildConfig(jobId: jobId)),
    );
    expect(result.isSuccess, isTrue, reason: '${result.errorOrNull}');
    return runner.lastHandle!;
  }
}

void expectFailureCode(Result<dynamic> result, String code) {
  expect(result.isFailure, isTrue);
  expect(result.errorOrNull?.code, code);
}

void main() {
  group('detectDevices', () {
    test('parsea los dispositivos de hashcat -I', () async {
      final fixture = RepoFixture();
      fixture.runner.runResults.add(
        const CommandResult(
          exitCode: 0,
          stdout: hashcatDeviceListOutput,
          stderr: '',
        ),
      );

      final result = await fixture.repository.detectDevices();

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, hasLength(1));
      expect(result.valueOrNull!.single.name, 'GeForce GTX 1050');
      expect(result.valueOrNull!.single.memoryMb, 4096);
      expect(fixture.runner.invocations.single.executable, 'hashcat');
      expect(fixture.runner.invocations.single.arguments, <String>['-I']);
    });

    test('parsea también stderr', () async {
      final fixture = RepoFixture();
      fixture.runner.runResults.add(
        const CommandResult(
          exitCode: 0,
          stdout: '',
          stderr: hashcatDeviceListOutput,
        ),
      );

      final result = await fixture.repository.detectDevices();

      expect(result.valueOrNull, hasLength(1));
    });

    test('sin dispositivos devuelve NotFound', () async {
      final fixture = RepoFixture();
      fixture.runner.runResults.add(
        const CommandResult(exitCode: 0, stdout: '', stderr: ''),
      );

      expectFailureCode(
        await fixture.repository.detectDevices(),
        'hashcat_unavailable',
      );
    });

    test('acepta dispositivos aunque el exit code no sea cero', () async {
      final fixture = RepoFixture();
      fixture.runner.runResults.add(
        const CommandResult(
          exitCode: 1,
          stdout: hashcatDeviceListOutput,
          stderr: 'No devices found/left.',
        ),
      );

      final result = await fixture.repository.detectDevices();

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, hasLength(1));
      expect(result.valueOrNull!.single.name, 'GeForce GTX 1050');
    });

    test('parsea dispositivos de stderr con exit code no cero', () async {
      final fixture = RepoFixture();
      fixture.runner.runResults.add(
        const CommandResult(
          exitCode: 2,
          stdout: '',
          stderr: hashcatDeviceListOutput,
        ),
      );

      final result = await fixture.repository.detectDevices();

      expect(result.valueOrNull, hasLength(1));
    });

    test('un error del runner devuelve NotFound', () async {
      final fixture = RepoFixture();
      fixture.runner.runError = StateError('hashcat missing');

      expectFailureCode(
        await fixture.repository.detectDevices(),
        'hashcat_unavailable',
      );
    });
  });

  group('listWordlists', () {
    test('devuelve diccionarios y candidatos SSID', () async {
      final fixture = RepoFixture();
      const wordlist = HashcatWordlist(
        name: 'rockyou.txt',
        path: '/words/rockyou.txt',
        source: HashcatWordlistSource.system,
        sizeBytes: 1000,
      );
      fixture.resources.wordlists = const [wordlist];

      final result = await fixture.repository.listWordlists(
        const ListHashcatWordlistsQuery(
          customDirectory: '/custom',
          ssids: ['Casa'],
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.wordlists, <HashcatWordlist>[wordlist]);
      expect(result.valueOrNull!.ssidCandidates, contains('Casa'));
      expect(fixture.resources.lastCustomDirectory, '/custom');
    });

    test('un fallo de recursos se mapea a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.resources.listError = StateError('boom');

      expectFailureCode(
        await fixture.repository.listWordlists(
          const ListHashcatWordlistsQuery(),
        ),
        'hashcat_wordlist_list_failed',
      );
    });
  });

  group('writeSsidWordlist', () {
    test('escribe y devuelve la ruta', () async {
      final fixture = RepoFixture();

      final result = await fixture.repository.writeSsidWordlist(
        const WriteSsidWordlistQuery(
          jobId: 'job-1',
          candidates: ['Casa', 'casa123'],
        ),
      );

      expect(result.valueOrNull, '/jobs/job-1/ssid_candidates.txt');
      expect(fixture.resources.lastSsidJobId, 'job-1');
      expect(fixture.resources.lastSsidCandidates, <String>['Casa', 'casa123']);
    });

    test('un fallo de escritura se mapea a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.resources.writeError = StateError('disk full');

      expectFailureCode(
        await fixture.repository.writeSsidWordlist(
          const WriteSsidWordlistQuery(jobId: 'job-1', candidates: ['x']),
        ),
        'hashcat_ssid_wordlist_failed',
      );
    });
  });

  group('startJob', () {
    test('valida la configuración antes de tocar I/O', () async {
      final fixture = RepoFixture();

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig(hashPath: '')),
        ),
        'hashcat_invalid_config',
      );
      expect(fixture.runner.startCalls, 0);
      expect(fixture.files.prepared, isEmpty);
    });

    test('rechaza un segundo run activo', () async {
      final fixture = RepoFixture();
      await fixture.startRun();

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig(jobId: 'job-2')),
        ),
        'hashcat_job_active',
      );
      expect(fixture.runner.startCalls, 1);
    });

    test('falla si falta el hash', () async {
      final fixture = RepoFixture();
      fixture.files.files['/words/rockyou.txt'] = 'words';

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_hash_missing',
      );
    });

    test('falla si falta el diccionario', () async {
      final fixture = RepoFixture();
      fixture.files.files['/hashes/a.hc22000'] = 'hash';

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_wordlist_missing',
      );
    });

    test('mapea un fallo de exists a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.existsError = StateError('io');

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_files_unavailable',
      );
    });

    test('mapea un fallo de reglas a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.resources.syncError = StateError('asset');

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_rules_failed',
      );
    });

    test('mapea un fallo de prepare a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.prepareError = StateError('mkdir');

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_job_prepare_failed',
      );
    });

    test('mapea un fallo de arranque a CouldNotExecute', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.runner.startError = StateError('spawn');

      expectFailureCode(
        await fixture.repository.startJob(
          StartHashcatJobCommand(config: buildConfig()),
        ),
        'hashcat_start',
      );
    });

    test('lanza hashcat con las reglas en orden y persiste el job', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(
            sessionName: '',
            ruleIds: const ['leet', 'basic'],
            profile: HashcatEffortProfile.intense,
          ),
        ),
      );

      final job = result.valueOrNull!;
      expect(job.id, 'job-1');
      expect(job.status, HashcatJobStatus.running);
      expect(job.startedAt, defaultNow);
      expect(job.sessionName, 'job-1');
      expect(job.profileId, 'intense');
      expect(job.wordlistSource, HashcatWordlistSource.system);
      expect(job.ruleIds, <String>['leet', 'basic']);
      expect(fixture.resources.syncCalls.single, <String>[
        'dd_leet.rule',
        'dd_basic.rule',
      ]);

      final invocation = fixture.runner.started().single;
      expect(invocation.executable, 'hashcat');
      expect(
        invocation.arguments,
        containsAllInOrder(<String>['-m', '22000', '-a', '0', '-w', '3']),
      );
      expect(
        invocation.arguments,
        containsAllInOrder(<String>[
          '-r',
          '/rules/dd_leet.rule',
          '-r',
          '/rules/dd_basic.rule',
        ]),
      );
      expect(
        invocation.arguments,
        containsAllInOrder(<String>[
          '--restore-file-path',
          '/jobs/job-1/restore',
          '--potfile-path',
          '/jobs/job-1/hashcat.potfile',
          '--outfile',
          '/jobs/job-1/found.txt',
        ]),
      );
      expect(invocation.arguments, isNot(contains('-O')));
      expect(invocation.arguments.last, '/words/rockyou.txt');
      expect(fixture.store.documents, contains('job-1'));
    });

    test('deduplica reglas y usa el fallback para ids desconocidos', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(ruleIds: const ['basic', 'basic', 'rara']),
        ),
      );

      expect(result.valueOrNull!.ruleIds, <String>['basic', 'rara']);
      expect(fixture.resources.syncCalls.single, <String>[
        'dd_basic.rule',
        'dd_basic.rule',
      ]);
    });

    test('sin reglas no invoca syncRules', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(config: buildConfig(ruleIds: const [])),
      );

      expect(result.isSuccess, isTrue);
      expect(fixture.resources.syncCalls, isEmpty);
      expect(fixture.runner.started().single.arguments, isNot(contains('-r')));
    });

    test('genera id cuando la configuración no trae uno', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(config: buildConfig(jobId: '')),
      );

      expect(result.valueOrNull!.id, 'generated-id');
    });

    test('genera un id por defecto sano', () async {
      final files = FakeHashcatFiles()..files['/hashes/a.hc22000'] = 'h';
      files.files['/words/rockyou.txt'] = 'w';
      final repository = HashcatRepository(
        processRunner: FakeProcessRunner(),
        files: files,
        resources: FakeHashcatResources(),
        jobStore: FakeHashcatJobStore(),
      );

      final result = await repository.startJob(
        StartHashcatJobCommand(config: buildConfig(jobId: '')),
      );

      expect(result.valueOrNull!.id, startsWith('dd_'));
    });

    test('marca como SSID el diccionario del directorio del job', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.files['/jobs/job-1/ssid_candidates.txt'] = 'Casa';

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(wordlistPath: '/jobs/job-1/ssid_candidates.txt'),
        ),
      );

      expect(result.valueOrNull!.wordlistSource, HashcatWordlistSource.ssid);
    });

    test('marca como incluido el diccionario dd_common.txt', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.files['/resources/wordlists/dd_common.txt'] = 'x';

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(
            wordlistPath: '/resources/wordlists/dd_common.txt',
          ),
        ),
      );

      expect(result.valueOrNull!.wordlistSource, HashcatWordlistSource.bundled);
      expect(fixture.store.documents['job-1']!['wordlistSource'], 'bundled');
    });

    test('reconoce el diccionario incluido por su nombre', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.files['dd_common.txt'] = 'x';

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(wordlistPath: 'dd_common.txt'),
        ),
      );

      expect(result.valueOrNull!.wordlistSource, HashcatWordlistSource.bundled);
    });

    test('marca como personalizado un diccionario dentro del job', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.files.files['/jobs/job-1/custom.txt'] = 'x';

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(
          config: buildConfig(wordlistPath: '/jobs/job-1/custom.txt'),
        ),
      );

      expect(result.valueOrNull!.wordlistSource, HashcatWordlistSource.custom);
    });

    test('un fallo al persistir no impide arrancar', () async {
      final fixture = RepoFixture();
      fixture.seedInputs();
      fixture.store.writeError = StateError('hive');

      final result = await fixture.repository.startJob(
        StartHashcatJobCommand(config: buildConfig()),
      );

      expect(result.isSuccess, isTrue);
      expect(fixture.store.documents, isEmpty);
    });
  });

  group('restoreJob', () {
    void seedJob(
      RepoFixture fixture, {
      HashcatJobStatus status = HashcatJobStatus.paused,
      String sessionName = 'job-1',
    }) {
      final job = buildJob(status: status, sessionName: sessionName);
      fixture.store.documents['job-1'] = job.toMap();
      fixture.files.files['/jobs/job-1/restore'] = r'#$# restore session job-1';
    }

    test('reanuda un job pausado con el restore nativo', () async {
      final fixture = RepoFixture();
      seedJob(fixture);

      final result = await fixture.repository.restoreJob(
        const RestoreHashcatJobCommand(jobId: 'job-1'),
      );

      final job = result.valueOrNull!;
      expect(job.status, HashcatJobStatus.running);
      expect(job.exitCode, isNull);
      expect(job.error, isNull);
      expect(fixture.files.prepared, <String>['job-1']);
      final args = fixture.runner.started().single.arguments;
      expect(
        args,
        containsAllInOrder(<String>['--restore', '--session', 'job-1']),
      );
      expect(
        args,
        containsAllInOrder(<String>[
          '--restore-file-path',
          '/jobs/job-1/restore',
        ]),
      );
      expect(
        HashcatJob.fromMap(fixture.store.documents['job-1'])!.status,
        HashcatJobStatus.running,
      );
    });

    test('rechaza reanudar mientras hay un run activo', () async {
      final fixture = RepoFixture();
      await fixture.startRun();

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_job_active',
      );
    });

    test('falla si el job no existe', () async {
      final fixture = RepoFixture();

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'nope'),
        ),
        'hashcat_job_missing',
      );
    });

    test('falla si el job no es reanudable', () async {
      final fixture = RepoFixture();
      seedJob(fixture, status: HashcatJobStatus.running);

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_job_not_resumable',
      );
    });

    test('falla si no queda restore', () async {
      final fixture = RepoFixture();
      final job = buildJob();
      fixture.store.documents['job-1'] = job.toMap();

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_restore_missing',
      );
    });

    test('mapea un fallo de lectura del restore', () async {
      final fixture = RepoFixture();
      seedJob(fixture);
      fixture.files.readError = StateError('io');

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_restore_missing',
      );
    });

    test('mapea un fallo de prepare', () async {
      final fixture = RepoFixture();
      seedJob(fixture);
      fixture.files.prepareError = StateError('mkdir');

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_job_prepare_failed',
      );
    });

    test('mapea un fallo de reglas', () async {
      final fixture = RepoFixture();
      seedJob(fixture);
      fixture.resources.syncError = StateError('asset');

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_rules_failed',
      );
    });

    test('mapea un fallo de arranque', () async {
      final fixture = RepoFixture();
      seedJob(fixture);
      fixture.runner.startError = StateError('spawn');

      expectFailureCode(
        await fixture.repository.restoreJob(
          const RestoreHashcatJobCommand(jobId: 'job-1'),
        ),
        'hashcat_start',
      );
    });

    test('usa el id como sesión si el job no trae nombre', () async {
      final fixture = RepoFixture();
      seedJob(fixture, sessionName: '');

      final result = await fixture.repository.restoreJob(
        const RestoreHashcatJobCommand(jobId: 'job-1'),
      );

      expect(result.valueOrNull!.sessionName, 'job-1');
    });
  });

  group('controlJob', () {
    test('falla si el job no es el activo', () async {
      final fixture = RepoFixture();

      expectFailureCode(
        await fixture.repository.controlJob(
          const HashcatJobControlCommand(
            jobId: 'job-1',
            action: HashcatJobControlAction.pause,
          ),
        ),
        'hashcat_job_not_active',
      );
    });

    test('pausa y reanuda el run activo', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();

      final paused = await fixture.repository.controlJob(
        const HashcatJobControlCommand(
          jobId: 'job-1',
          action: HashcatJobControlAction.pause,
        ),
      );
      expect(paused.isSuccess, isTrue);
      expect(handle.pauseCalls, 1);
      expect(
        HashcatJob.fromMap(fixture.store.documents['job-1'])!.status,
        HashcatJobStatus.paused,
      );
      final live = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );
      expect(live.valueOrNull!.paused, isTrue);

      final resumed = await fixture.repository.controlJob(
        const HashcatJobControlCommand(
          jobId: 'job-1',
          action: HashcatJobControlAction.resume,
        ),
      );
      expect(resumed.isSuccess, isTrue);
      expect(handle.resumeCalls, 1);
      expect(
        HashcatJob.fromMap(fixture.store.documents['job-1'])!.status,
        HashcatJobStatus.running,
      );
    });

    test('no pausa dos veces seguidas', () async {
      final fixture = RepoFixture();
      await fixture.startRun();
      await fixture.repository.controlJob(
        const HashcatJobControlCommand(
          jobId: 'job-1',
          action: HashcatJobControlAction.pause,
        ),
      );

      expectFailureCode(
        await fixture.repository.controlJob(
          const HashcatJobControlCommand(
            jobId: 'job-1',
            action: HashcatJobControlAction.pause,
          ),
        ),
        'hashcat_invalid_state',
      );
    });

    test('no reanuda un run que nunca se pausó', () async {
      final fixture = RepoFixture();
      await fixture.startRun();

      expectFailureCode(
        await fixture.repository.controlJob(
          const HashcatJobControlCommand(
            jobId: 'job-1',
            action: HashcatJobControlAction.resume,
          ),
        ),
        'hashcat_invalid_state',
      );
    });

    test('detiene el run activo', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();

      final stopped = await fixture.repository.controlJob(
        const HashcatJobControlCommand(
          jobId: 'job-1',
          action: HashcatJobControlAction.stop,
        ),
      );

      expect(stopped.isSuccess, isTrue);
      expect(handle.interruptCalls, 1);
      expect(
        HashcatJob.fromMap(fixture.store.documents['job-1'])!.status,
        HashcatJobStatus.stopped,
      );
    });

    test('mapea un fallo de persistencia a GenericError', () async {
      final fixture = RepoFixture();
      await fixture.startRun();
      fixture.store.writeError = StateError('hive');

      expectFailureCode(
        await fixture.repository.controlJob(
          const HashcatJobControlCommand(
            jobId: 'job-1',
            action: HashcatJobControlAction.stop,
          ),
        ),
        'unexpected_error',
      );
    });
  });

  group('readStatus activo', () {
    test('devuelve líneas, snapshot, findings y errores', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();
      handle.emitStdout('Progress.........: 10/100');
      handle.emitStdout('Speed.#1.........: 1000 H/s');
      handle.emitStderr('warning de OpenCL');
      fixture.files.files['/jobs/job-1/hashcat.potfile'] = 'abc:secreto';
      await pumpEventQueue();

      final result = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );

      final status = result.valueOrNull!;
      expect(status.status, HashcatJobStatus.running);
      expect(status.lines, hasLength(3));
      expect(
        status.lines.map((line) => line.text),
        containsAll(<String>[
          'Progress.........: 10/100',
          'Speed.#1.........: 1000 H/s',
          'warning de OpenCL',
        ]),
      );
      expect(
        status.lines.singleWhere((line) => line.isError).text,
        'warning de OpenCL',
      );
      expect(status.snapshot!.progressDone, 10);
      expect(status.snapshot!.progressTotal, 100);
      expect(status.snapshot!.speedHps, 1000);
      expect(status.fraction, 0.1);
      expect(status.findings.single.password, 'secreto');
      expect(status.paused, isFalse);
      expect(status.truncated, isFalse);
      expect(status.nextLine, 3);
    });

    test('clampea fromLine fuera de rango', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();
      handle.emitStdout('uno');
      await pumpEventQueue();

      final beyond = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1', fromLine: 99),
      );
      expect(beyond.valueOrNull!.lines, isEmpty);
      expect(beyond.valueOrNull!.fromLine, 1);
      expect(beyond.valueOrNull!.nextLine, 1);

      final negative = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1', fromLine: -5),
      );
      expect(negative.valueOrNull!.fromLine, 0);
      expect(negative.valueOrNull!.lines, hasLength(1));
    });

    test('marca truncated cuando el ring buffer descarta líneas', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();
      for (var index = 0; index < 2005; index++) {
        handle.emitStdout('line-$index');
      }
      await pumpEventQueue(times: 5);

      final result = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );

      final status = result.valueOrNull!;
      expect(status.truncated, isTrue);
      expect(status.lines, hasLength(HashcatRepository.maxBufferedLines));
      expect(status.lines.first.text, 'line-5');
      expect(status.nextLine, 2005);
      expect(status.fromLine, 5);
    });

    test('un potfile ilegible no rompe el poll', () async {
      final fixture = RepoFixture();
      await fixture.startRun();
      fixture.files.readError = StateError('io');

      final result = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.findings, isEmpty);
    });

    test('persiste como máximo una vez cada 30 s', () async {
      final fixture = RepoFixture();
      await fixture.startRun();
      expect(fixture.store.writeCalls, 1);

      await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );
      expect(fixture.store.writeCalls, 1);

      fixture.now = fixture.now.add(const Duration(seconds: 30));
      await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );
      expect(fixture.store.writeCalls, 2);
      expect(
        HashcatJob.fromMap(fixture.store.documents['job-1'])!.updatedAt,
        fixture.now,
      );

      await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );
      expect(fixture.store.writeCalls, 2);

      fixture.now = fixture.now.add(const Duration(seconds: 31));
      await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'job-1'),
      );
      expect(fixture.store.writeCalls, 3);
    });
  });

  group('readStatus histórico', () {
    test('devuelve el job persistido con líneas vacías', () async {
      final fixture = RepoFixture();
      final job = buildJob(
        id: 'viejo',
        status: HashcatJobStatus.completed,
        exitCode: 0,
        findings: const [HashcatFinding(hash: 'abc', password: 'secreto')],
      );
      fixture.store.documents['viejo'] = job.toMap();

      final result = await fixture.repository.readStatus(
        const HashcatLiveStatusQuery(jobId: 'viejo', fromLine: 7),
      );

      final status = result.valueOrNull!;
      expect(status.jobId, 'viejo');
      expect(status.status, HashcatJobStatus.completed);
      expect(status.lines, isEmpty);
      expect(status.fromLine, 7);
      expect(status.nextLine, 7);
      expect(status.exitCode, 0);
      expect(status.findings.single.hash, 'abc');
      expect(status.paused, isFalse);
    });

    test('falla si el job no existe', () async {
      final fixture = RepoFixture();

      expectFailureCode(
        await fixture.repository.readStatus(
          const HashcatLiveStatusQuery(jobId: 'nope'),
        ),
        'hashcat_job_missing',
      );
    });

    test('mapea un fallo del store a GenericError', () async {
      final fixture = RepoFixture();
      fixture.store.readError = StateError('hive');

      expectFailureCode(
        await fixture.repository.readStatus(
          const HashcatLiveStatusQuery(jobId: 'job-1'),
        ),
        'unexpected_error',
      );
    });
  });

  group('finalización', () {
    Future<HashcatJob> finishRun(
      RepoFixture fixture,
      int code, {
      String? potfile,
      String? outfile,
    }) async {
      final handle = await fixture.startRun();
      handle.emitStdout('Status...........: Running');
      if (potfile != null) {
        fixture.files.files['/jobs/job-1/hashcat.potfile'] = potfile;
      }
      if (outfile != null) {
        fixture.files.files['/jobs/job-1/found.txt'] = outfile;
      }
      await pumpEventQueue();
      await handle.finish(code);
      await pumpEventQueue(times: 5);
      return HashcatJob.fromMap(fixture.store.documents['job-1'])!;
    }

    test(
      'exit 0 con hallazgos marca completed y conserva la vista final',
      () async {
        final fixture = RepoFixture();
        final job = await finishRun(
          fixture,
          0,
          potfile: 'abc:secreto',
          outfile: 'abc:secreto\ndef:otra',
        );

        expect(job.status, HashcatJobStatus.completed);
        expect(job.exitCode, 0);
        expect(job.error, isNull);
        expect(job.finishedAt, isNotNull);
        expect(job.findings, hasLength(2));

        final result = await fixture.repository.readStatus(
          const HashcatLiveStatusQuery(jobId: 'job-1'),
        );
        final status = result.valueOrNull!;
        expect(status.status, HashcatJobStatus.completed);
        expect(status.lines, isNotEmpty);
        expect(status.snapshot, isNotNull);
        expect(status.exitCode, 0);
        expect(status.paused, isFalse);
        expect(status.findings, hasLength(2));
        expect(status.truncated, isFalse);

        final sliced = await fixture.repository.readStatus(
          const HashcatLiveStatusQuery(jobId: 'job-1', fromLine: 1),
        );
        expect(sliced.valueOrNull!.fromLine, 1);
        expect(sliced.valueOrNull!.lines, hasLength(status.lines.length - 1));

        final beyond = await fixture.repository.readStatus(
          const HashcatLiveStatusQuery(jobId: 'job-1', fromLine: 99),
        );
        expect(beyond.valueOrNull!.lines, isEmpty);
        expect(beyond.valueOrNull!.fromLine, beyond.valueOrNull!.nextLine);
      },
    );

    test('exit 0 sin hallazgos marca completed', () async {
      final job = await finishRun(RepoFixture(), 0);
      expect(job.status, HashcatJobStatus.completed);
      expect(job.findings, isEmpty);
    });

    test('exit 1 marca exhausted', () async {
      final job = await finishRun(RepoFixture(), 1);
      expect(job.status, HashcatJobStatus.exhausted);
      expect(job.error, isNull);
    });

    test('exit 2 marca stopped', () async {
      final job = await finishRun(RepoFixture(), 2);
      expect(job.status, HashcatJobStatus.stopped);
    });

    test('exit 3 marca paused y queda reanudable', () async {
      final job = await finishRun(RepoFixture(), 3);
      expect(job.status, HashcatJobStatus.paused);
      expect(job.isResumable, isTrue);
    });

    test('exit 4 marca failed con código de error', () async {
      final job = await finishRun(RepoFixture(), 4);
      expect(job.status, HashcatJobStatus.failed);
      expect(job.error, 'hashcat_exit_4');
    });

    test('códigos desconocidos marcan failed', () async {
      final job = await finishRun(RepoFixture(), 9);
      expect(job.status, HashcatJobStatus.failed);
      expect(job.error, 'hashcat_exit_9');
    });

    test('un exitCode que falla se trata como error', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();
      await pumpEventQueue();
      handle.failExit(StateError('wait failed'));
      await pumpEventQueue(times: 5);

      final job = HashcatJob.fromMap(fixture.store.documents['job-1'])!;
      expect(job.status, HashcatJobStatus.failed);
      expect(job.error, 'hashcat_exit_4');
    });

    test('un fallo al leer artefactos finales deja findings vacíos', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();
      fixture.files.readError = StateError('io');
      await pumpEventQueue();
      await handle.finish(0);
      await pumpEventQueue(times: 5);

      final job = HashcatJob.fromMap(fixture.store.documents['job-1'])!;
      expect(job.status, HashcatJobStatus.completed);
      expect(job.findings, isEmpty);
    });
  });

  group('loadJobs', () {
    test(
      'ordena por updatedAt descendente y descarta documentos inválidos',
      () async {
        final fixture = RepoFixture();
        fixture.store.documents['viejo'] = buildJob(
          id: 'viejo',
          updatedAt: defaultNow,
        ).toMap();
        fixture.store.documents['nuevo'] = buildJob(
          id: 'nuevo',
          updatedAt: defaultNow.add(const Duration(minutes: 5)),
        ).toMap();
        fixture.store.documents['medio'] = buildJob(
          id: 'medio',
          updatedAt: defaultNow.add(const Duration(minutes: 2)),
        ).toMap();
        fixture.store.documents['roto'] = <String, dynamic>{'id': 'roto'};

        final result = await fixture.repository.loadJobs(
          const LoadHashcatJobsQuery(),
        );

        expect(result.valueOrNull!.map((job) => job.id), <String>[
          'nuevo',
          'medio',
          'viejo',
        ]);
      },
    );

    test('limita a 50 trabajos', () async {
      final fixture = RepoFixture();
      for (var index = 0; index < 52; index++) {
        final id = 'job-$index';
        fixture.store.documents[id] = buildJob(
          id: id,
          updatedAt: defaultNow.add(Duration(seconds: index)),
        ).toMap();
      }

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull, hasLength(50));
      expect(result.valueOrNull!.first.id, 'job-51');
    });

    test('normaliza un running huérfano a paused y lo reescribe', () async {
      final fixture = RepoFixture();
      fixture.store.documents['job-1'] = buildJob(
        status: HashcatJobStatus.running,
        progressDone: 10,
        progressTotal: 100,
      ).toMap();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      final loaded = result.valueOrNull!.single;
      expect(loaded.status, HashcatJobStatus.paused);
      expect(loaded.progressDone, 10);
      expect(loaded.progressTotal, 100);
      expect(loaded.updatedAt, defaultNow);
      expect(loaded.createdAt, defaultNow);
      expect(fixture.store.writeCalls, 1);
      final persisted = HashcatJob.fromMap(fixture.store.documents['job-1'])!;
      expect(persisted.status, HashcatJobStatus.paused);
      expect(persisted.progressDone, 10);
      expect(persisted.updatedAt, defaultNow);
    });

    test('no reescribe jobs paused, completed ni failed', () async {
      final fixture = RepoFixture();
      fixture.store.documents['pausado'] = buildJob(
        id: 'pausado',
        status: HashcatJobStatus.paused,
      ).toMap();
      fixture.store.documents['completado'] = buildJob(
        id: 'completado',
        status: HashcatJobStatus.completed,
      ).toMap();
      fixture.store.documents['fallido'] = buildJob(
        id: 'fallido',
        status: HashcatJobStatus.failed,
      ).toMap();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull, hasLength(3));
      expect(fixture.store.writeCalls, 0);
      expect(fixture.store.deleteCalls, 0);
    });

    test('elimina del store los jobs fuera de la retención', () async {
      final fixture = RepoFixture();
      fixture.store.documents['viejo'] = buildJob(
        id: 'viejo',
        createdAt: defaultNow.subtract(const Duration(days: 31)),
      ).toMap();
      fixture.store.documents['nuevo'] = buildJob(id: 'nuevo').toMap();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull!.map((job) => job.id), <String>['nuevo']);
      expect(fixture.store.documents.keys, <String>['nuevo']);
      expect(fixture.store.deleteCalls, 1);
    });

    test('conserva un job justo en el límite de retención', () async {
      final fixture = RepoFixture();
      final limit = defaultNow.subtract(HashcatRepository.jobRetention);
      fixture.store.documents['limite'] = buildJob(
        id: 'limite',
        createdAt: limit,
        updatedAt: limit,
      ).toMap();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull!.single.id, 'limite');
      expect(fixture.store.deleteCalls, 0);
      expect(fixture.store.documents, contains('limite'));
    });

    test('usa la fecha más reciente del job para la retención', () async {
      final fixture = RepoFixture();
      fixture.store.documents['actualizado'] = buildJob(
        id: 'actualizado',
        createdAt: defaultNow.subtract(const Duration(days: 90)),
        updatedAt: defaultNow,
      ).toMap();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull!.single.id, 'actualizado');
      expect(fixture.store.deleteCalls, 0);
    });

    test('no normaliza ni expira el run activo', () async {
      final fixture = RepoFixture();
      await fixture.startRun();

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.valueOrNull!.single.status, HashcatJobStatus.running);
      expect(fixture.store.writeCalls, 1);
      expect(fixture.store.deleteCalls, 0);
    });

    test('un fallo al normalizar devuelve la lista normalizada', () async {
      final fixture = RepoFixture();
      fixture.store.documents['job-1'] = buildJob(
        status: HashcatJobStatus.running,
      ).toMap();
      fixture.store.writeError = StateError('hive');

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.single.status, HashcatJobStatus.paused);
      expect(fixture.store.writeCalls, 1);
    });

    test('un fallo al borrar expirados no impide devolver la lista', () async {
      final fixture = RepoFixture();
      fixture.store.documents['viejo'] = buildJob(
        id: 'viejo',
        createdAt: defaultNow.subtract(const Duration(days: 31)),
      ).toMap();
      fixture.store.documents['nuevo'] = buildJob(id: 'nuevo').toMap();
      fixture.store.deleteError = StateError('hive');

      final result = await fixture.repository.loadJobs(
        const LoadHashcatJobsQuery(),
      );

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.map((job) => job.id), <String>['nuevo']);
      expect(fixture.store.documents, contains('viejo'));
      expect(fixture.store.deleteCalls, 1);
    });

    test('un fallo del store devuelve GenericError', () async {
      final fixture = RepoFixture();
      fixture.store.readError = StateError('hive');

      expectFailureCode(
        await fixture.repository.loadJobs(const LoadHashcatJobsQuery()),
        'unexpected_error',
      );
    });
  });

  group('deleteJob', () {
    test('borra el documento y el directorio de un job inactivo', () async {
      final fixture = RepoFixture();
      fixture.store.documents['job-1'] = buildJob().toMap();

      final result = await fixture.repository.deleteJob(
        const DeleteHashcatJobCommand(jobId: 'job-1'),
      );

      expect(result.isSuccess, isTrue);
      expect(fixture.store.deleteCalls, 1);
      expect(fixture.store.documents, isEmpty);
      expect(fixture.files.deletedJobs, contains('job-1'));
    });

    test('detiene el run activo antes de borrarlo', () async {
      final fixture = RepoFixture();
      final handle = await fixture.startRun();

      final result = await fixture.repository.deleteJob(
        const DeleteHashcatJobCommand(jobId: 'job-1'),
      );

      expect(result.isSuccess, isTrue);
      expect(handle.interruptCalls, 1);
      expect(fixture.store.documents, isEmpty);
      expectFailureCode(
        await fixture.repository.controlJob(
          const HashcatJobControlCommand(
            jobId: 'job-1',
            action: HashcatJobControlAction.pause,
          ),
        ),
        'hashcat_job_not_active',
      );
    });

    test('un fallo del store devuelve GenericError', () async {
      final fixture = RepoFixture();
      fixture.store.deleteError = StateError('hive');

      expectFailureCode(
        await fixture.repository.deleteJob(
          const DeleteHashcatJobCommand(jobId: 'job-1'),
        ),
        'unexpected_error',
      );
    });

    test('un fallo al borrar archivos devuelve GenericError', () async {
      final fixture = RepoFixture();
      fixture.files.deleteError = StateError('io');

      expectFailureCode(
        await fixture.repository.deleteJob(
          const DeleteHashcatJobCommand(jobId: 'job-1'),
        ),
        'unexpected_error',
      );
    });
  });
}
