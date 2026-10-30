import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

final _createdAt = DateTime.utc(2026, 1, 1, 10);
final _updatedAt = DateTime.utc(2026, 1, 1, 11);
final _startedAt = DateTime.utc(2026, 1, 1, 10, 5);

HashcatJob buildJob({
  HashcatJobStatus status = HashcatJobStatus.running,
  int progressDone = 50,
  int progressTotal = 100,
  String? ssid = 'Casa',
  double? maxTemperatureC = 70.5,
  int? exitCode = 0,
  String? error,
  DateTime? finishedAt,
  List<HashcatFinding> findings = const [
    HashcatFinding(hash: 'abc', password: 'secreto:123'),
  ],
}) {
  return HashcatJob(
    id: 'job-1',
    createdAt: _createdAt,
    updatedAt: _updatedAt,
    targetLabel: 'Casa',
    ssid: ssid,
    hashPath: '/tmp/job-1/input.hc22000',
    hashMode: 22000,
    profileId: 'balanced',
    wordlistPath: '/usr/share/wordlists/rockyou.txt',
    wordlistSource: HashcatWordlistSource.system,
    ruleIds: const ['basic'],
    deviceId: 1,
    deviceName: 'AMD Ryzen',
    deviceType: HashcatDeviceType.cpu,
    autoPauseEnabled: true,
    tempThresholdC: 80,
    status: status,
    progressDone: progressDone,
    progressTotal: progressTotal,
    recoveredHashes: 1,
    totalHashes: 2,
    maxTemperatureC: maxTemperatureC,
    sessionName: 'job-1',
    restoreFilePath: '/tmp/job-1/job-1.restore',
    potfilePath: '/tmp/job-1/hashcat.potfile',
    outfilePath: '/tmp/job-1/cracked.txt',
    exitCode: exitCode,
    error: error,
    startedAt: _startedAt,
    finishedAt: finishedAt,
    findings: findings,
  );
}

