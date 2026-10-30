import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_ticker.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/control_job/control_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/delete_job/delete_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/detect_devices/detect_devices_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/list_wordlists/list_wordlists_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/load_jobs/load_jobs_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/read_status/read_status_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/restore_job/restore_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/start_job/start_job_output.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/input_output/write_ssid_wordlist/write_ssid_wordlist_output.dart';

import '../../../hashcat_test_helpers.dart';

const HandshakeNetwork _casaNetwork = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 1,
  pmkidCount: 1,
);

const HandshakeNetwork _vecinaNetwork = HandshakeNetwork(
  bssid: '11:22:33:44:55:66',
  ssid: 'Vecina',
  eapolCount: 1,
  pmkidCount: 0,
);

const HashcatLaunchData _seed = HashcatLaunchData(
  targetLabel: 'Casa',
  hashPath: '/hashes/casa.hc22000',
  hashCount: 2,
  networks: [_casaNetwork],
  autoStopped: false,
);

const HashcatWordlist _rockyou = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
);

const HashcatWordlist _top = HashcatWordlist(
  name: 'top.txt',
  path: '/words/top.txt',
  source: HashcatWordlistSource.system,
);

const HashcatWordlistCatalog _catalog = HashcatWordlistCatalog(
  wordlists: [_rockyou, _top],
  ssidCandidates: ['Casa', 'Casa1'],
);

const HashcatJobStatus _paused = HashcatJobStatus.paused;
const HashcatJobStatus _pausedThermal = HashcatJobStatus.pausedThermal;

const HashcatConsoleLine _lineA = HashcatConsoleLine(text: 'a', isError: false);
const HashcatConsoleLine _lineB = HashcatConsoleLine(text: 'b', isError: true);
const HashcatConsoleLine _lineC = HashcatConsoleLine(text: 'c', isError: false);

const HashcatFinding _finding = HashcatFinding(hash: 'hash', password: 'pw');

FakeHashcatService _readyService() {
  return FakeHashcatService()
    ..wordlistsOutput = const HashcatWordlistsSuccess(_catalog);
}

HashcatCubit _buildCubit({
  FakeHashcatService? service,
  FakeHashcatHistoryService? history,
  HashcatLaunchData? seed = _seed,
  FakeHashcatTimerFactory? timers,
}) {
  return HashcatCubit(
    service: service ?? _readyService(),
    seed: seed,
    historyService: history,
    timerFactory: (timers ?? FakeHashcatTimerFactory()).call,
    clock: () => DateTime.fromMillisecondsSinceEpoch(1234),
  );
}

Future<HashcatCubit> _startRunning(
  FakeHashcatService service,
  FakeHashcatTimerFactory timers, {
  HashcatJob? job,
}) async {
  service.startOutput = HashcatStartSuccess(
    job ?? buildJob(status: HashcatJobStatus.running),
  );
  final cubit = _buildCubit(service: service, timers: timers);
  await cubit.load();
  await cubit.start();
  return cubit;
}

