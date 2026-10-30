import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/hashcat/hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';

void main() {
  test('job paths compare by value', () {
    const paths = HashcatJobPaths(
      jobId: 'job',
      directoryPath: '/tmp/job',
      restoreFilePath: '/tmp/job/restore',
      potfilePath: '/tmp/job/hashcat.potfile',
      outfilePath: '/tmp/job/found.txt',
      ssidWordlistPath: '/tmp/job/ssid_candidates.txt',
      logPath: '/tmp/job/hashcat.log',
    );
    expect(
      paths,
      const HashcatJobPaths(
        jobId: 'job',
        directoryPath: '/tmp/job',
        restoreFilePath: '/tmp/job/restore',
        potfilePath: '/tmp/job/hashcat.potfile',
        outfilePath: '/tmp/job/found.txt',
        ssidWordlistPath: '/tmp/job/ssid_candidates.txt',
        logPath: '/tmp/job/hashcat.log',
      ),
    );
    expect(
      paths,
      isNot(
        const HashcatJobPaths(
          jobId: 'other',
          directoryPath: '/tmp/job',
          restoreFilePath: '/tmp/job/restore',
          potfilePath: '/tmp/job/hashcat.potfile',
          outfilePath: '/tmp/job/found.txt',
          ssidWordlistPath: '/tmp/job/ssid_candidates.txt',
          logPath: '/tmp/job/hashcat.log',
        ),
      ),
    );
  });

  test('prepares a job directory and reads and writes text', () async {
    final base = await Directory.systemTemp.createTemp('hashcat_files_');
    addTearDown(() => base.delete(recursive: true));
    final files = HashcatFiles(directoryResolver: () async => base);

    final paths = await files.prepare('job/1');

    expect(paths.jobId, 'job_1');
    expect(paths.directoryPath, '${base.path}/dry_devil/hashcat/jobs/job_1');
    expect(await Directory(paths.directoryPath).exists(), isTrue);
    expect(paths.restoreFilePath, '${paths.directoryPath}/restore');
    expect(paths.potfilePath, '${paths.directoryPath}/hashcat.potfile');
    expect(paths.outfilePath, '${paths.directoryPath}/found.txt');
    expect(
      paths.ssidWordlistPath,
      '${paths.directoryPath}/ssid_candidates.txt',
    );
    expect(paths.logPath, '${paths.directoryPath}/hashcat.log');

    expect(await files.exists(paths.logPath), isFalse);
    expect(await files.readText(paths.logPath), isEmpty);

    await files.writeText(paths.logPath, 'line\n');
    expect(await files.exists(paths.logPath), isTrue);
    expect(await files.readText(paths.logPath), 'line\n');

    final nested = '${paths.directoryPath}/nested/deeper/out.txt';
    await files.writeText(nested, 'nested');
    expect(await files.readText(nested), 'nested');

    await files.deleteJob('job/1');
    expect(await Directory(paths.directoryPath).exists(), isFalse);
    await files.deleteJob('job/1');
  });

  test('resourcesRoot creates the support resources directory', () async {
    final base = await Directory.systemTemp.createTemp('hashcat_resources_');
    addTearDown(() => base.delete(recursive: true));
    final files = HashcatFiles(directoryResolver: () async => base);

    final resources = await files.resourcesRoot();
    expect(resources.path, '${base.path}/dry_devil/hashcat/resources');
    expect(await resources.exists(), isTrue);
    expect((await files.resourcesRoot()).path, resources.path);
  });

  test('falls back to system temp when the resolver fails', () async {
    final files = HashcatFiles(
      directoryResolver: () async => throw StateError('no plugin'),
    );
    addTearDown(() => files.deleteJob('fallback'));

    final paths = await files.prepare('fallback');

    expect(paths.jobId, 'fallback');
    expect(paths.directoryPath, contains('dry_devil/hashcat/jobs/fallback'));
    expect(await Directory(paths.directoryPath).exists(), isTrue);
  });
}