void main() {
  group('HashcatFinding', () {
    test('maskedPassword deja dos caracteres visibles en cada extremo', () {
      const finding = HashcatFinding(hash: 'abc', password: 'secreto123');
      expect(finding.maskedPassword, 'se••••••23');
      expect(finding.maskedPassword.length, finding.password.length);
    });

    test('maskedPassword con contraseñas cortas o vacías', () {
      expect(const HashcatFinding(hash: 'h', password: '').maskedPassword, '');
      expect(
        const HashcatFinding(hash: 'h', password: 'ab').maskedPassword,
        '••',
      );
      expect(
        const HashcatFinding(hash: 'h', password: 'abcd').maskedPassword,
        '••••',
      );
      expect(
        const HashcatFinding(hash: 'h', password: 'abcde').maskedPassword,
        'ab•de',
      );
    });

    test('toMap/fromMap hace round-trip y tolera la contraseña vacía', () {
      const finding = HashcatFinding(hash: 'hash', password: 'pa:ss');
      expect(HashcatFinding.fromMap(finding.toMap()), finding);

      final noPassword = HashcatFinding.fromMap({'hash': 'hash'});
      expect(noPassword!.password, '');
    });

    test('fromMap devuelve null sin hash', () {
      expect(HashcatFinding.fromMap(null), isNull);
      expect(HashcatFinding.fromMap('x'), isNull);
      expect(HashcatFinding.fromMap({'password': 'x'}), isNull);
    });

    test('es value-equal', () {
      expect(
        const HashcatFinding(hash: 'h', password: 'p'),
        const HashcatFinding(hash: 'h', password: 'p'),
      );
      expect(
        const HashcatFinding(hash: 'h', password: 'p'),
        isNot(const HashcatFinding(hash: 'h', password: 'q')),
      );
    });
  });

  group('HashcatJob', () {
    test('progressFraction acota y evita división por cero', () {
      expect(buildJob(progressTotal: 0).progressFraction, 0);
      expect(buildJob(progressTotal: -1).progressFraction, 0);
      expect(buildJob(progressDone: 50).progressFraction, 0.5);
      expect(buildJob(progressDone: 150).progressFraction, 1);
      expect(buildJob(progressDone: -10).progressFraction, 0);
    });

    test('isResumable solo para estados pausados o detenidos', () {
      const resumable = {
        HashcatJobStatus.paused,
        HashcatJobStatus.pausedThermal,
        HashcatJobStatus.stopped,
      };
      for (final status in HashcatJobStatus.values) {
        expect(
          buildJob(status: status).isResumable,
          resumable.contains(status),
          reason: status.name,
        );
      }
    });

    test('toMap/fromMap hace round-trip completo', () {
      final job = buildJob();
      final map = job.toMap();
      expect(map['schemaVersion'], HashcatJob.schemaVersion);
      expect(map['status'], 'running');
      expect(map['wordlistSource'], 'system');
      expect(map['deviceType'], 'cpu');
      expect((map['findings']! as List).length, 1);

      final copy = HashcatJob.fromMap(map);
      expect(copy, job);
      expect(copy!.createdAt, _createdAt);
      expect(copy.findings.single.password, 'secreto:123');
      expect(copy.ssid, 'Casa');
      expect(copy.maxTemperatureC, 70.5);
    });

    test('toMap/fromMap conserva el origen incluido', () {
      final job = buildJob().copyWith(
        wordlistSource: HashcatWordlistSource.bundled,
      );
      final map = job.toMap();
      expect(map['wordlistSource'], 'bundled');

      final copy = HashcatJob.fromMap(map);
      expect(copy!.wordlistSource, HashcatWordlistSource.bundled);
      expect(copy, job);
    });

    test('fromMap tolera tipos y aplica valores por defecto', () {
      final copy = HashcatJob.fromMap({
        'id': 'x',
        'hashPath': '/h',
        'hashMode': '22000',
        'progressDone': 12.9,
        'autoPauseEnabled': 'true',
        'maxTemperatureC': '68.5',
        'ruleIds': ['basic', null, ''],
        'findings': [
          {'hash': 'abc', 'password': 'pw'},
          'basura',
        ],
      });
      expect(copy, isNotNull);
      expect(
        copy!.createdAt,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
      expect(copy.updatedAt, copy.createdAt);
      expect(copy.targetLabel, '');
      expect(copy.hashMode, 22000);
      expect(copy.profileId, 'balanced');
      expect(copy.wordlistSource, HashcatWordlistSource.system);
      expect(copy.ruleIds, ['basic']);
      expect(copy.deviceId, 0);
      expect(copy.deviceType, HashcatDeviceType.other);
      expect(copy.autoPauseEnabled, isTrue);
      expect(copy.tempThresholdC, 80);
      expect(copy.status, HashcatJobStatus.queued);
      expect(copy.progressDone, 12);
      expect(copy.maxTemperatureC, 68.5);
      expect(copy.findings.single.hash, 'abc');
      expect(copy.exitCode, isNull);
      expect(copy.error, isNull);
      expect(copy.startedAt, isNull);
      expect(copy.finishedAt, isNull);
    });

    test('fromMap interpreta booleanos y dobles alternativos', () {
      final boolFalse = HashcatJob.fromMap({
        'id': 'x',
        'hashPath': '/h',
        'autoPauseEnabled': 'false',
        'maxTemperatureC': 70,
      });
      expect(boolFalse!.autoPauseEnabled, isFalse);
      expect(boolFalse.maxTemperatureC, 70.0);

      final boolTrue = HashcatJob.fromMap({
        'id': 'x',
        'hashPath': '/h',
        'autoPauseEnabled': true,
        'maxTemperatureC': 70.5,
      });
      expect(boolTrue!.autoPauseEnabled, isTrue);
      expect(boolTrue.maxTemperatureC, 70.5);

      final invalid = HashcatJob.fromMap({
        'id': 'x',
        'hashPath': '/h',
        'autoPauseEnabled': 'quizá',
        'maxTemperatureC': 'caliente',
        'startedAt': 'no-es-fecha',
        'exitCode': 'siete',
      });
      expect(invalid!.autoPauseEnabled, isFalse);
      expect(invalid.maxTemperatureC, isNull);
      expect(invalid.startedAt, isNull);
      expect(invalid.exitCode, isNull);
    });

    test('fromMap acepta campos opcionales ausentes y listas no-lista', () {
      final copy = HashcatJob.fromMap({
        'id': 'x',
        'hashPath': '/h',
        'findings': 'x',
        'ruleIds': 3,
      });
      expect(copy!.findings, isEmpty);
      expect(copy.ruleIds, isEmpty);
      expect(copy.sessionName, '');
      expect(copy.restoreFilePath, '');
      expect(copy.potfilePath, '');
      expect(copy.outfilePath, '');
      expect(copy.ssid, isNull);
    });

    test('fromMap descarta documentos inválidos', () {
      expect(HashcatJob.fromMap(null), isNull);
      expect(HashcatJob.fromMap('x'), isNull);
      expect(HashcatJob.fromMap({}), isNull);
      expect(HashcatJob.fromMap({'id': 'x'}), isNull);
      expect(HashcatJob.fromMap({'hashPath': '/h'}), isNull);
      expect(HashcatJob.fromMap({'id': '', 'hashPath': '/h'}), isNull);
      expect(
        HashcatJob.fromMap({'id': 'x', 'hashPath': '/h', 'schemaVersion': 2}),
        isNull,
      );
      expect(
        HashcatJob.fromMap({'id': 'x', 'hashPath': '/h', 'schemaVersion': '2'}),
        isNull,
      );
    });

    test('copyWith cambia todos los campos', () {
      final job = buildJob();
      final finishedAt = DateTime.utc(2026, 2, 1);
      final changed = job.copyWith(
        id: 'job-2',
        createdAt: DateTime.utc(2026, 1, 2),
        updatedAt: DateTime.utc(2026, 1, 3),
        targetLabel: 'Oficina',
        ssid: 'Oficina',
        hashPath: '/tmp/job-2/input.hc22000',
        hashMode: 16800,
        profileId: 'light',
        wordlistPath: '/tmp/words.txt',
        wordlistSource: HashcatWordlistSource.ssid,
        ruleIds: const ['combo'],
        deviceId: 2,
        deviceName: 'GPU',
        deviceType: HashcatDeviceType.gpu,
        autoPauseEnabled: false,
        tempThresholdC: 80,
        status: HashcatJobStatus.completed,
        progressDone: 100,
        progressTotal: 100,
        recoveredHashes: 2,
        totalHashes: 2,
        maxTemperatureC: 81.5,
        sessionName: 'job-2',
        restoreFilePath: '/tmp/job-2/job-2.restore',
        potfilePath: '/tmp/job-2/hashcat.potfile',
        outfilePath: '/tmp/job-2/cracked.txt',
        exitCode: 1,
        error: 'boom',
        startedAt: _startedAt,
        finishedAt: finishedAt,
        findings: const [],
      );
      expect(changed.id, 'job-2');
      expect(changed.ssid, 'Oficina');
      expect(changed.hashMode, 16800);
      expect(changed.profileId, 'light');
      expect(changed.wordlistSource, HashcatWordlistSource.ssid);
      expect(changed.ruleIds, ['combo']);
      expect(changed.deviceId, 2);
      expect(changed.deviceType, HashcatDeviceType.gpu);
      expect(changed.autoPauseEnabled, isFalse);
      expect(changed.tempThresholdC, 80);
      expect(changed.status, HashcatJobStatus.completed);
      expect(changed.progressDone, 100);
      expect(changed.recoveredHashes, 2);
      expect(changed.totalHashes, 2);
      expect(changed.maxTemperatureC, 81.5);
      expect(changed.sessionName, 'job-2');
      expect(changed.restoreFilePath, '/tmp/job-2/job-2.restore');
      expect(changed.potfilePath, '/tmp/job-2/hashcat.potfile');
      expect(changed.outfilePath, '/tmp/job-2/cracked.txt');
      expect(changed.exitCode, 1);
      expect(changed.error, 'boom');
      expect(changed.finishedAt, finishedAt);
      expect(changed.findings, isEmpty);
    });

    test('copyWith conserva los campos no provistos', () {
      final job = buildJob();
      expect(job.copyWith(), job);
      expect(job.copyWith(status: HashcatJobStatus.paused).ssid, 'Casa');
    });

    test('copyWith permite limpiar campos anulables', () {
      final job = buildJob();
      final cleared = job.copyWith(
        ssid: null,
        maxTemperatureC: null,
        exitCode: null,
        error: null,
        startedAt: null,
        finishedAt: null,
      );
      expect(cleared.ssid, isNull);
      expect(cleared.maxTemperatureC, isNull);
      expect(cleared.exitCode, isNull);
      expect(cleared.error, isNull);
      expect(cleared.startedAt, isNull);
      expect(cleared.finishedAt, isNull);
    });

    test('es value-equal', () {
      expect(buildJob(), buildJob());
      expect(buildJob().hashCode, buildJob().hashCode);
      expect(buildJob(status: HashcatJobStatus.paused), isNot(buildJob()));
    });
  });
}
