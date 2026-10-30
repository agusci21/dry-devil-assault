import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';

const _device = HashcatDevice(
  backendName: 'OpenCL',
  deviceId: 1,
  type: HashcatDeviceType.cpu,
  name: 'AMD Ryzen',
  vendor: 'AMD',
);

HashcatRunConfig buildConfig() {
  return const HashcatRunConfig(
    hashPath: '/tmp/job-1/input.hc22000',
    hashMode: 22000,
    jobId: 'job-1',
    sessionName: 'job-1',
    targetLabel: 'Casa',
    ssid: 'Casa',
    profile: HashcatEffortProfile.balanced,
    wordlistPath: '/usr/share/wordlists/rockyou.txt',
    ruleIds: ['basic'],
    resolvedRulePaths: ['/tmp/job-1/rules/dd_basic.rule'],
    device: _device,
    workdir: '/tmp/job-1',
    restoreFilePath: '/tmp/job-1/job-1.restore',
    potfilePath: '/tmp/job-1/hashcat.potfile',
    outfilePath: '/tmp/job-1/cracked.txt',
  );
}

void main() {
  test('una configuración completa es válida', () {
    expect(buildConfig().validationErrors, isEmpty);
    expect(buildConfig().autoPauseEnabled, isFalse);
    expect(buildConfig().tempThresholdC, 80);
    expect(buildConfig().force, isFalse);
    expect(buildConfig().statusTimerSeconds, 2);
  });

  test('detecta rutas vacías', () {
    expect(buildConfig().copyWith(hashPath: '  ').validationErrors, [
      'hash_path_required',
    ]);
    expect(buildConfig().copyWith(wordlistPath: '').validationErrors, [
      'wordlist_required',
    ]);
    expect(buildConfig().copyWith(workdir: ' ').validationErrors, [
      'workdir_required',
    ]);
  });

  test('detecta dispositivo negativo', () {
    final config = buildConfig().copyWith(
      device: const HashcatDevice(
        backendName: 'OpenCL',
        deviceId: -1,
        type: HashcatDeviceType.gpu,
        name: 'GPU',
        vendor: '',
      ),
    );
    expect(config.validationErrors, ['device_invalid']);
  });

  test('detecta umbral de temperatura fuera de rango', () {
    expect(buildConfig().copyWith(tempThresholdC: 39).validationErrors, [
      'temperature_threshold_invalid',
    ]);
    expect(buildConfig().copyWith(tempThresholdC: 101).validationErrors, [
      'temperature_threshold_invalid',
    ]);
    expect(
      buildConfig().copyWith(tempThresholdC: 40).validationErrors,
      isEmpty,
    );
    expect(
      buildConfig().copyWith(tempThresholdC: 100).validationErrors,
      isEmpty,
    );
  });

  test('detecta reglas sin resolver', () {
    expect(
      buildConfig().copyWith(resolvedRulePaths: const []).validationErrors,
      ['rules_unresolved'],
    );
    expect(
      buildConfig()
          .copyWith(
            ruleIds: const ['basic', 'years'],
            resolvedRulePaths: const ['/rules/basic.rule'],
          )
          .validationErrors,
      ['rules_unresolved'],
    );
    expect(
      buildConfig()
          .copyWith(ruleIds: const [], resolvedRulePaths: const [])
          .validationErrors,
      isEmpty,
    );
  });

  test('detecta modo de hash inválido', () {
    expect(buildConfig().copyWith(hashMode: 0).validationErrors, [
      'hash_mode_invalid',
    ]);
    expect(buildConfig().copyWith(hashMode: -1).validationErrors, [
      'hash_mode_invalid',
    ]);
  });

  test('acumula errores en orden de presentación', () {
    final config = buildConfig().copyWith(
      hashPath: '',
      wordlistPath: '',
      workdir: '',
      tempThresholdC: 10,
      resolvedRulePaths: const [],
      hashMode: 0,
    );
    expect(config.validationErrors, [
      'hash_path_required',
      'wordlist_required',
      'workdir_required',
      'temperature_threshold_invalid',
      'rules_unresolved',
      'hash_mode_invalid',
    ]);
  });

  test('copyWith cambia todos los campos', () {
    final changed = buildConfig().copyWith(
      hashPath: '/tmp/2/input.hc22000',
      hashMode: 16800,
      jobId: 'job-2',
      sessionName: 'job-2',
      targetLabel: 'Oficina',
      ssid: 'Oficina',
      profile: HashcatEffortProfile.maximum,
      wordlistPath: '/tmp/2/candidates.txt',
      ruleIds: const ['combo'],
      resolvedRulePaths: const ['/rules/combo.rule'],
      device: const HashcatDevice(
        backendName: 'CUDA',
        deviceId: 2,
        type: HashcatDeviceType.gpu,
        name: 'RTX',
        vendor: 'NVIDIA',
      ),
      autoPauseEnabled: true,
      tempThresholdC: 80,
      force: true,
      workdir: '/tmp/2',
      restoreFilePath: '/tmp/2/job-2.restore',
      potfilePath: '/tmp/2/hashcat.potfile',
      outfilePath: '/tmp/2/cracked.txt',
      statusTimerSeconds: 5,
    );
    expect(changed.hashPath, '/tmp/2/input.hc22000');
    expect(changed.hashMode, 16800);
    expect(changed.jobId, 'job-2');
    expect(changed.sessionName, 'job-2');
    expect(changed.targetLabel, 'Oficina');
    expect(changed.ssid, 'Oficina');
    expect(changed.profile, HashcatEffortProfile.maximum);
    expect(changed.wordlistPath, '/tmp/2/candidates.txt');
    expect(changed.ruleIds, ['combo']);
    expect(changed.resolvedRulePaths, ['/rules/combo.rule']);
    expect(changed.device.deviceId, 2);
    expect(changed.autoPauseEnabled, isTrue);
    expect(changed.tempThresholdC, 80);
    expect(changed.force, isTrue);
    expect(changed.workdir, '/tmp/2');
    expect(changed.restoreFilePath, '/tmp/2/job-2.restore');
    expect(changed.potfilePath, '/tmp/2/hashcat.potfile');
    expect(changed.outfilePath, '/tmp/2/cracked.txt');
    expect(changed.statusTimerSeconds, 5);
  });

  test('copyWith conserva los campos no provistos y limpia ssid', () {
    final config = buildConfig();
    expect(config.copyWith(), config);
    expect(config.copyWith(ssid: null).ssid, isNull);
    expect(config.copyWith(force: true).ssid, 'Casa');
  });

  test('es value-equal', () {
    expect(buildConfig(), buildConfig());
    expect(buildConfig().hashCode, buildConfig().hashCode);
    expect(buildConfig().copyWith(hashMode: 1), isNot(buildConfig()));
  });
}