void main() {
  group('load', () {
    test(
      'seeds the wizard with the launch capture and dedupes history',
      () async {
        final history = FakeHashcatHistoryService()
          ..loadOutput = GetHandshakeHistorySuccess([
            buildHashcatRecord(
              id: 'h1',
              hashPath: '  /hashes/casa.hc22000  ',
              targetSsid: 'Casa',
              networks: const [_casaNetwork],
            ),
            buildHashcatRecord(
              id: 'h2',
              hashPath: '/hashes/b.hc22000',
              targetSsid: 'Vecina',
              networks: const [_vecinaNetwork],
            ),
            buildHashcatRecord(
              id: 'h3',
              hashPath: null,
              targetSsid: 'Sin ruta',
            ),
          ]);
        final service = _readyService();
        final cubit = _buildCubit(service: service, history: history);

        await cubit.load();

        final state = cubit.state;
        expect(history.loadCalls, 1);
        expect(state.hashSources.map((source) => source.id).toList(), [
          'launch',
          'h2',
          'h3',
        ]);
        expect(state.selectedHashIndex, 0);
        expect(state.selectedHash!.id, 'launch');
        expect(state.selectedHash!.subtitle, 'AA:BB:CC:DD:EE:FF · 2 hashes');
        expect(state.hashSources[1].subtitle, contains('canal 6'));
        expect(state.hashSources[2].isAvailable, isFalse);
        expect(state.ssidCandidates, ['Casa', 'Casa1']);
        expect(
          service.lastWordlistsInput!.ssids,
          containsAll(['Casa', 'Vecina', 'Sin ruta']),
        );
        expect(state.wordlists, [_rockyou, _top]);
        expect(state.wordlistsLoading, isFalse);
        expect(state.devices, [defaultDevice]);
        expect(state.devicesLoading, isFalse);
        expect(state.jobs, isEmpty);
        expect(state.jobsLoading, isFalse);
        expect(state.phase, HashcatPhase.idle);
        expect(state.busy, isFalse);
        expect(state.error, isNull);
        expect(state.selectedWordlistIndex, 0);
        expect(state.selectedDeviceIndex, 0);
        await cubit.close();
      },
    );

    test('without a seed selects the first available history source', () async {
      final history = FakeHashcatHistoryService()
        ..loadOutput = GetHandshakeHistorySuccess([
          buildHashcatRecord(
            id: 'r1',
            hashPath: null,
            targetSsid: 'Sin ruta',
            targetBssid: null,
            channel: null,
          ),
          buildHashcatRecord(
            id: 'r2',
            hashPath: '/hashes/b.hc22000',
            targetSsid: 'Vecina',
            networks: const [_vecinaNetwork],
          ),
          buildHashcatRecord(id: 'r3', hashPath: '   ', targetSsid: 'Blank'),
          buildHashcatRecord(
            id: 'r4',
            hashPath: null,
            targetSsid: null,
            targetBssid: 'DE:AD:BE:EF:00:01',
          ),
          buildHashcatRecord(
            id: 'r5',
            hashPath: null,
            targetSsid: null,
            targetBssid: null,
            channel: null,
          ),
          buildHashcatRecord(
            id: 'r6',
            hashPath: '/hashes/b.hc22000',
            targetSsid: 'Duplicada',
          ),
        ]);
      final cubit = _buildCubit(
        service: FakeHashcatService(),
        history: history,
        seed: null,
      );

      await cubit.load();

      final state = cubit.state;
      expect(state.hashSources.map((source) => source.id).toList(), [
        'r1',
        'r2',
        'r3',
        'r4',
        'r5',
      ]);
      expect(state.selectedHashIndex, 1);
      expect(state.selectedHash!.id, 'r2');
      expect(state.hashSources[0].isAvailable, isFalse);
      expect(state.hashSources[2].isAvailable, isFalse);
      expect(state.hashSources[3].label, 'DE:AD:BE:EF:00:01');
      expect(state.hashSources[4].label, 'Captura');
      expect(state.ssidCandidates, contains('Vecina'));
      await cubit.close();
    });

    test(
      'all-unavailable history keeps index zero and no candidates',
      () async {
        final history = FakeHashcatHistoryService()
          ..loadOutput = GetHandshakeHistorySuccess([
            buildHashcatRecord(
              id: 'only',
              hashPath: null,
              targetSsid: null,
              targetBssid: null,
              channel: null,
            ),
          ]);
        final cubit = _buildCubit(
          service: FakeHashcatService(),
          history: history,
          seed: null,
        );

        await cubit.load();

        expect(cubit.state.selectedHashIndex, 0);
        expect(cubit.state.selectedHash!.isAvailable, isFalse);
        expect(cubit.state.ssidCandidates, isEmpty);
        expect(cubit.state.draftConfig, isNull);
        expect(cubit.state.canStart, isFalse);
        await cubit.close();
      },
    );

    test('uses a placeholder label for an empty seed', () async {
      const emptySeed = HashcatLaunchData(
        targetLabel: '   ',
        hashPath: null,
        hashCount: 0,
        networks: [],
        autoStopped: false,
      );
      final service = FakeHashcatService();
      final cubit = _buildCubit(service: service, seed: emptySeed);

      await cubit.load();

      final source = cubit.state.hashSources.single;
      expect(source.label, 'Captura');
      expect(source.subtitle, '0 hashes');
      expect(source.ssid, isNull);
      expect(source.isAvailable, isFalse);
      expect(cubit.state.ssidCandidates, isEmpty);
      expect(service.lastWordlistsInput!.ssids, isEmpty);
      expect(cubit.state.selectedHashIndex, 0);
      await cubit.close();
    });

    test(
      'falls back to generated candidates when the catalog has none',
      () async {
        final cubit = _buildCubit(service: FakeHashcatService());

        await cubit.load();

        expect(cubit.state.ssidCandidates, contains('Casa'));
        expect(cubit.state.ssidCandidates.length, greaterThan(2));
        await cubit.close();
      },
    );

    test('isolates a failing wordlist catalog and retries the load', () async {
      const failure = CouldNotExecute('wordlists_down');
      final service = _readyService()
        ..wordlistsOutput = const HashcatWordlistsFailed(failure);
      final cubit = _buildCubit(service: service, seed: null);

      await cubit.load();

      expect(cubit.state.phase, HashcatPhase.idle);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.wordlistsError, same(failure));
      expect(cubit.state.wordlistsLoading, isFalse);
      expect(cubit.state.error, same(failure));
      expect(cubit.state.devices, [defaultDevice]);
      expect(cubit.state.jobs, isEmpty);

      service.wordlistsOutput = const HashcatWordlistsSuccess(_catalog);
      await cubit.retry();

      expect(service.listCalls, 2);
      expect(cubit.state.error, isNull);
      expect(cubit.state.wordlistsError, isNull);
      expect(cubit.state.wordlists, [_rockyou, _top]);
      await cubit.close();
    });

    test('isolates a failing job history', () async {
      const failure = NotFound('jobs_down');
      final service = _readyService()
        ..jobsOutput = const HashcatJobsFailed(failure);
      final cubit = _buildCubit(service: service);

      await cubit.load();

      expect(cubit.state.error, same(failure));
      expect(cubit.state.jobsLoading, isFalse);
      expect(cubit.state.jobs, isEmpty);
      expect(cubit.state.wordlists, [_rockyou, _top]);
      expect(cubit.state.devices, [defaultDevice]);
      expect(cubit.state.phase, HashcatPhase.idle);
      await cubit.close();
    });

    test('isolates a failing device detection', () async {
      const failure = InvalidOperation('devices_down');
      final service = _readyService()
        ..devicesOutput = const HashcatDevicesFailed(failure);
      final cubit = _buildCubit(service: service);

      await cubit.load();

      expect(cubit.state.error, same(failure));
      expect(cubit.state.devicesError, same(failure));
      expect(cubit.state.devicesLoading, isFalse);
      expect(cubit.state.devices, isEmpty);
      expect(cubit.state.wordlists, [_rockyou, _top]);
      expect(cubit.state.phase, HashcatPhase.idle);
      await cubit.close();
    });

    test('keeps the history error when every other source fails', () async {
      const historyFailure = CouldNotExecute('history_down');
      const wordsFailure = NotFound('words_down');
      const jobsFailure = NotFound('jobs_down');
      const devicesFailure = NotFound('devices_down');
      final history = FakeHashcatHistoryService()
        ..loadOutput = const GetHandshakeHistoryFailed(historyFailure);
      final service = FakeHashcatService()
        ..wordlistsOutput = const HashcatWordlistsFailed(wordsFailure)
        ..jobsOutput = const HashcatJobsFailed(jobsFailure)
        ..devicesOutput = const HashcatDevicesFailed(devicesFailure);
      final cubit = _buildCubit(service: service, history: history, seed: null);

      await cubit.load();

      expect(cubit.state.error, same(historyFailure));
      expect(cubit.state.wordlistsError, same(wordsFailure));
      expect(cubit.state.devicesError, same(devicesFailure));
      expect(cubit.state.hashSources, isEmpty);
      expect(cubit.state.jobsLoading, isFalse);
      expect(cubit.state.devicesLoading, isFalse);
      await cubit.close();
    });

    test('stops after closing while the history is loading', () async {
      final history = FakeHashcatHistoryService()..gate = Completer<void>();
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);

      final pending = cubit.load();
      await pumpEventQueue();
      expect(history.loadCalls, 1);
      expect(cubit.state.phase, HashcatPhase.loading);

      await cubit.close();
      await cubit.load();
      history.gate!.complete();
      await pending;

      expect(service.listCalls, 0);
      expect(service.detectCalls, 0);
      expect(cubit.state.phase, HashcatPhase.loading);
    });

    test('stops after closing while the services are loading', () async {
      final service = _readyService()..gate = Completer<void>();
      final cubit = _buildCubit(service: service, seed: null);

      final pending = cubit.load();
      await pumpEventQueue();
      expect(service.listCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.phase, HashcatPhase.loading);
      expect(cubit.state.busy, isTrue);
    });
  });

  group('wizard navigation', () {
    test('moves between steps and stops at both ends', () async {
      final cubit = _buildCubit(service: FakeHashcatService());

      expect(cubit.state.step, HashcatWizardStep.hashSource);
      cubit.nextStep();
      expect(cubit.state.step, HashcatWizardStep.profile);
      cubit.previousStep();
      expect(cubit.state.step, HashcatWizardStep.hashSource);
      cubit.previousStep();
      expect(cubit.state.step, HashcatWizardStep.hashSource);

      cubit.goToStep(HashcatWizardStep.review);
      expect(cubit.state.step, HashcatWizardStep.review);
      cubit.nextStep();
      expect(cubit.state.step, HashcatWizardStep.review);

      cubit.goToStep(HashcatWizardStep.rules);
      expect(cubit.state.step, HashcatWizardStep.rules);
      await cubit.close();
    });

    test(
      'start from review without a capture only reports the blocker',
      () async {
        final service = FakeHashcatService();
        final cubit = _buildCubit(service: service, seed: null);

        cubit.goToStep(HashcatWizardStep.review);
        await cubit.start();

        expect(cubit.state.step, HashcatWizardStep.review);
        expect(cubit.state.notice, 'Seleccioná una captura con hashes.');
        expect(cubit.state.previewCommand, isNull);
        expect(service.startCalls, 0);

        cubit.goToStep(HashcatWizardStep.hashSource);
        expect(cubit.state.notice, isNull);
        await cubit.close();
      },
    );
  });

  group('panel view', () {
    test(
      'setView switches the view and keeps the wizard and job intact',
      () async {
        final service = FakeHashcatService();
        final timers = FakeHashcatTimerFactory();
        final cubit = await _startRunning(service, timers);
        final step = cubit.state.step;
        final job = cubit.state.job;
        final hash = cubit.state.selectedHash;

        expect(cubit.state.view, HashcatPanelView.wizard);
        cubit.setView(HashcatPanelView.jobs);

        expect(cubit.state.view, HashcatPanelView.jobs);
        expect(cubit.state.step, step);
        expect(cubit.state.job, job);
        expect(cubit.state.selectedHash, hash);
        expect(cubit.state.notice, isNull);
        await cubit.close();
      },
    );

    test('setView on the active view does not emit', () async {
      final cubit = _buildCubit(service: FakeHashcatService());
      final initial = cubit.state;

      cubit.setView(HashcatPanelView.wizard);
      expect(identical(cubit.state, initial), isTrue);

      cubit.setView(HashcatPanelView.hashes);
      final hashes = cubit.state;
      expect(hashes.view, HashcatPanelView.hashes);

      cubit.setView(HashcatPanelView.hashes);
      expect(identical(cubit.state, hashes), isTrue);
      await cubit.close();
    });
  });

  group('draft selection', () {
    test(
      'selectHashSource recalculates candidates and resets the dictionary',
      () async {
        final history = FakeHashcatHistoryService()
          ..loadOutput = GetHandshakeHistorySuccess([
            buildHashcatRecord(
              id: 'h1',
              hashPath: '/hashes/b.hc22000',
              targetSsid: 'Vecina',
              networks: const [_vecinaNetwork],
            ),
            buildHashcatRecord(id: 'h2', hashPath: null),
          ]);
        final cubit = _buildCubit(history: history);
        await cubit.load();
        expect(cubit.state.hashSources.length, 3);

        cubit.setUseSsidDictionary(true);
        cubit.selectWordlist(1);
        expect(cubit.state.useSsidDictionary, isTrue);
        expect(cubit.state.selectedWordlistIndex, 1);

        var before = cubit.state;
        cubit.selectHashSource(-1);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectHashSource(3);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectHashSource(2);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectHashSource(0);
        expect(identical(cubit.state, before), isTrue);

        cubit.selectHashSource(1);

        expect(cubit.state.selectedHashIndex, 1);
        expect(cubit.state.selectedHash!.id, 'h1');
        expect(cubit.state.ssidCandidates, contains('Vecina'));
        expect(cubit.state.ssidCandidates, isNot(contains('Casa')));
        expect(cubit.state.useSsidDictionary, isFalse);
        expect(cubit.state.selectedWordlistIndex, 0);
        expect(cubit.state.notice, isNull);
        await cubit.close();
      },
    );

    test(
      'selectDevice and selectWordlist ignore out-of-range indexes',
      () async {
        const gpu = HashcatDevice(
          backendName: 'OpenCL',
          deviceId: 2,
          type: HashcatDeviceType.gpu,
          name: 'GeForce GTX',
          vendor: 'NVIDIA',
          memoryMb: 4096,
        );
        final service = _readyService()
          ..devicesOutput = const HashcatDevicesSuccess([defaultDevice, gpu]);
        final cubit = _buildCubit(service: service);
        await cubit.load();

        var before = cubit.state;
        cubit.selectDevice(-1);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectDevice(2);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectDevice(1);
        expect(cubit.state.selectedDevice!.name, 'GeForce GTX');

        before = cubit.state;
        cubit.selectWordlist(-1);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectWordlist(2);
        expect(identical(cubit.state, before), isTrue);
        cubit.selectWordlist(1);
        expect(cubit.state.selectedWordlist!.path, '/words/top.txt');
        expect(cubit.state.notice, isNull);
        await cubit.close();
      },
    );
  });

  group('profile and advanced options', () {
    test(
      'applyProfile replaces rules until the operator customizes them',
      () async {
        final cubit = _buildCubit();
        await cubit.load();
        expect(cubit.state.selectedRuleIds, ['basic']);
        expect(cubit.state.rulesCustomized, isFalse);

        cubit.applyProfile(HashcatEffortProfile.intense);
        expect(cubit.state.profile, HashcatEffortProfile.intense);
        expect(cubit.state.selectedRuleIds, ['basic', 'years']);
        expect(cubit.state.rulesCustomized, isFalse);

        cubit.toggleRule('years');
        expect(cubit.state.selectedRuleIds, ['basic']);
        expect(cubit.state.rulesCustomized, isTrue);

        cubit.toggleRule('combo');
        expect(cubit.state.selectedRuleIds, ['basic', 'combo']);

        cubit.applyProfile(HashcatEffortProfile.maximum);
        expect(cubit.state.profile, HashcatEffortProfile.maximum);
        expect(cubit.state.selectedRuleIds, ['basic', 'combo']);
        await cubit.close();
      },
    );

    test('advanced setters update the state and the command preview', () async {
      final cubit = _buildCubit();
      await cubit.load();

      expect(cubit.state.previewCommand, isNotNull);

      cubit.setHashModeOverride(22001);
      expect(cubit.state.hashModeOverride, 22001);
      expect(cubit.state.previewCommand!.arguments, contains('22001'));

      cubit.setHashModeOverride(null);
      expect(cubit.state.hashModeOverride, isNull);

      cubit.setAutoPause(true);
      expect(cubit.state.autoPauseEnabled, isTrue);
      expect(
        cubit.state.previewCommand!.arguments,
        contains('--hwmon-temp-abort=80'),
      );

      cubit.setTempThreshold(70);
      expect(cubit.state.tempThresholdC, 70);
      expect(
        cubit.state.previewCommand!.arguments,
        contains('--hwmon-temp-abort=70'),
      );

      cubit.setForce(true);
      expect(cubit.state.force, isTrue);
      expect(cubit.state.previewCommand!.arguments, contains('--force'));
      await cubit.close();
    });
  });

  group('start', () {
    test('writes the SSID dictionary, launches the job and polls', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = _buildCubit(service: service, timers: timers);
      await cubit.load();
      cubit.setUseSsidDictionary(true);
      final candidates = cubit.state.ssidCandidates;

      await cubit.start();

      expect(service.writeSsidCalls, 1);
      expect(service.lastWriteInput!.jobId, 'ssid_1234');
      expect(service.lastWriteInput!.candidates, candidates);
      expect(service.startCalls, 1);
      expect(
        service.lastStartInput!.config.wordlistPath,
        '/jobs/job-1/ssid_candidates.txt',
      );
      expect(service.lastStartInput!.config.hashPath, '/hashes/casa.hc22000');

      final state = cubit.state;
      expect(state.phase, HashcatPhase.running);
      expect(state.busy, isFalse);
      expect(state.job!.id, 'job-1');
      expect(state.consoleLines, isEmpty);
      expect(state.nextLine, 0);
      expect(state.findings, isEmpty);
      expect(timers.createCalls, 1);
      expect(timers.hasActive, isTrue);
      expect(timers.interval, const Duration(seconds: 2));
      expect(service.statusCalls, 0);

      await timers.tick();
      expect(service.statusCalls, 1);

      await cubit.start();
      expect(cubit.state.notice, 'El trabajo ya está en ejecución.');
      expect(service.startCalls, 1);
      await cubit.close();
    });

    test(
      'fails when the SSID wordlist cannot be written and retries',
      () async {
        const failure = CouldNotExecute('ssid_write_failed');
        final service = _readyService()
          ..writeSsidOutput = const HashcatWordlistWriteFailed(failure);
        final timers = FakeHashcatTimerFactory();
        final cubit = _buildCubit(service: service, timers: timers);
        await cubit.load();
        cubit.setUseSsidDictionary(true);

        await cubit.start();

        expect(cubit.state.phase, HashcatPhase.failed);
        expect(cubit.state.error, same(failure));
        expect(cubit.state.busy, isFalse);
        expect(service.startCalls, 0);
        expect(timers.createCalls, 0);

        service.writeSsidOutput = const HashcatWordlistWriteSuccess(
          '/jobs/job-1/ssid_candidates.txt',
        );
        await cubit.retry();

        expect(service.writeSsidCalls, 2);
        expect(service.startCalls, 1);
        expect(cubit.state.phase, HashcatPhase.running);
        expect(cubit.state.error, isNull);
        await cubit.close();
      },
    );

    test('fails when the job cannot be launched and retries', () async {
      const failure = InvalidOperation('no_backend');
      final service = _readyService()
        ..startOutput = const HashcatStartFailed(failure);
      final timers = FakeHashcatTimerFactory();
      final cubit = _buildCubit(service: service, timers: timers);
      await cubit.load();

      await cubit.start();

      expect(cubit.state.phase, HashcatPhase.failed);
      expect(cubit.state.error, same(failure));
      expect(cubit.state.busy, isFalse);
      expect(timers.createCalls, 0);

      service.startOutput = HashcatStartSuccess(
        buildJob(status: HashcatJobStatus.running),
      );
      await cubit.retry();

      expect(service.startCalls, 2);
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test('ignores a second start while busy', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = _buildCubit(service: service, timers: timers);
      await cubit.load();
      service.gate = Completer<void>();

      final pending = cubit.start();
      await pumpEventQueue();
      expect(cubit.state.busy, isTrue);
      expect(service.startCalls, 1);

      await cubit.start();
      expect(service.startCalls, 1);

      service.gate!.complete();
      await pending;
      expect(cubit.state.phase, HashcatPhase.running);
      await cubit.close();
    });

    test('stops after closing while the SSID wordlist is written', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);
      await cubit.load();
      cubit.setUseSsidDictionary(true);
      service.gate = Completer<void>();

      final pending = cubit.start();
      await pumpEventQueue();
      expect(service.writeSsidCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(service.startCalls, 0);
      expect(cubit.state.phase, HashcatPhase.starting);
    });

    test('stops after closing while the job is launched', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);
      await cubit.load();
      service.gate = Completer<void>();

      final pending = cubit.start();
      await pumpEventQueue();
      expect(service.startCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.phase, HashcatPhase.starting);
    });
  });

  group('refreshStatus', () {
    test('appends lines, advances the cursor and updates metrics', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(
          lines: const [_lineA, _lineB],
          snapshot: const HashcatStatusSnapshot(
            progressDone: 5,
            progressTotal: 10,
            speedHps: 12.5,
            etaSeconds: 9,
            recoveredHashes: 1,
            totalHashes: 2,
          ),
          findings: const [_finding],
        ),
        temperatureC: 60,
      );
      await cubit.refreshStatus();

      var state = cubit.state;
      expect(state.consoleLines, const [_lineA, _lineB]);
      expect(state.nextLine, 2);
      expect(state.progressDone, 5);
      expect(state.progressTotal, 10);
      expect(state.progressFraction, 0.5);
      expect(state.speedHps, 12.5);
      expect(state.etaSeconds, 9);
      expect(state.recoveredHashes, 1);
      expect(state.totalHashes, 2);
      expect(state.findings, const [_finding]);
      expect(state.temperatureC, 60);
      expect(state.maxTemperatureC, 60);
      expect(state.job!.maxTemperatureC, 60);
      expect(state.thermalLevel, HashcatThermalLevel.normal);
      expect(state.phase, HashcatPhase.running);
      expect(service.lastStatusInput!.fromLine, 0);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(
          lines: const [_lineC],
          fromLine: 2,
          nextLine: 5,
          truncated: true,
        ),
      );
      await cubit.refreshStatus();

      state = cubit.state;
      expect(state.consoleLines, const [_lineA, _lineB, _lineC]);
      expect(state.consoleTruncated, isTrue);
      expect(state.nextLine, 5);
      expect(state.speedHps, 12.5);
      expect(state.etaSeconds, 9);
      expect(state.maxTemperatureC, 60);
      expect(state.temperatureC, isNull);
      expect(service.lastStatusInput!.fromLine, 2);
      await cubit.close();
    });

    test('caps the console buffer at maxConsoleLines', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(
          lines: [
            for (var index = 0; index < 2001; index++)
              HashcatConsoleLine(text: 'line-$index', isError: false),
          ],
          nextLine: 2001,
        ),
      );

      await cubit.refreshStatus();

      expect(cubit.state.consoleLines.length, HashcatState.maxConsoleLines);
      expect(cubit.state.consoleLines.first.text, 'line-1');
      expect(cubit.state.consoleLines.last.text, 'line-2000');
      expect(cubit.state.consoleTruncated, isTrue);
      expect(cubit.state.nextLine, 2001);
      await cubit.close();
    });

    test('stops polling on paused and pausedThermal statuses', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      service.jobsOutput = HashcatJobsSuccess([buildJob(status: _paused)]);
      final loads = service.loadCalls;

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(status: _paused),
      );
      await cubit.refreshStatus();

      expect(cubit.state.phase, HashcatPhase.paused);
      expect(cubit.state.pausedByThermal, isFalse);
      expect(cubit.state.job!.status, _paused);
      expect(timers.hasActive, isFalse);
      expect(service.loadCalls, loads + 1);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(status: _pausedThermal),
      );
      await cubit.refreshStatus();

      expect(cubit.state.phase, HashcatPhase.paused);
      expect(cubit.state.pausedByThermal, isTrue);
      expect(cubit.state.job!.status, _pausedThermal);
      await cubit.close();
    });

    test(
      'finishes on terminal statuses and reloads the history once',
      () async {
        const terminals = [
          HashcatJobStatus.completed,
          HashcatJobStatus.exhausted,
          HashcatJobStatus.stopped,
        ];
        for (final status in terminals) {
          final service = _readyService();
          final timers = FakeHashcatTimerFactory();
          final cubit = await _startRunning(service, timers);
          final loads = service.loadCalls;
          service.jobsOutput = HashcatJobsSuccess([buildJob(status: status)]);
          service.statusOutput = HashcatStatusSuccess(
            status: buildLiveStatus(status: status, exitCode: 0),
          );

          await cubit.refreshStatus();

          expect(cubit.state.phase, HashcatPhase.finished);
          expect(cubit.state.job!.status, status);
          expect(timers.hasActive, isFalse);
          expect(service.loadCalls, loads + 1);
          await cubit.close();
        }
      },
    );

    test('fails the phase and normalizes the job error', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(status: HashcatJobStatus.failed, exitCode: 1),
      );

      await cubit.refreshStatus();

      expect(cubit.state.phase, HashcatPhase.failed);
      expect(cubit.state.job!.status, HashcatJobStatus.failed);
      expect(cubit.state.job!.exitCode, 1);
      final error = cubit.state.error!;
      expect(error, isA<CouldNotExecute>());
      expect((error as CouldNotExecute).details, isNull);
      expect(timers.hasActive, isFalse);

      final detailService = _readyService();
      final detailCubit = await _startRunning(
        detailService,
        FakeHashcatTimerFactory(),
        job: buildJob(status: HashcatJobStatus.running, error: 'boom'),
      );
      detailService.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(status: HashcatJobStatus.failed),
      );

      await detailCubit.refreshStatus();

      final details = detailCubit.state.error! as CouldNotExecute;
      expect(details.code, 'hashcat_job_failed');
      expect(details.details, 'boom');
      await cubit.close();
      await detailCubit.close();
    });

    test('keeps polling on one error and stops after three', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      const failure = CouldNotExecute('poll_failed');
      service.statusOutput = const HashcatStatusFailed(failure);

      await cubit.refreshStatus();
      expect(cubit.state.error, same(failure));
      expect(cubit.state.notice, isNull);
      expect(timers.hasActive, isTrue);

      await cubit.refreshStatus();
      expect(cubit.state.notice, isNull);
      expect(timers.hasActive, isTrue);

      await cubit.refreshStatus();
      expect(cubit.state.notice, 'No se pudo leer el estado del trabajo.');
      expect(timers.hasActive, isFalse);
      expect(service.statusCalls, 3);

      service.statusOutput = null;
      await cubit.retry();

      expect(service.statusCalls, 4);
      expect(cubit.state.error, isNull);
      expect(cubit.state.notice, isNull);
      expect(cubit.state.phase, HashcatPhase.running);
      await cubit.close();
    });

    test('does nothing without an active job', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);

      await cubit.refreshStatus();

      expect(service.statusCalls, 0);
      expect(cubit.state.phase, HashcatPhase.idle);
      await cubit.close();
    });
  });

  group('temperature', () {
    test('records the warning once and never resets it', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(
        service,
        timers,
        job: buildJob(status: HashcatJobStatus.running, tempThresholdC: 80),
      );

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 76,
      );
      await cubit.refreshStatus();
      expect(cubit.state.thermalWarningShown, isTrue);
      expect(cubit.state.thermalLevel, HashcatThermalLevel.warning);
      expect(cubit.state.maxTemperatureC, 76);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 77,
      );
      await cubit.refreshStatus();
      expect(cubit.state.thermalWarningShown, isTrue);
      expect(cubit.state.maxTemperatureC, 77);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 50,
      );
      await cubit.refreshStatus();
      expect(cubit.state.thermalWarningShown, isTrue);
      expect(cubit.state.thermalLevel, HashcatThermalLevel.normal);
      expect(cubit.state.maxTemperatureC, 77);
      expect(cubit.state.temperatureC, 50);
      expect(service.controlCalls, 0);
      await cubit.close();
    });

    test('auto pauses once and does not auto resume', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(
        service,
        timers,
        job: buildJob(
          status: HashcatJobStatus.running,
          autoPauseEnabled: true,
          tempThresholdC: 80,
        ),
      );
      service.jobsOutput = HashcatJobsSuccess([buildJob(status: _paused)]);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 80.5,
      );
      await cubit.refreshStatus();

      expect(service.controlCalls, 1);
      expect(service.lastControlInput!.action, HashcatJobControlAction.pause);
      expect(service.lastControlInput!.jobId, 'job-1');
      expect(cubit.state.phase, HashcatPhase.paused);
      expect(cubit.state.pausedByThermal, isTrue);
      expect(cubit.state.notice, 'Pausado por temperatura');
      expect(cubit.state.job!.status, _paused);
      expect(timers.hasActive, isFalse);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 85,
      );
      await timers.tick();
      expect(service.controlCalls, 1);
      expect(cubit.state.phase, HashcatPhase.paused);

      await cubit.resume();
      expect(service.controlCalls, 2);
      expect(service.lastControlInput!.action, HashcatJobControlAction.resume);
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.pausedByThermal, isFalse);
      expect(timers.hasActive, isTrue);

      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 81,
      );
      await cubit.refreshStatus();
      expect(service.controlCalls, 3);
      expect(service.lastControlInput!.action, HashcatJobControlAction.pause);
      expect(cubit.state.pausedByThermal, isTrue);
      expect(timers.hasActive, isFalse);
      await cubit.close();
    });

    test('high temperature without auto pause never pauses', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(
        service,
        timers,
        job: buildJob(status: HashcatJobStatus.running, tempThresholdC: 80),
      );
      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 90,
      );

      await cubit.refreshStatus();

      expect(service.controlCalls, 0);
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.thermalLevel, HashcatThermalLevel.critical);
      expect(cubit.state.pausedByThermal, isFalse);
      expect(timers.hasActive, isTrue);
      await cubit.close();
    });

    test('a failing auto pause keeps the run alive', () async {
      const failure = CouldNotExecute('pause_failed');
      final service = _readyService()
        ..controlOutput = const HashcatControlFailed(failure);
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(
        service,
        timers,
        job: buildJob(
          status: HashcatJobStatus.running,
          autoPauseEnabled: true,
          tempThresholdC: 80,
        ),
      );
      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 81,
      );

      await cubit.refreshStatus();

      expect(service.controlCalls, 1);
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.pausedByThermal, isFalse);
      expect(cubit.state.error, same(failure));
      expect(cubit.state.notice, isNull);
      expect(timers.hasActive, isTrue);
      await cubit.close();
    });

    test('stops after closing during the auto pause', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(
        service,
        timers,
        job: buildJob(
          status: HashcatJobStatus.running,
          autoPauseEnabled: true,
          tempThresholdC: 80,
        ),
      );
      service.controlGate = Completer<void>();
      service.statusOutput = HashcatStatusSuccess(
        status: buildLiveStatus(),
        temperatureC: 81,
      );

      final pending = cubit.refreshStatus();
      await pumpEventQueue();
      expect(service.controlCalls, 1);

      await cubit.close();
      service.controlGate!.complete();
      await pending;

      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.pausedByThermal, isFalse);
    });
  });

  group('run controls', () {
    test('pause stops polling and reports failures', () async {
      final empty = _buildCubit(service: FakeHashcatService());
      await empty.pause();
      expect(empty.state.phase, HashcatPhase.idle);
      await empty.close();

      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);

      await cubit.pause();
      expect(service.controlCalls, 1);
      expect(service.lastControlInput!.action, HashcatJobControlAction.pause);
      expect(cubit.state.phase, HashcatPhase.paused);
      expect(cubit.state.job!.status, _paused);
      expect(timers.hasActive, isFalse);

      await cubit.pause();
      expect(service.controlCalls, 1);
      await cubit.close();

      const failure = CouldNotExecute('pause_failed');
      final failing = _readyService()
        ..controlOutput = const HashcatControlFailed(failure);
      final failingCubit = await _startRunning(
        failing,
        FakeHashcatTimerFactory(),
      );

      await failingCubit.pause();

      expect(failingCubit.state.phase, HashcatPhase.running);
      expect(failingCubit.state.error, same(failure));
      await failingCubit.close();
    });

    test('resume restarts the poll and reports failures', () async {
      final empty = _buildCubit(service: FakeHashcatService());
      await empty.resume();
      expect(empty.state.phase, HashcatPhase.idle);
      await empty.close();

      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      await cubit.pause();
      expect(timers.hasActive, isFalse);

      const failure = CouldNotExecute('resume_failed');
      service.controlOutput = const HashcatControlFailed(failure);
      await cubit.resume();

      expect(service.controlCalls, 2);
      expect(service.lastControlInput!.action, HashcatJobControlAction.resume);
      expect(cubit.state.phase, HashcatPhase.paused);
      expect(cubit.state.error, same(failure));
      expect(timers.hasActive, isFalse);

      service.controlOutput = const HashcatControlSuccess();
      await cubit.resume();

      expect(service.controlCalls, 3);
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.job!.status, HashcatJobStatus.running);
      expect(cubit.state.error, isNull);
      expect(timers.hasActive, isTrue);
      await cubit.close();
    });

    test('stop finishes the run and reports failures', () async {
      final empty = _buildCubit(service: FakeHashcatService());
      await empty.stop();
      expect(empty.state.phase, HashcatPhase.idle);
      await empty.close();

      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);

      await cubit.stop();
      expect(service.controlCalls, 1);
      expect(service.lastControlInput!.action, HashcatJobControlAction.stop);
      expect(cubit.state.phase, HashcatPhase.finished);
      expect(cubit.state.job!.status, HashcatJobStatus.stopped);
      expect(cubit.state.pausedByThermal, isFalse);
      expect(timers.hasActive, isFalse);
      await cubit.close();

      const failure = CouldNotExecute('stop_failed');
      final failing = _readyService()
        ..controlOutput = const HashcatControlFailed(failure);
      final failingCubit = await _startRunning(
        failing,
        FakeHashcatTimerFactory(),
      );

      await failingCubit.stop();

      expect(failingCubit.state.phase, HashcatPhase.running);
      expect(failingCubit.state.error, same(failure));
      await failingCubit.close();
    });

    test('resumeJob restores the job and starts polling', () async {
      final service = FakeHashcatService()
        ..restoreOutput = HashcatRestoreSuccess(
          buildJob(
            status: HashcatJobStatus.running,
            progressDone: 10,
            progressTotal: 20,
          ).copyWith(
            recoveredHashes: 1,
            totalHashes: 3,
            findings: const [_finding],
            maxTemperatureC: 55,
          ),
        );
      final timers = FakeHashcatTimerFactory();
      final cubit = _buildCubit(service: service, timers: timers);

      await cubit.resumeJob('job-9');

      expect(service.restoreCalls, 1);
      expect(service.lastRestoreInput!.jobId, 'job-9');
      final state = cubit.state;
      expect(state.phase, HashcatPhase.running);
      expect(state.job!.id, 'job-1');
      expect(state.progressDone, 10);
      expect(state.progressTotal, 20);
      expect(state.recoveredHashes, 1);
      expect(state.totalHashes, 3);
      expect(state.findings, const [_finding]);
      expect(state.maxTemperatureC, 55);
      expect(state.speedHps, isNull);
      expect(state.etaSeconds, isNull);
      expect(state.temperatureC, isNull);
      expect(state.thermalLevel, HashcatThermalLevel.normal);
      expect(state.consoleLines, isEmpty);
      expect(timers.hasActive, isTrue);
      expect(service.statusCalls, 0);

      await timers.tick();
      expect(service.statusCalls, 1);
      await cubit.close();
    });

    test('resumeJob failure keeps the wizard and can be retried', () async {
      const failure = NotFound('restore_missing');
      final service = FakeHashcatService()
        ..restoreOutput = const HashcatRestoreFailed(failure);
      final timers = FakeHashcatTimerFactory();
      final cubit = _buildCubit(service: service, timers: timers);

      await cubit.resumeJob('job-9');

      expect(cubit.state.phase, HashcatPhase.idle);
      expect(cubit.state.error, same(failure));
      expect(cubit.state.notice, 'No se pudo reanudar');
      expect(timers.createCalls, 0);

      service.restoreOutput = HashcatRestoreSuccess(
        buildJob(status: HashcatJobStatus.running),
      );
      await cubit.retry();

      expect(service.restoreCalls, 2);
      expect(service.lastRestoreInput!.jobId, 'job-9');
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.error, isNull);
      expect(cubit.state.notice, isNull);
      await cubit.close();
    });

    test('stops after closing during the restore', () async {
      final service = FakeHashcatService()..gate = Completer<void>();
      final cubit = _buildCubit(service: service);

      final pending = cubit.resumeJob('job-9');
      await pumpEventQueue();
      expect(service.restoreCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.phase, HashcatPhase.idle);
      expect(cubit.state.busy, isFalse);
    });
  });

  group('history', () {
    test('deleteJob of the active job resets the wizard', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      final loads = service.loadCalls;

      await cubit.deleteJob('job-1');

      expect(service.deleteCalls, 1);
      expect(cubit.state.phase, HashcatPhase.idle);
      expect(cubit.state.job, isNull);
      expect(cubit.state.consoleLines, isEmpty);
      expect(cubit.state.progressDone, 0);
      expect(cubit.state.findings, isEmpty);
      expect(cubit.state.temperatureC, isNull);
      expect(cubit.state.maxTemperatureC, 0);
      expect(cubit.state.thermalLevel, HashcatThermalLevel.normal);
      expect(timers.hasActive, isFalse);
      expect(service.loadCalls, loads + 1);
      await cubit.close();
    });

    test('deleteJob of a historical job reloads the history', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      service.jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-1', status: HashcatJobStatus.running),
        buildJob(id: 'job-2', status: HashcatJobStatus.completed),
      ]);
      await cubit.refreshJobs();
      final loads = service.loadCalls;

      await cubit.deleteJob('job-2');

      expect(service.deleteCalls, 1);
      expect(cubit.state.job!.id, 'job-1');
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.jobs.length, 2);
      expect(service.loadCalls, loads + 1);
      await cubit.close();
    });

    test('deleteJob reports a failure', () async {
      const failure = NotFound('delete_failed');
      final service = _readyService()
        ..deleteOutput = const HashcatDeleteFailed(failure);
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);

      await cubit.deleteJob('job-1');

      expect(cubit.state.error, same(failure));
      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.job!.id, 'job-1');
      await cubit.close();
    });

    test('stops after closing during the delete', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);
      service.gate = Completer<void>();

      final pending = cubit.deleteJob('job-1');
      await pumpEventQueue();
      expect(service.deleteCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.phase, HashcatPhase.running);
      expect(cubit.state.job!.id, 'job-1');
    });

    test('refreshJobs replaces the history and reports failures', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);
      await cubit.load();

      service.jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-1'),
        buildJob(id: 'job-2', status: HashcatJobStatus.completed),
      ]);
      await cubit.refreshJobs();

      expect(cubit.state.jobs.length, 2);
      expect(cubit.state.jobsLoading, isFalse);
      expect(cubit.state.error, isNull);

      const failure = NotFound('jobs_down');
      service.jobsOutput = const HashcatJobsFailed(failure);
      await cubit.refreshJobs();

      expect(cubit.state.error, same(failure));
      expect(cubit.state.jobsLoading, isFalse);
      expect(cubit.state.jobs.length, 2);
      await cubit.close();
    });

    test('stops after closing during the history reload', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);
      await cubit.load();
      service.gate = Completer<void>();

      final pending = cubit.refreshJobs();
      await pumpEventQueue();
      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.jobsLoading, isTrue);

      final calls = service.loadCalls;
      await cubit.refreshJobs();
      expect(service.loadCalls, calls);
    });

    test(
      'selectJob maps persisted statuses without starting the poll',
      () async {
        final statuses = <String, HashcatJobStatus>{
          'queued': HashcatJobStatus.queued,
          'running': HashcatJobStatus.running,
          'paused': _paused,
          'thermal': _pausedThermal,
          'completed': HashcatJobStatus.completed,
          'exhausted': HashcatJobStatus.exhausted,
          'stopped': HashcatJobStatus.stopped,
          'failed': HashcatJobStatus.failed,
        };
        final service = _readyService()
          ..jobsOutput = HashcatJobsSuccess([
            for (final entry in statuses.entries)
              buildJob(id: entry.key, status: entry.value),
          ]);
        final timers = FakeHashcatTimerFactory();
        final cubit = _buildCubit(service: service, timers: timers);
        await cubit.load();
        await cubit.refreshJobs();

        const expected = {
          'queued': HashcatPhase.idle,
          'running': HashcatPhase.paused,
          'paused': HashcatPhase.paused,
          'thermal': HashcatPhase.paused,
          'completed': HashcatPhase.finished,
          'exhausted': HashcatPhase.finished,
          'stopped': HashcatPhase.finished,
          'failed': HashcatPhase.failed,
        };
        for (final entry in expected.entries) {
          cubit.selectJob(entry.key);
          expect(cubit.state.job!.id, entry.key);
          expect(cubit.state.phase, entry.value);
        }

        final state = cubit.state;
        cubit.selectJob('unknown');
        expect(identical(cubit.state, state), isTrue);
        cubit.selectJob('failed');
        expect(identical(cubit.state, state), isTrue);

        expect(timers.createCalls, 0);
        expect(service.statusCalls, 0);
        await cubit.close();
      },
    );

    test(
      'selecting a historical job stops the poll and does not restart it',
      () async {
        final service = _readyService();
        final timers = FakeHashcatTimerFactory();
        final cubit = await _startRunning(service, timers);
        service.jobsOutput = HashcatJobsSuccess([
          buildJob(id: 'history', status: HashcatJobStatus.completed),
        ]);
        await cubit.refreshJobs();
        expect(timers.hasActive, isTrue);

        cubit.selectJob('history');

        expect(cubit.state.job!.id, 'history');
        expect(cubit.state.phase, HashcatPhase.finished);
        expect(timers.hasActive, isFalse);
        expect(timers.createCalls, 1);
        await pumpEventQueue();
        expect(service.statusCalls, 0);

        await cubit.refreshStatus();
        expect(service.statusCalls, 0);
        await cubit.close();
      },
    );

    test('retry does nothing without a previous failure', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);

      await cubit.retry();

      expect(service.listCalls, 0);
      expect(service.startCalls, 0);
      expect(service.restoreCalls, 0);
      expect(service.statusCalls, 0);
      await cubit.close();
    });

    test('close cancels the poll without touching the job', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final cubit = await _startRunning(service, timers);

      await cubit.close();

      expect(timers.hasActive, isFalse);
      expect(timers.cancelCalls, 1);
      expect(service.controlCalls, 0);
      expect(cubit.isClosed, isTrue);
    });
  });

  group('refreshHashes', () {
    test('adds new history sources and jobs with capture metadata', () async {
      final history = FakeHashcatHistoryService()
        ..loadOutput = GetHandshakeHistorySuccess([
          buildHashcatRecord(
            id: 'h1',
            hashPath: '/hashes/b.hc22000',
            targetSsid: 'Vecina',
            channel: 11,
          ),
        ]);
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);
      await cubit.load();
      cubit.goToStep(HashcatWizardStep.review);

      history.loadOutput = GetHandshakeHistorySuccess([
        buildHashcatRecord(
          id: 'h1',
          hashPath: '/hashes/b.hc22000',
          targetSsid: 'Vecina',
          channel: 11,
        ),
        buildHashcatRecord(
          id: 'h2',
          hashPath: '/hashes/c.hc22000',
          targetSsid: 'Tercera',
        ),
      ]);
      service.jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-new', hashPath: '/hashes/c.hc22000'),
      ]);

      await cubit.refreshHashes();

      final state = cubit.state;
      expect(
        state.hashSources.map((source) => source.id),
        containsAll(['launch', 'h1', 'h2']),
      );
      final record = state.hashSources.firstWhere(
        (source) => source.id == 'h1',
      );
      expect(record.captureAt, defaultNow);
      expect(record.channel, 11);
      expect(state.jobs.single.id, 'job-new');
      expect(state.jobsLoading, isFalse);
      expect(state.step, HashcatWizardStep.review);
      expect(state.phase, HashcatPhase.idle);
      expect(state.error, isNull);
      await cubit.close();
    });

    test('keeps the wizard, the active job and the SSID dictionary', () async {
      final service = _readyService();
      final timers = FakeHashcatTimerFactory();
      final history = FakeHashcatHistoryService();
      final cubit = _buildCubit(
        service: service,
        history: history,
        timers: timers,
      );
      await cubit.load();
      cubit.goToStep(HashcatWizardStep.review);
      cubit.setUseSsidDictionary(true);
      service.startOutput = HashcatStartSuccess(
        buildJob(status: HashcatJobStatus.running),
      );
      await cubit.start();
      final before = cubit.state;
      final candidates = before.ssidCandidates;

      history.loadOutput = GetHandshakeHistorySuccess([
        buildHashcatRecord(id: 'h9', hashPath: '/hashes/z.hc22000'),
      ]);
      service.jobsOutput = HashcatJobsSuccess([before.job!]);

      await cubit.refreshHashes();

      final after = cubit.state;
      expect(after.step, HashcatWizardStep.review);
      expect(after.phase, HashcatPhase.running);
      expect(after.job, before.job);
      expect(after.draftConfig, before.draftConfig);
      expect(after.useSsidDictionary, isTrue);
      expect(after.ssidCandidates, candidates);
      expect(timers.hasActive, isTrue);
      await cubit.close();
    });

    test(
      'reanchors the selection by hashPath when the order changes',
      () async {
        final history = FakeHashcatHistoryService()
          ..loadOutput = GetHandshakeHistorySuccess([
            buildHashcatRecord(
              id: 'h1',
              hashPath: '/hashes/1.hc22000',
              targetSsid: 'Uno',
            ),
            buildHashcatRecord(
              id: 'h2',
              hashPath: '/hashes/2.hc22000',
              targetSsid: 'Dos',
            ),
          ]);
        final cubit = _buildCubit(
          service: FakeHashcatService(),
          history: history,
          seed: null,
        );
        await cubit.load();
        cubit.selectHashSource(1);
        expect(cubit.state.selectedHash!.id, 'h2');

        history.loadOutput = GetHandshakeHistorySuccess([
          buildHashcatRecord(
            id: 'h0',
            hashPath: '/hashes/0.hc22000',
            targetSsid: 'Cero',
          ),
          buildHashcatRecord(
            id: 'h1',
            hashPath: '/hashes/1.hc22000',
            targetSsid: 'Uno',
          ),
          buildHashcatRecord(
            id: 'h2',
            hashPath: '/hashes/2.hc22000',
            targetSsid: 'Dos',
          ),
        ]);
        await cubit.refreshHashes();

        expect(cubit.state.selectedHashIndex, 2);
        expect(cubit.state.selectedHash!.id, 'h2');

        history.loadOutput = GetHandshakeHistorySuccess([
          buildHashcatRecord(
            id: 'h0',
            hashPath: '/hashes/0.hc22000',
            targetSsid: 'Cero',
          ),
          buildHashcatRecord(
            id: 'h1',
            hashPath: '/hashes/1.hc22000',
            targetSsid: 'Uno',
          ),
        ]);
        await cubit.refreshHashes();

        expect(cubit.state.selectedHashIndex, 1);
        expect(cubit.state.selectedHash!.id, 'h1');

        history.loadOutput = const GetHandshakeHistorySuccess([]);
        await cubit.refreshHashes();

        expect(cubit.state.selectedHashIndex, 0);
        expect(cubit.state.selectedHash, isNull);
        await cubit.close();
      },
    );

    test('keeps previous sources when the history fails', () async {
      final history = FakeHashcatHistoryService()
        ..loadOutput = GetHandshakeHistorySuccess([
          buildHashcatRecord(
            id: 'h1',
            hashPath: '/hashes/1.hc22000',
            targetSsid: 'Uno',
          ),
          buildHashcatRecord(
            id: 'h2',
            hashPath: '/hashes/2.hc22000',
            targetSsid: 'Dos',
          ),
        ]);
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);
      await cubit.load();
      final before = cubit.state.hashSources;

      const failure = CouldNotExecute('history_down');
      history.loadOutput = const GetHandshakeHistoryFailed(failure);
      service.jobsOutput = HashcatJobsSuccess([
        buildJob(id: 'job-1', hashPath: '/hashes/1.hc22000'),
      ]);

      await cubit.refreshHashes();

      expect(cubit.state.hashSources, before);
      expect(cubit.state.jobs.single.id, 'job-1');
      expect(cubit.state.error, same(failure));
      expect(cubit.state.jobsLoading, isFalse);
      await cubit.close();
    });

    test('keeps previous jobs and reports loading when jobs fail', () async {
      final service = _readyService()
        ..jobsOutput = HashcatJobsSuccess([buildJob(id: 'job-old')]);
      final cubit = _buildCubit(service: service);
      await cubit.load();
      expect(cubit.state.jobs.single.id, 'job-old');

      const failure = NotFound('jobs_down');
      service.jobsOutput = const HashcatJobsFailed(failure);
      service.gate = Completer<void>();

      final pending = cubit.refreshHashes();
      await pumpEventQueue();
      expect(cubit.state.jobsLoading, isTrue);
      expect(cubit.state.phase, HashcatPhase.idle);

      service.gate!.complete();
      await pending;

      expect(cubit.state.jobs.single.id, 'job-old');
      expect(cubit.state.jobsLoading, isFalse);
      expect(cubit.state.error, same(failure));
      await cubit.close();
    });

    test('retry after a hashes failure refreshes again', () async {
      final history = FakeHashcatHistoryService()
        ..loadOutput = const GetHandshakeHistoryFailed(
          CouldNotExecute('history_down'),
        );
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);

      await cubit.refreshHashes();

      expect(history.loadCalls, 1);
      expect(service.loadCalls, 1);
      expect(cubit.state.error, isA<CouldNotExecute>());

      history.loadOutput = const GetHandshakeHistorySuccess([]);
      service.jobsOutput = HashcatJobsSuccess([buildJob(id: 'job-retry')]);
      await cubit.retry();

      expect(history.loadCalls, 2);
      expect(service.loadCalls, 2);
      expect(cubit.state.error, isNull);
      expect(cubit.state.jobs.single.id, 'job-retry');
      await cubit.close();
    });

    test('exposes the seed captureAt on the launch source', () async {
      final capturedAt = DateTime.utc(2026, 2, 3, 4, 5);
      final seed = HashcatLaunchData(
        targetLabel: 'Casa',
        hashPath: '/hashes/casa.hc22000',
        hashCount: 2,
        networks: const [_casaNetwork],
        autoStopped: false,
        captureAt: capturedAt,
      );
      final cubit = _buildCubit(service: FakeHashcatService(), seed: seed);

      await cubit.refreshHashes();

      final source = cubit.state.hashSources.single;
      expect(source.id, 'launch');
      expect(source.captureAt, capturedAt);
      expect(source.channel, isNull);
      final capture = cubit.state.capturedHashes.single;
      expect(capture.captureAt, capturedAt);
      await cubit.close();
    });

    test('includes jobs whose hashPath has no source', () async {
      final service = _readyService()
        ..jobsOutput = HashcatJobsSuccess([
          buildJob(
            id: 'orphan',
            hashPath: '/hashes/orphan.hc22000',
            status: HashcatJobStatus.completed,
          ),
        ]);
      final cubit = _buildCubit(service: service);

      await cubit.refreshHashes();

      final orphan = cubit.state.capturedHashes.firstWhere(
        (capture) => capture.hashPath == '/hashes/orphan.hc22000',
      );
      expect(orphan.attempts.single.jobId, 'orphan');
      await cubit.close();
    });

    test('does nothing after closing', () async {
      final history = FakeHashcatHistoryService();
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);
      await cubit.close();

      await cubit.refreshHashes();

      expect(history.loadCalls, 0);
      expect(service.loadCalls, 0);
    });

    test('stops after closing while the history loads', () async {
      final history = FakeHashcatHistoryService()..gate = Completer<void>();
      final service = _readyService();
      final cubit = _buildCubit(service: service, history: history);

      final pending = cubit.refreshHashes();
      await pumpEventQueue();
      expect(history.loadCalls, 1);

      await cubit.close();
      history.gate!.complete();
      await pending;

      expect(service.loadCalls, 0);
    });

    test('stops after closing while the jobs load', () async {
      final service = _readyService()..gate = Completer<void>();
      final cubit = _buildCubit(service: service);

      final pending = cubit.refreshHashes();
      await pumpEventQueue();
      expect(service.loadCalls, 1);

      await cubit.close();
      service.gate!.complete();
      await pending;

      expect(cubit.state.jobsLoading, isTrue);
    });
  });

  group('refreshDevices', () {
    const gpu = HashcatDevice(
      backendName: 'OpenCL',
      deviceId: 2,
      type: HashcatDeviceType.gpu,
      name: 'GeForce GTX',
      vendor: 'NVIDIA',
      memoryMb: 4096,
    );

    test('keeps step, job, selected hash and device by backend + id', () async {
      final service = _readyService()
        ..jobsOutput = HashcatJobsSuccess([
          buildJob(id: 'history', status: HashcatJobStatus.completed),
        ])
        ..devicesOutput = const HashcatDevicesSuccess([defaultDevice, gpu]);
      final cubit = _buildCubit(service: service);
      await cubit.load();
      await cubit.refreshJobs();
      cubit.selectJob('history');
      cubit.selectDevice(1);
      cubit.goToStep(HashcatWizardStep.device);
      final phaseBefore = cubit.state.phase;
      final hashIdBefore = cubit.state.selectedHash!.id;

      service.devicesOutput = const HashcatDevicesSuccess([gpu, defaultDevice]);
      await cubit.refreshDevices();

      expect(cubit.state.step, HashcatWizardStep.device);
      expect(cubit.state.phase, phaseBefore);
      expect(cubit.state.job!.id, 'history');
      expect(cubit.state.selectedHash!.id, hashIdBefore);
      expect(cubit.state.selectedDevice, gpu);
      expect(cubit.state.selectedDeviceIndex, 0);
      expect(cubit.state.devices, [gpu, defaultDevice]);
      expect(cubit.state.devicesLoading, isFalse);
      expect(cubit.state.devicesError, isNull);
      await cubit.close();
    });

    test('falls back to index 0 when the selected device disappears', () async {
      final service = _readyService()
        ..devicesOutput = const HashcatDevicesSuccess([defaultDevice, gpu]);
      final cubit = _buildCubit(service: service);
      await cubit.load();
      cubit.selectDevice(1);
      expect(cubit.state.selectedDevice, gpu);

      service.devicesOutput = const HashcatDevicesSuccess([defaultDevice]);
      await cubit.refreshDevices();

      expect(cubit.state.selectedDeviceIndex, 0);
      expect(cubit.state.selectedDevice, defaultDevice);
      await cubit.close();
    });

    test(
      'reports loading without touching phase and recovers with retry',
      () async {
        final service = _readyService();
        final cubit = _buildCubit(service: service);
        await cubit.load();
        final phaseBefore = cubit.state.phase;
        final stepBefore = cubit.state.step;

        const failure = NotFound('devices_down');
        service
          ..devicesOutput = const HashcatDevicesFailed(failure)
          ..gate = Completer<void>();
        final pending = cubit.refreshDevices();
        await pumpEventQueue();

        expect(cubit.state.devicesLoading, isTrue);
        expect(cubit.state.devicesError, isNull);
        expect(cubit.state.phase, phaseBefore);
        expect(cubit.state.step, stepBefore);

        service.gate!.complete();
        await pending;

        expect(cubit.state.devicesLoading, isFalse);
        expect(cubit.state.devicesError, same(failure));
        expect(cubit.state.devices, [defaultDevice]);
        expect(cubit.state.phase, phaseBefore);

        service
          ..gate = null
          ..devicesOutput = const HashcatDevicesSuccess([gpu]);
        await cubit.retry();

        expect(service.detectCalls, 3);
        expect(cubit.state.devices, [gpu]);
        expect(cubit.state.devicesError, isNull);
        expect(cubit.state.devicesLoading, isFalse);
        await cubit.close();
      },
    );

    test('does nothing after closing', () async {
      final service = _readyService();
      final cubit = _buildCubit(service: service);
      await cubit.close();

      await cubit.refreshDevices();

      expect(service.detectCalls, 0);
    });
  });

  group('hashcat ticker', () {
    testWidgets('PeriodicHashcatTicker ticks and cancel is idempotent', (
      tester,
    ) async {
      var ticks = 0;
      final ticker = PeriodicHashcatTicker(
        const Duration(seconds: 1),
        () => ticks++,
      );

      await tester.pump(const Duration(seconds: 1));
      expect(ticks, 1);

      ticker.cancel();
      await tester.pump(const Duration(seconds: 2));
      expect(ticks, 1);

      ticker.cancel();
      expect(ticks, 1);
    });

    testWidgets('the cubit uses the periodic ticker by default', (
      tester,
    ) async {
      final service = _readyService()
        ..startOutput = HashcatStartSuccess(
          buildJob(status: HashcatJobStatus.running),
        );
      final cubit = HashcatCubit(service: service, seed: _seed);
      await cubit.load();
      await cubit.start();
      expect(cubit.state.phase, HashcatPhase.running);

      await tester.pump(const Duration(seconds: 2));
      expect(service.statusCalls, 1);

      await tester.pump();
      await cubit.close();
    });
  });
}
