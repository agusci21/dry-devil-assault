import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_state.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_hash_catalog.dart';
import 'package:dry_devil/modules/hashcat/domain/hashcat_thermal_policy.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_console_line.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_panel_view.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wizard_step.dart';

import '../../../hashcat_test_helpers.dart';

const HandshakeNetwork _network = HandshakeNetwork(
  bssid: 'AA:BB:CC:DD:EE:FF',
  ssid: 'Casa',
  eapolCount: 2,
  pmkidCount: 1,
);

const HashcatHashSource _source = HashcatHashSource(
  id: 'launch',
  label: 'Casa',
  subtitle: 'AA:BB:CC:DD:EE:FF · 3 hashes',
  hashPath: '/hashes/a.hc22000',
  hashCount: 3,
  ssid: 'Casa',
  networks: [_network],
);

const HashcatHashSource _missing = HashcatHashSource(
  id: 'handshake-2',
  label: 'Vecina',
  subtitle: '10 hashes',
  hashPath: null,
  hashCount: 10,
  ssid: 'Vecina',
  networks: [],
);

const HashcatWordlist _wordlist = HashcatWordlist(
  name: 'rockyou.txt',
  path: '/words/rockyou.txt',
  source: HashcatWordlistSource.system,
);

const HashcatWordlist _secondWordlist = HashcatWordlist(
  name: 'top.txt',
  path: '/words/top.txt',
  source: HashcatWordlistSource.system,
);

HashcatState _ready() {
  return const HashcatState.initial().copyWith(
    hashSources: const [_source, _missing],
    devices: const [defaultDevice],
    wordlists: const [_wordlist, _secondWordlist],
    ssidCandidates: const ['Casa', 'Casa1'],
  );
}

List<String> _rulePaths(HashcatState state) {
  final arguments = state.previewCommand!.arguments;
  final paths = <String>[];
  for (var index = 0; index < arguments.length - 1; index++) {
    if (arguments[index] == '-r') paths.add(arguments[index + 1]);
  }
  return paths;
}

