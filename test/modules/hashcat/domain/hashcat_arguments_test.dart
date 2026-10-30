import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_arguments.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';

HashcatRunConfig buildConfig({
  HashcatEffortProfile profile = HashcatEffortProfile.light,
  HashcatDeviceType deviceType = HashcatDeviceType.gpu,
  int deviceId = 1,
  List<String> ruleIds = const ['basic'],
  List<String> resolvedRulePaths = const ['/tmp/job-1/rules/dd_basic.rule'],
  bool force = false,
  bool autoPauseEnabled = false,
  int tempThresholdC = 80,
  String hashPath = '/tmp/job-1/input.hc22000',
  String wordlistPath = '/tmp/words.txt',
}) {
  return HashcatRunConfig(
    hashPath: hashPath,
    hashMode: 22000,
    jobId: 'job-1',
    sessionName: 'job-1',
    targetLabel: 'Casa',
    profile: profile,
    wordlistPath: wordlistPath,
    ruleIds: ruleIds,
    resolvedRulePaths: resolvedRulePaths,
    device: HashcatDevice(
      backendName: 'OpenCL',
      deviceId: deviceId,
      type: deviceType,
      name: 'Dispositivo',
      vendor: 'Fabricante',
    ),
    autoPauseEnabled: autoPauseEnabled,
    tempThresholdC: tempThresholdC,
    force: force,
    workdir: '/tmp/job-1',
    restoreFilePath: '/tmp/job-1/job-1.restore',
    potfilePath: '/tmp/job-1/hashcat.potfile',
    outfilePath: '/tmp/job-1/cracked.txt',
  );
}

void main() {
  group('build', () {
    test('perfil ligero usa -w 1, -O y respeta el orden', () {
      expect(HashcatArguments.build(buildConfig()), [
        '-m',
        '22000',
        '-a',
        '0',
        '-w',
        '1',
        '-O',
        '-d',
        '1',
        '-D',
        '2',
        '-r',
        '/tmp/job-1/rules/dd_basic.rule',
        '--session',
        'job-1',
        '--restore-file-path',
        '/tmp/job-1/job-1.restore',
        '--potfile-path',
        '/tmp/job-1/hashcat.potfile',
        '--outfile',
        '/tmp/job-1/cracked.txt',
        '--outfile-format=2',
        '--status',
        '--status-timer=2',
        '/tmp/job-1/input.hc22000',
        '/tmp/words.txt',
      ]);
    });

    test('perfil máximo omite -O y usa -w 4', () {
      final args = HashcatArguments.build(
        buildConfig(profile: HashcatEffortProfile.maximum),
      );
      expect(args, isNot(contains('-O')));
      expect(args[args.indexOf('-w') + 1], '4');
    });

    test('perfil intenso omite -O con -w 3', () {
      final args = HashcatArguments.build(
        buildConfig(profile: HashcatEffortProfile.intense),
      );
      expect(args, isNot(contains('-O')));
      expect(args[args.indexOf('-w') + 1], '3');
    });

    test('cada tipo de dispositivo fija su flag -D', () {
      String? flagFor(HashcatDeviceType type) {
        final args = HashcatArguments.build(buildConfig(deviceType: type));
        final index = args.indexOf('-D');
        return index < 0 ? null : args[index + 1];
      }

      expect(flagFor(HashcatDeviceType.cpu), '1');
      expect(flagFor(HashcatDeviceType.gpu), '2');
      expect(flagFor(HashcatDeviceType.fpga), '3');
      expect(flagFor(HashcatDeviceType.other), isNull);
    });

    test('--force se coloca antes de las reglas', () {
      final args = HashcatArguments.build(buildConfig(force: true));
      expect(args, contains('--force'));
      expect(args.indexOf('--force'), lessThan(args.indexOf('-r')));
    });

    test('--hwmon-temp-abort solo con auto-pausa', () {
      final without = HashcatArguments.build(buildConfig());
      expect(
        without.where((arg) => arg.startsWith('--hwmon-temp-abort')),
        isEmpty,
      );

      final withPause = HashcatArguments.build(
        buildConfig(autoPauseEnabled: true, tempThresholdC: 78),
      );
      expect(withPause, contains('--hwmon-temp-abort=78'));
      expect(
        withPause.indexOf('--hwmon-temp-abort=78'),
        lessThan(withPause.indexOf('/tmp/job-1/input.hc22000')),
      );
    });

    test('múltiples reglas conservan el orden resuelto', () {
      final args = HashcatArguments.build(
        buildConfig(
          profile: HashcatEffortProfile.intense,
          ruleIds: const ['basic', 'years'],
          resolvedRulePaths: const ['/rules/basic.rule', '/rules/years.rule'],
        ),
      );
      expect(args.where((arg) => arg == '-r'), hasLength(2));
      expect(args.sublist(args.indexOf('-r')), [
        '-r',
        '/rules/basic.rule',
        '-r',
        '/rules/years.rule',
        '--session',
        'job-1',
        '--restore-file-path',
        '/tmp/job-1/job-1.restore',
        '--potfile-path',
        '/tmp/job-1/hashcat.potfile',
        '--outfile',
        '/tmp/job-1/cracked.txt',
        '--outfile-format=2',
        '--status',
        '--status-timer=2',
        '/tmp/job-1/input.hc22000',
        '/tmp/words.txt',
      ]);
    });

    test('sin reglas no añade -r', () {
      final args = HashcatArguments.build(
        buildConfig(ruleIds: const [], resolvedRulePaths: const []),
      );
      expect(args, isNot(contains('-r')));
    });

    test('las rutas con espacios siguen siendo un solo argumento', () {
      const hashPath = '/tmp/mi captura/input.hc22000';
      const wordlistPath = '/tmp/mis palabras/words.txt';
      final args = HashcatArguments.build(
        buildConfig(hashPath: hashPath, wordlistPath: wordlistPath),
      );
      expect(args, contains(hashPath));
      expect(args, contains(wordlistPath));
      expect(args.last, wordlistPath);
    });
  });

  group('restore', () {
    test('buildRestore no incluye hash ni diccionario', () {
      expect(HashcatArguments.buildRestore(buildConfig()), [
        '--restore',
        '--session',
        'job-1',
        '--restore-file-path',
        '/tmp/job-1/job-1.restore',
        '--potfile-path',
        '/tmp/job-1/hashcat.potfile',
        '--outfile',
        '/tmp/job-1/cracked.txt',
        '--outfile-format=2',
        '--status',
        '--status-timer=2',
      ]);
    });

    test('command y restoreCommand usan hashcat y el workdir', () {
      final config = buildConfig();
      final command = HashcatArguments.command(config);
      expect(command.executable, 'hashcat');
      expect(command.workingDirectory, '/tmp/job-1');
      expect(command.arguments, HashcatArguments.build(config));

      final restore = HashcatArguments.restoreCommand(config);
      expect(restore.executable, 'hashcat');
      expect(restore.workingDirectory, '/tmp/job-1');
      expect(restore.arguments, HashcatArguments.buildRestore(config));
    });
  });
}
