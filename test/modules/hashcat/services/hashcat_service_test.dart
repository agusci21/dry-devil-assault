import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/hashcat_service.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_input.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_output.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';

import '../hashcat_test_helpers.dart';

const _liveStatus = HashcatLiveStatus(
  jobId: 'job-1',
  status: HashcatJobStatus.running,
  lines: [],
  fromLine: 0,
  nextLine: 0,
  truncated: false,
);

void main() {
  HashcatService buildService({
    FakeHashcatRepository? repository,
    FakeSystemInfoService? systemInfo,
    String Function()? idGenerator,
  }) {
    return HashcatService(
      repository: repository ?? FakeHashcatRepository(),
      systemInfo: systemInfo ?? FakeSystemInfoService(),
      idGenerator: idGenerator,
    );
  }

  group('detectDevices', () {
    test('devuelve los dispositivos del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..devicesResult = const Success([defaultDevice]);

      final output = await buildService(
        repository: repository,
      ).detectDevices(const DetectHashcatDevicesInput());

      expect(output, isA<HashcatDevicesSuccess>());
      expect((output as HashcatDevicesSuccess).devices, hasLength(1));
      expect(repository.detectCalls, 1);
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..devicesResult = const Failure(NotFound('hashcat_unavailable'));

      final output = await buildService(
        repository: repository,
      ).detectDevices(const DetectHashcatDevicesInput());

      expect(output, isA<HashcatDevicesFailed>());
      expect((output as HashcatDevicesFailed).error.code, 'hashcat_unavailable');
    });
  });

  group('listWordlists', () {
    test('pasa la consulta y devuelve el catálogo', () async {
      const catalog = HashcatWordlistCatalog(
        wordlists: [
          HashcatWordlist(
            name: 'rockyou.txt',
            path: '/words/rockyou.txt',
            source: HashcatWordlistSource.system,
          ),
        ],
        ssidCandidates: ['Casa'],
      );
      final repository = FakeHashcatRepository()
        ..wordlistsResult = const Success(catalog);

      final output = await buildService(
        repository: repository,
      ).listWordlists(
        const ListHashcatWordlistsInput(
          customDirectory: '/custom',
          ssids: ['Casa'],
        ),
      );

      expect(output, isA<HashcatWordlistsSuccess>());
      expect((output as HashcatWordlistsSuccess).catalog, catalog);
      expect(repository.lastListQuery!.customDirectory, '/custom');
      expect(repository.lastListQuery!.ssids, <String>['Casa']);
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..wordlistsResult = const Failure(
          CouldNotExecute('hashcat_wordlist_list_failed'),
        );

      final output = await buildService(
        repository: repository,
      ).listWordlists(const ListHashcatWordlistsInput());

      expect(output, isA<HashcatWordlistsFailed>());
      expect(
        (output as HashcatWordlistsFailed).error.code,
        'hashcat_wordlist_list_failed',
      );
    });
  });

  group('writeSsidWordlist', () {
    test('devuelve la ruta escrita', () async {
      final repository = FakeHashcatRepository();

      final output = await buildService(
        repository: repository,
      ).writeSsidWordlist(
        const WriteSsidWordlistInput(
          jobId: 'job-1',
          candidates: ['Casa'],
        ),
      );

      expect(output, isA<HashcatWordlistWriteSuccess>());
      expect(
        (output as HashcatWordlistWriteSuccess).path,
        '/jobs/job-1/ssid_candidates.txt',
      );
      expect(repository.lastWriteQuery!.jobId, 'job-1');
      expect(repository.lastWriteQuery!.candidates, <String>['Casa']);
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..writeSsidResult = const Failure(
          CouldNotExecute('hashcat_ssid_wordlist_failed'),
        );

      final output = await buildService(
        repository: repository,
      ).writeSsidWordlist(
        const WriteSsidWordlistInput(jobId: 'job-1', candidates: ['Casa']),
      );

      expect(output, isA<HashcatWordlistWriteFailed>());
    });
  });

  group('startJob', () {
    test('genera el jobId y lo pasa al repositorio', () async {
      final repository = FakeHashcatRepository()
        ..startResult = Success(buildJob(status: HashcatJobStatus.running));

      final output = await buildService(
        repository: repository,
        idGenerator: () => 'dd_test_1',
      ).startJob(StartHashcatJobInput(config: buildConfig(jobId: '')));

      expect(output, isA<HashcatStartSuccess>());
      expect(repository.lastStartCommand!.config.jobId, 'dd_test_1');
      expect(
        (output as HashcatStartSuccess).job.id,
        'job-1',
      );
    });

    test('usa un id por defecto sano', () async {
      final repository = FakeHashcatRepository()
        ..startResult = Success(buildJob(status: HashcatJobStatus.running));

      await buildService(
        repository: repository,
      ).startJob(StartHashcatJobInput(config: buildConfig(jobId: '')));

      final jobId = repository.lastStartCommand!.config.jobId;
      expect(jobId, startsWith('dd_'));
      expect(jobId, matches(RegExp(r'^dd_\d+_[0-9a-f]{6}$')));
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..startResult = const Failure(InvalidOperation('hashcat_job_active'));

      final output = await buildService(
        repository: repository,
      ).startJob(StartHashcatJobInput(config: buildConfig()));

      expect(output, isA<HashcatStartFailed>());
      expect(
        (output as HashcatStartFailed).error.code,
        'hashcat_job_active',
      );
    });
  });

  group('restoreJob', () {
    test('devuelve el job reanudado', () async {
      final repository = FakeHashcatRepository()
        ..restoreResult = Success(buildJob(status: HashcatJobStatus.running));

      final output = await buildService(
        repository: repository,
      ).restoreJob(const RestoreHashcatJobInput(jobId: 'job-1'));

      expect(output, isA<HashcatRestoreSuccess>());
      expect(repository.lastRestoreCommand!.jobId, 'job-1');
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..restoreResult = const Failure(NotFound('hashcat_job_missing'));

      final output = await buildService(
        repository: repository,
      ).restoreJob(const RestoreHashcatJobInput(jobId: 'nope'));

      expect(output, isA<HashcatRestoreFailed>());
      expect((output as HashcatRestoreFailed).error.code, 'hashcat_job_missing');
    });
  });

  group('controlJob', () {
    test('reenvía la acción al repositorio', () async {
      final repository = FakeHashcatRepository();

      final output = await buildService(repository: repository).controlJob(
        const ControlHashcatJobInput(
          jobId: 'job-1',
          action: HashcatJobControlAction.pause,
        ),
      );

      expect(output, isA<HashcatControlSuccess>());
      expect(repository.lastControlCommand!.jobId, 'job-1');
      expect(
        repository.lastControlCommand!.action,
        HashcatJobControlAction.pause,
      );
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..controlResult = const Failure(
          NotFound('hashcat_job_not_active'),
        );

      final output = await buildService(repository: repository).controlJob(
        const ControlHashcatJobInput(
          jobId: 'job-1',
          action: HashcatJobControlAction.stop,
        ),
      );

      expect(output, isA<HashcatControlFailed>());
      expect(
        (output as HashcatControlFailed).error.code,
        'hashcat_job_not_active',
      );
    });
  });

  group('readStatus', () {
    test('añade la temperatura del host', () async {
      final repository = FakeHashcatRepository()
        ..statusResult = const Success(_liveStatus);
      final systemInfo = FakeSystemInfoService();

      final output = await buildService(
        repository: repository,
        systemInfo: systemInfo,
      ).readStatus(
        const ReadHashcatStatusInput(jobId: 'job-1', fromLine: 3),
      );

      expect(output, isA<HashcatStatusSuccess>());
      final success = output as HashcatStatusSuccess;
      expect(success.status, _liveStatus);
      expect(success.temperatureC, 54.5);
      expect(repository.lastStatusQuery!.fromLine, 3);
      expect(systemInfo.calls, 1);
    });

    test('sin temperatura si el servicio falla', () async {
      final repository = FakeHashcatRepository()
        ..statusResult = const Success(_liveStatus);
      final systemInfo = FakeSystemInfoService()
        ..output = const GetSystemInfoFailed(GenericError());

      final output = await buildService(
        repository: repository,
        systemInfo: systemInfo,
      ).readStatus(const ReadHashcatStatusInput(jobId: 'job-1'));

      expect((output as HashcatStatusSuccess).temperatureC, isNull);
    });

    test('sin temperatura si el servicio lanza', () async {
      final repository = FakeHashcatRepository()
        ..statusResult = const Success(_liveStatus);
      final systemInfo = FakeSystemInfoService()
        ..error = StateError('sensors missing');

      final output = await buildService(
        repository: repository,
        systemInfo: systemInfo,
      ).readStatus(const ReadHashcatStatusInput(jobId: 'job-1'));

      expect((output as HashcatStatusSuccess).temperatureC, isNull);
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..statusResult = const Failure(NotFound('hashcat_job_missing'));

      final output = await buildService(
        repository: repository,
      ).readStatus(const ReadHashcatStatusInput(jobId: 'nope'));

      expect(output, isA<HashcatStatusFailed>());
      expect((output as HashcatStatusFailed).error.code, 'hashcat_job_missing');
    });
  });

  group('loadJobs', () {
    test('devuelve el historial', () async {
      final job = buildJob();
      final repository = FakeHashcatRepository()
        ..jobsResult = Success([job]);

      final output = await buildService(
        repository: repository,
      ).loadJobs(const LoadHashcatJobsInput());

      expect(output, isA<HashcatJobsSuccess>());
      expect((output as HashcatJobsSuccess).jobs.single.id, 'job-1');
      expect(repository.loadCalls, 1);
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..jobsResult = const Failure(GenericError());

      final output = await buildService(
        repository: repository,
      ).loadJobs(const LoadHashcatJobsInput());

      expect(output, isA<HashcatJobsFailed>());
    });
  });

  group('deleteJob', () {
    test('borra y devuelve éxito', () async {
      final repository = FakeHashcatRepository();

      final output = await buildService(
        repository: repository,
      ).deleteJob(const DeleteHashcatJobInput(jobId: 'job-1'));

      expect(output, isA<HashcatDeleteSuccess>());
      expect(repository.lastDeleteCommand!.jobId, 'job-1');
    });

    test('mapea el error del repositorio', () async {
      final repository = FakeHashcatRepository()
        ..deleteResult = const Failure(GenericError());

      final output = await buildService(
        repository: repository,
      ).deleteJob(const DeleteHashcatJobInput(jobId: 'job-1'));

      expect(output, isA<HashcatDeleteFailed>());
    });
  });
}