void main() {
  test('initial state exposes defaults and no selection', () {
    const state = HashcatState.initial();

    expect(state.step, HashcatWizardStep.hashSource);
    expect(state.view, HashcatPanelView.wizard);
    expect(state.phase, HashcatPhase.idle);
    expect(state.profile, HashcatEffortProfile.balanced);
    expect(state.selectedRuleIds, HashcatEffortProfile.balanced.ruleIds);
    expect(state.rulesCustomized, isFalse);
    expect(state.tempThresholdC, 80);
    expect(state.autoPauseEnabled, isFalse);
    expect(state.force, isFalse);
    expect(state.hashModeOverride, isNull);
    expect(state.hashSources, isEmpty);
    expect(state.selectedHash, isNull);
    expect(state.selectedDevice, isNull);
    expect(state.selectedWordlist, isNull);
    expect(state.hasDevice, isFalse);
    expect(state.job, isNull);
    expect(state.jobs, isEmpty);
    expect(state.consoleLines, isEmpty);
    expect(state.consoleTruncated, isFalse);
    expect(state.nextLine, 0);
    expect(state.temperatureC, isNull);
    expect(state.maxTemperatureC, 0);
    expect(state.thermalLevel, HashcatThermalLevel.normal);
    expect(state.pausedByThermal, isFalse);
    expect(state.thermalWarningShown, isFalse);
    expect(state.error, isNull);
    expect(state.notice, isNull);
    expect(state.busy, isFalse);
    expect(state.isRunning, isFalse);
    expect(state.isTerminal, isFalse);
    expect(state.progressFraction, 0);
    expect(state.draftConfig, isNull);
    expect(state.previewCommand, isNull);
    expect(state.canStart, isFalse);
    expect(state.startBlockers, [
      'Seleccioná una captura con hashes.',
      'Seleccioná un diccionario.',
      'Seleccioná un dispositivo.',
    ]);
    expect(state, const HashcatState.initial());
    expect(state.hashCode, const HashcatState.initial().hashCode);
  });

  test('copyWith updates every field and clears nullable ones', () {
    final job = buildJob(status: HashcatJobStatus.running);
    final state = const HashcatState.initial().copyWith(
      view: HashcatPanelView.jobs,
      step: HashcatWizardStep.review,
      phase: HashcatPhase.running,
      hashSources: const [_source],
      selectedHashIndex: 0,
      devices: const [defaultDevice],
      devicesLoading: true,
      devicesError: const NotFound('no_devices'),
      selectedDeviceIndex: 0,
      wordlists: const [_wordlist],
      wordlistsLoading: true,
      wordlistsError: const CouldNotExecute('no_wordlists'),
      selectedWordlistIndex: 0,
      ssidCandidates: const ['Casa'],
      useSsidDictionary: true,
      selectedRuleIds: const ['years'],
      profile: HashcatEffortProfile.maximum,
      rulesCustomized: true,
      hashModeOverride: 1000,
      autoPauseEnabled: true,
      tempThresholdC: 70,
      force: true,
      job: job,
      jobs: [job],
      jobsLoading: true,
      progressDone: 5,
      progressTotal: 10,
      speedHps: 1200.5,
      etaSeconds: 30,
      recoveredHashes: 2,
      totalHashes: 4,
      findings: const [HashcatFinding(hash: 'h', password: 'p')],
      temperatureC: 72.5,
      maxTemperatureC: 74,
      thermalLevel: HashcatThermalLevel.warning,
      pausedByThermal: true,
      thermalWarningShown: true,
      consoleLines: const [HashcatConsoleLine(text: 'hola', isError: false)],
      consoleTruncated: true,
      nextLine: 9,
      error: const GenericError(),
      notice: 'aviso',
      busy: true,
    );

    expect(state.step, HashcatWizardStep.review);
    expect(state.view, HashcatPanelView.jobs);
    expect(state.phase, HashcatPhase.running);
    expect(state.hashSources.single, _source);
    expect(state.devicesError, const NotFound('no_devices'));
    expect(state.wordlistsError, const CouldNotExecute('no_wordlists'));
    expect(state.selectedWordlistIndex, 0);
    expect(state.ssidCandidates, ['Casa']);
    expect(state.useSsidDictionary, isTrue);
    expect(state.selectedRuleIds, ['years']);
    expect(state.profile, HashcatEffortProfile.maximum);
    expect(state.rulesCustomized, isTrue);
    expect(state.hashModeOverride, 1000);
    expect(state.autoPauseEnabled, isTrue);
    expect(state.tempThresholdC, 70);
    expect(state.force, isTrue);
    expect(state.job, job);
    expect(state.jobs, [job]);
    expect(state.jobsLoading, isTrue);
    expect(state.progressDone, 5);
    expect(state.progressTotal, 10);
    expect(state.speedHps, 1200.5);
    expect(state.etaSeconds, 30);
    expect(state.recoveredHashes, 2);
    expect(state.totalHashes, 4);
    expect(state.findings.single.password, 'p');
    expect(state.temperatureC, 72.5);
    expect(state.maxTemperatureC, 74);
    expect(state.thermalLevel, HashcatThermalLevel.warning);
    expect(state.pausedByThermal, isTrue);
    expect(state.thermalWarningShown, isTrue);
    expect(state.consoleLines.single.text, 'hola');
    expect(state.consoleTruncated, isTrue);
    expect(state.nextLine, 9);
    expect(state.error, const GenericError());
    expect(state.notice, 'aviso');
    expect(state.busy, isTrue);

    final cleared = state.copyWith(
      devicesError: null,
      wordlistsError: null,
      hashModeOverride: null,
      job: null,
      speedHps: null,
      etaSeconds: null,
      temperatureC: null,
      error: null,
      notice: null,
    );
    expect(cleared.devicesError, isNull);
    expect(cleared.wordlistsError, isNull);
    expect(cleared.hashModeOverride, isNull);
    expect(cleared.job, isNull);
    expect(cleared.speedHps, isNull);
    expect(cleared.etaSeconds, isNull);
    expect(cleared.temperatureC, isNull);
    expect(cleared.error, isNull);
    expect(cleared.notice, isNull);
    expect(cleared.tempThresholdC, 70);
  });

  test('selected getters clamp out-of-range indexes', () {
    final state = _ready().copyWith(
      selectedHashIndex: 9,
      selectedDeviceIndex: -3,
      selectedWordlistIndex: 7,
    );

    expect(state.selectedHash, _missing);
    expect(state.selectedDevice, defaultDevice);
    expect(state.selectedWordlist, _secondWordlist);
    expect(state.hasDevice, isTrue);
  });

  test('available hash sources differ from missing captures', () {
    expect(_source.isAvailable, isTrue);
    expect(_missing.isAvailable, isFalse);
    expect(
      const HashcatHashSource(
        id: 'x',
        label: 'x',
        subtitle: 'x',
        hashPath: '   ',
        hashCount: 0,
        ssid: null,
        networks: [],
      ).isAvailable,
      isFalse,
    );
  });

  test('startBlockers report each missing requirement in order', () {
    final noDictionary = _ready().copyWith(wordlists: const []);
    expect(noDictionary.startBlockers, ['Seleccioná un diccionario.']);

    final noDevice = _ready().copyWith(devices: const []);
    expect(noDevice.startBlockers, ['Seleccioná un dispositivo.']);

    final ssidWithoutCandidates = _ready().copyWith(
      useSsidDictionary: true,
      ssidCandidates: const [],
    );
    expect(ssidWithoutCandidates.startBlockers, [
      'No hay candidatos para el diccionario SSID.',
    ]);

    final invalid = _ready().copyWith(tempThresholdC: 10);
    expect(invalid.startBlockers, [
      'La configuración tiene valores inválidos.',
    ]);

    final missingCapture = _ready().copyWith(
      selectedHashIndex: 1,
      wordlists: const [],
      devices: const [],
    );
    expect(missingCapture.startBlockers, [
      'Seleccioná una captura con hashes.',
      'Seleccioná un diccionario.',
      'Seleccioná un dispositivo.',
    ]);
  });

  test('canStart requires blockers, no busy and not running', () {
    expect(_ready().canStart, isTrue);
    expect(_ready().copyWith(busy: true).canStart, isFalse);
    expect(_ready().copyWith(phase: HashcatPhase.running).canStart, isFalse);
    expect(_ready().copyWith(phase: HashcatPhase.paused).canStart, isTrue);
    expect(_ready().copyWith(phase: HashcatPhase.failed).canStart, isTrue);
  });

  test('draftConfig and previewCommand use placeholder paths', () {
    final state = _ready();
    final draft = state.draftConfig;

    expect(draft, isNotNull);
    expect(draft!.hashPath, '/hashes/a.hc22000');
    expect(draft.hashMode, 22000);
    expect(draft.jobId, '');
    expect(draft.sessionName, '');
    expect(draft.targetLabel, 'Casa');
    expect(draft.ssid, 'Casa');
    expect(draft.wordlistPath, '/words/rockyou.txt');
    expect(draft.ruleIds, HashcatEffortProfile.balanced.ruleIds);
    expect(draft.resolvedRulePaths, isEmpty);
    expect(draft.workdir, '');
    expect(draft.restoreFilePath, '');
    expect(draft.potfilePath, '');
    expect(draft.outfilePath, '');
    expect(draft.device, defaultDevice);
    expect(draft.statusTimerSeconds, 2);

    final preview = state.previewCommand;
    expect(preview, isNotNull);
    expect(preview!.executable, 'hashcat');
    expect(preview.arguments, containsAllInOrder(['-m', '22000']));
    expect(preview.arguments, contains('/hashes/a.hc22000'));
    expect(preview.arguments, contains('/words/rockyou.txt'));
    expect(_rulePaths(state), ['<resources>/rules/dd_basic.rule']);

    final overridden = state.copyWith(hashModeOverride: 1000);
    expect(overridden.draftConfig!.hashMode, 1000);

    final ssidDraft = state.copyWith(useSsidDictionary: true);
    expect(
      ssidDraft.draftConfig!.wordlistPath,
      HashcatState.ssidWordlistDraftPath,
    );

    expect(state.copyWith(devices: const []).draftConfig, isNull);
    expect(state.copyWith(wordlists: const []).draftConfig, isNull);
    expect(state.copyWith(selectedHashIndex: 1).draftConfig, isNull);
  });

  test('previewCommand shows -r only with rules and keeps their order', () {
    final noRules = _ready().copyWith(selectedRuleIds: const []);
    expect(noRules.previewRulePaths, isEmpty);
    expect(_rulePaths(noRules), isEmpty);
    expect(noRules.previewCommand!.arguments, isNot(contains('-r')));

    final twoRules = _ready().copyWith(
      selectedRuleIds: const ['years', 'basic', 'combo'],
    );
    expect(twoRules.previewRulePaths, [
      '<resources>/rules/dd_years.rule',
      '<resources>/rules/dd_basic.rule',
      '<resources>/rules/dd_combo.rule',
    ]);
    expect(_rulePaths(twoRules), twoRules.previewRulePaths);
    expect(
      twoRules.previewCommand!.arguments,
      containsAllInOrder(['-r', '<resources>/rules/dd_years.rule']),
    );

    final unknown = _ready().copyWith(selectedRuleIds: const ['nope', 'basic']);
    expect(unknown.previewRulePaths, ['<resources>/rules/dd_basic.rule']);
  });

  test('previewCommand still builds with an invalid temperature', () {
    final invalid = _ready().copyWith(tempThresholdC: 10);

    expect(
      invalid.draftConfig!.validationErrors,
      contains('temperature_threshold_invalid'),
    );
    expect(invalid.startBlockers, [
      'La configuración tiene valores inválidos.',
    ]);
    expect(invalid.previewCommand, isNotNull);
    expect(
      invalid.previewCommand!.arguments,
      isNot(contains('--hwmon-temp-abort=10')),
    );
  });

  test('progressFraction uses the live counters and falls back to the job', () {
    expect(
      _ready().copyWith(progressDone: 5, progressTotal: 4).progressFraction,
      1,
    );
    expect(
      _ready().copyWith(progressDone: 0, progressTotal: 0).progressFraction,
      0,
    );

    final job = buildJob(
      status: HashcatJobStatus.paused,
      progressDone: 3,
      progressTotal: 4,
    );
    expect(_ready().copyWith(job: job).progressFraction, 0.75);
  });

  test('running and terminal phases are derived from the phase', () {
    expect(_ready().copyWith(phase: HashcatPhase.starting).isRunning, isTrue);
    expect(_ready().copyWith(phase: HashcatPhase.running).isRunning, isTrue);
    expect(_ready().copyWith(phase: HashcatPhase.paused).isRunning, isFalse);
    expect(_ready().copyWith(phase: HashcatPhase.finished).isTerminal, isTrue);
    expect(_ready().copyWith(phase: HashcatPhase.failed).isTerminal, isTrue);
    expect(_ready().copyWith(phase: HashcatPhase.idle).isTerminal, isFalse);
  });

  test('hashCatalog and capturedHashes derive from sources and jobs', () {
    const empty = HashcatState.initial();
    expect(empty.hashCatalog.isEmpty, isTrue);
    expect(empty.capturedHashes, isEmpty);

    final matched = _ready().copyWith(
      jobs: [
        buildJob(
          hashPath: '/hashes/a.hc22000',
          status: HashcatJobStatus.completed,
        ),
      ],
    );
    expect(matched.capturedHashes, hasLength(1));
    expect(matched.capturedHashes.single.hashPath, '/hashes/a.hc22000');
    expect(matched.capturedHashes.single.attempts, hasLength(1));
    expect(matched.hashCatalog.totalAttempts, 1);
    expect(matched.hashCatalog.totalHashes, 3);

    final orphan = _ready().copyWith(
      jobs: [buildJob(id: 'orphan', hashPath: '/hashes/orphan.hc22000')],
    );
    expect(
      orphan.capturedHashes.map((capture) => capture.hashPath),
      contains('/hashes/orphan.hc22000'),
    );
  });

  test('hashCatalog prefers the live job over its persisted copy', () {
    final persisted = buildJob(id: 'job-1', status: HashcatJobStatus.paused);
    final live = buildJob(
      id: 'job-1',
      status: HashcatJobStatus.completed,
      findings: const [HashcatFinding(hash: 'h', password: 'p')],
    );
    final state = _ready().copyWith(jobs: [persisted], job: live);

    final capture = state.capturedHashes.single;
    expect(capture.attempts, hasLength(1));
    expect(capture.attempts.single.jobId, 'job-1');
    expect(capture.attempts.single.findings.single.password, 'p');
    expect(capture.attempts.single.outcome, HashcatAttemptOutcome.cracked);
    expect(capture.status, HashcatCaptureStatus.cracked);
    expect(capture.findings.single.password, 'p');
    expect(state.hashCatalog.totalAttempts, 1);
  });

  test('hashCatalog includes a live job that is not in jobs', () {
    final live = buildJob(id: 'live', hashPath: '/hashes/live.hc22000');
    final state = _ready().copyWith(job: live);

    final liveAttempts = state.capturedHashes
        .expand((capture) => capture.attempts)
        .where((attempt) => attempt.jobId == 'live');
    expect(liveAttempts, hasLength(1));
    expect(
      state.capturedHashes.map((capture) => capture.hashPath),
      contains('/hashes/live.hc22000'),
    );
    expect(state.hashCatalog.totalAttempts, 1);
  });

  test('hashCatalog uses the persisted jobs when there is no live job', () {
    final state = _ready().copyWith(
      jobs: [
        buildJob(id: 'job-1'),
        buildJob(id: 'job-2'),
      ],
    );

    expect(state.job, isNull);
    expect(state.capturedHashes.single.attempts, hasLength(2));
    expect(state.hashCatalog.totalAttempts, 2);
  });

  test('hashCatalog.totalAttempts does not count duplicated live jobs', () {
    final state = _ready().copyWith(
      jobs: [
        buildJob(id: 'job-1'),
        buildJob(id: 'job-2'),
        buildJob(id: 'job-3', hashPath: '/hashes/b.hc22000'),
      ],
      job: buildJob(id: 'job-2', status: HashcatJobStatus.running),
    );

    final catalog = state.hashCatalog;
    final ids = [
      for (final capture in catalog.captures)
        for (final attempt in capture.attempts) attempt.jobId,
    ];
    expect(ids, hasLength(3));
    expect(ids.toSet(), hasLength(3));
    expect(catalog.totalAttempts, 3);
  });

  group('panel chrome labels', () {
    test('copyWith keeps the view when omitted and accepts a new one', () {
      final untouched = const HashcatState.initial().copyWith(
        step: HashcatWizardStep.review,
      );
      expect(untouched.view, HashcatPanelView.wizard);

      final changed = const HashcatState.initial().copyWith(
        view: HashcatPanelView.hashes,
      );
      expect(changed.view, HashcatPanelView.hashes);
      expect(changed.step, HashcatWizardStep.hashSource);
    });

    test('phaseLabel maps every phase', () {
      const initial = HashcatState.initial();
      expect(initial.phaseLabel, 'En espera');
      expect(
        initial.copyWith(phase: HashcatPhase.loading).phaseLabel,
        'Cargando',
      );
      expect(
        initial.copyWith(phase: HashcatPhase.starting).phaseLabel,
        'Iniciando',
      );
      expect(
        initial.copyWith(phase: HashcatPhase.running).phaseLabel,
        'Ejecutando',
      );
      expect(
        initial.copyWith(phase: HashcatPhase.paused).phaseLabel,
        'Pausado',
      );
      expect(initial.copyWith(phase: HashcatPhase.failed).phaseLabel, 'Falló');
    });

    test('phaseLabel for a finished phase follows the job status', () {
      String labelFor(HashcatJobStatus? status) {
        final job = status == null ? null : buildJob(status: status);
        return const HashcatState.initial()
            .copyWith(phase: HashcatPhase.finished, job: job)
            .phaseLabel;
      }

      expect(labelFor(null), 'Completado');
      expect(labelFor(HashcatJobStatus.completed), 'Completado');
      expect(labelFor(HashcatJobStatus.exhausted), 'Agotado');
      expect(labelFor(HashcatJobStatus.stopped), 'Detenido');
      expect(labelFor(HashcatJobStatus.failed), 'Falló');
      expect(labelFor(HashcatJobStatus.paused), 'Pausado');
      expect(labelFor(HashcatJobStatus.pausedThermal), 'Pausado');
      expect(labelFor(HashcatJobStatus.queued), 'En cola');
      expect(labelFor(HashcatJobStatus.running), 'Ejecutando');
    });

    test('targetLabel prefers SSID, then label, then the module name', () {
      expect(_ready().targetLabel, 'Casa');
      expect(const HashcatState.initial().targetLabel, 'Hashcat');

      final withoutSsid = _ready().copyWith(
        hashSources: const [
          HashcatHashSource(
            id: 'handshake-3',
            label: 'Vecina',
            subtitle: '4 hashes',
            hashPath: '/hashes/v.hc22000',
            hashCount: 4,
            ssid: null,
            networks: [],
          ),
        ],
      );
      expect(withoutSsid.targetLabel, 'Vecina');
    });

    test('hashesLabel reports the capture hash count', () {
      expect(_ready().hashesLabel, '3 hashes');
      expect(const HashcatState.initial().hashesLabel, '');
    });

    test('temperatureLabel rounds and hides a missing reading', () {
      expect(const HashcatState.initial().temperatureLabel, isNull);
      expect(
        const HashcatState.initial()
            .copyWith(temperatureC: 72.5)
            .temperatureLabel,
        '73 °C',
      );
      expect(
        const HashcatState.initial()
            .copyWith(temperatureC: 72.4)
            .temperatureLabel,
        '72 °C',
      );
    });

    test('activeProgressLabel only shows a percentage with a job', () {
      expect(const HashcatState.initial().activeProgressLabel, '');

      final job = buildJob(status: HashcatJobStatus.running);
      expect(
        const HashcatState.initial()
            .copyWith(job: job, progressDone: 1, progressTotal: 4)
            .activeProgressLabel,
        '25%',
      );
      expect(
        const HashcatState.initial()
            .copyWith(job: job, progressDone: 1, progressTotal: 4)
            .copyWith(phase: HashcatPhase.failed)
            .activeProgressLabel,
        '25%',
      );
      expect(
        const HashcatState.initial().copyWith(job: job).activeProgressLabel,
        '',
      );
    });
  });
}
