import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../../../core/logging/logging_test_helpers.dart';
import '../handshake_test_helpers.dart';

const _hashLine =
    'WPA*01*00112233445566778899aabbccddeeff*'
    'aabbccddeeff*112233445566*4d69526564***';

const _scanLoop =
    'while :; do\n'
    '  nmcli -t -f BSSID,SSID,CHAN,SIGNAL,SECURITY device wifi list '
    'ifname wlan1 --rescan yes\n'
    '  sleep 4\n'
    'done';

void main() {
  group('environment detection', () {
    test('detects hcx 6 only', () async {
      final runner = detectionRunner(
        dump: ok('hcxdumptool 6.2.7 (C) ZeroBeat'),
        convert: ok('hcxpcapngtool 6.2.7'),
        airmon: false,
        airodump: false,
      );
      final result = await repositoryWith(runner).detectEnvironment();
      final info = result.valueOrNull!;
      expect(info.hcx?.version, HcxVersion.v6);
      expect(info.availableBackends, [HandshakeBackend.hcx6]);
      expect(info.airmonAvailable, isFalse);
      expect(info.airodumpAvailable, isFalse);
      expect(info.convertToolVersion, 'hcxpcapngtool 6.2.7');
      expect(info.summary, 'HCX 6.x');
      expect(runner.lastExecutable, 'which');
    });

    test('detects both backends with hcx preferred', () async {
      final runner = detectionRunner();
      final result = await repositoryWith(runner).detectEnvironment();
      final info = result.valueOrNull!;
      expect(info.hcx?.version, HcxVersion.v7);
      expect(info.availableBackends, [
        HandshakeBackend.hcx7,
        HandshakeBackend.airmon,
      ]);
      expect(info.airmonAvailable, isTrue);
      expect(info.airodumpAvailable, isTrue);
      expect(info.summary, 'HCX 7.x · airmon-ng');
    });

    test('detects airmon only when hcxdumptool is missing', () async {
      final runner = detectionRunner(dump: failed());
      final result = await repositoryWith(runner).detectEnvironment();
      final info = result.valueOrNull!;
      expect(info.hcx, isNull);
      expect(info.availableBackends, [HandshakeBackend.airmon]);
      expect(info.summary, 'airmon-ng');
    });

    test('detects airmon when the hcx version is unknown', () async {
      final runner = detectionRunner(dump: ok('nada'));
      final info = (await repositoryWith(
        runner,
      ).detectEnvironment()).valueOrNull!;
      expect(info.hcx, isNull);
      expect(info.availableBackends, [HandshakeBackend.airmon]);
      expect(info.summary, 'airmon-ng');
    });

    test('fails when no capture backend is installed', () async {
      final unknown = detectionRunner(
        dump: ok('nada'),
        airmon: false,
        airodump: false,
      );
      expect(
        (await repositoryWith(unknown).detectEnvironment()).errorOrNull?.code,
        'no_capture_backend',
      );

      final airmonOnly = detectionRunner(
        dump: failed(stderr: 'sin hcxdumptool'),
        airodump: false,
      );
      expect(
        (await repositoryWith(
          airmonOnly,
        ).detectEnvironment()).errorOrNull?.code,
        'no_capture_backend',
      );
    });

    test('keeps airmon available when hcxpcapngtool is missing', () async {
      final runner = detectionRunner(convert: failed(stderr: 'no'));
      final result = await repositoryWith(runner).detectEnvironment();
      final info = result.valueOrNull!;
      expect(info.availableBackends, [HandshakeBackend.airmon]);
      expect(info.convertToolVersion, isNull);
      expect(info.hcx, isNull);
    });

    test('fails when neither converter nor airmon is available', () async {
      final runner = detectionRunner(
        convert: failed(stderr: 'no'),
        airmon: false,
        airodump: false,
      );
      final result = await repositoryWith(runner).detectEnvironment();
      expect(result.errorOrNull?.code, 'no_capture_backend');
    });

    test('maps unexpected parser exceptions', () async {
      final runner = detectionRunner();
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: FakeHcxCaptureFiles(),
        parser: _ThrowingParser(),
      );
      final result = await repository.detectEnvironment();
      expect(result.errorOrNull?.code, 'hcx_environment_failed');
    });
  });

  group('privileges', () {
    test('returns true only for uid 0', () async {
      final repository = repositoryWith(
        QueuedProcessRunner()..runResults.add(ok('0\n')),
      );
      expect((await repository.isRoot()).valueOrNull, isTrue);
    });

    test('maps command failure and exceptions', () async {
      final failedRepository = repositoryWith(
        QueuedProcessRunner()..runResults.add(failed()),
      );
      expect(
        (await failedRepository.isRoot()).errorOrNull?.code,
        'hcx_privilege_check_failed',
      );

      final throwing = repositoryWith(
        QueuedProcessRunner()..runError = StateError('boom'),
      );
      expect(
        (await throwing.isRoot()).errorOrNull?.code,
        'hcx_privilege_check_failed',
      );
    });
  });

  group('interfaces', () {
    const devOutput = '''
phy#0
	Interface wlan1
		type managed
		channel 6 (2437 MHz), width: 20 MHz
''';
    const listOutput = '''
Wiphy phy0
	Supported interface modes:
		 * monitor
''';
    test('merges iw dev and iw list', () async {
      final repository = repositoryWith(
        QueuedProcessRunner()
          ..runResults.addAll([ok(devOutput), ok(listOutput)]),
      );
      final result = await repository.listInterfaces();
      expect(result.valueOrNull!.single.monitorSupported, isTrue);
    });

    test('keeps interfaces when iw list fails', () async {
      final repository = repositoryWith(
        QueuedProcessRunner()..runResults.addAll([ok(devOutput), failed()]),
      );
      final result = await repository.listInterfaces();
      expect(result.valueOrNull!.single.monitorSupported, isFalse);
    });

    test('maps iw failure and exceptions', () async {
      final failedRepository = repositoryWith(
        QueuedProcessRunner()..runResults.add(failed()),
      );
      expect(
        (await failedRepository.listInterfaces()).errorOrNull?.code,
        'wireless_interfaces_failed',
      );
      final throwing = repositoryWith(
        QueuedProcessRunner()..runError = StateError('boom'),
      );
      expect(
        (await throwing.listInterfaces()).errorOrNull?.code,
        'wireless_interfaces_failed',
      );
    });
  });

  group('hcx scan and capture', () {
    test(
      'logs optional NetworkManager failures without blocking the scan',
      () async {
        final logger = RecordingLogger();
        final runner = QueuedProcessRunner()
          ..runResults.addAll(List<CommandResult>.filled(4, failed()))
          ..startHandles.add(FakeProcessHandle());
        final repository = repositoryWith(runner, logger: logger);

        final result = await repository.startScan(
          const StartHandshakeScanQuery(
            backend: HandshakeBackend.hcx7,
            interfaceName: 'wlan1',
          ),
        );

        expect(result.isSuccess, isTrue);
        final warnings = logger.events('handshake.optional_command_failed');
        expect(warnings, hasLength(4));
        expect(warnings.first.level.name, 'warning');
        expect(warnings.first.data['exitCode'], 1);
      },
    );

    test('starts rcascan through the line-buffer wrapper', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()..startHandles.add(handle);
      final repository = repositoryWith(runner);
      final result = await repository.startScan(
        const StartHandshakeScanQuery(
          backend: HandshakeBackend.hcx7,
          interfaceName: 'wlan1',
        ),
      );
      expect(result.valueOrNull, isA<HandshakeScanSession>());
      expect(result.valueOrNull!.mode, WirelessInterfaceMode.monitor);
      expect(runner.lastExecutable, 'stdbuf');
      expect(runner.lastArguments!.take(3), ['-oL', '-eL', 'hcxdumptool']);
    });

    test('maps start failures for scan and capture', () async {
      final throwing = repositoryWith(
        QueuedProcessRunner()..startError = StateError('boom'),
      );
      expect(
        (await throwing.startScan(
          const StartHandshakeScanQuery(
            backend: HandshakeBackend.hcx6,
            interfaceName: 'wlan1',
          ),
        )).errorOrNull?.code,
        'hcx_scan_start_failed',
      );
      expect(
        (await throwing.startCapture(
          StartHandshakeCaptureQuery(
            backend: HandshakeBackend.hcx6,
            config: targetedConfig(),
            captureId: '1',
          ),
        )).errorOrNull?.code,
        'hcx_capture_start_failed',
      );
    });

    test('starts a capture and rolls back files on failure', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()..startHandles.add(handle);
      final files = FakeHcxCaptureFiles();
      final repository = repositoryWith(runner, files: files);
      final result = await repository.startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.hcx7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      final session = result.valueOrNull!;
      expect(session.pcapngPath, files.paths.pcapngPath);
      expect(session.hashPath, files.paths.hashPath);
      expect(session.monitorInterface, isNull);
      expect(runner.lastArguments, contains('--rds=4'));

      final failingFiles = FakeHcxCaptureFiles();
      final failing = repositoryWith(
        QueuedProcessRunner()..startError = StateError('boom'),
        files: failingFiles,
      );
      final failure = await failing.startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.hcx7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      expect(failure.errorOrNull?.code, 'hcx_capture_start_failed');
      expect(
        failingFiles.deleted,
        containsAll([
          failingFiles.paths.pcapngPath,
          failingFiles.paths.hashPath,
        ]),
      );
    });

    test('maps output preparation failure', () async {
      final files = FakeHcxCaptureFiles()..prepareError = StateError('boom');
      final repository = repositoryWith(QueuedProcessRunner(), files: files);
      final result = await repository.startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.hcx7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      expect(result.errorOrNull?.code, 'hcx_output_prepare_failed');
    });
  });

  group('airmon scan', () {
    test('starts the continuous nmcli loop without releasing', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()..startHandles.add(handle);
      final result = await repositoryWith(runner).startScan(
        const StartHandshakeScanQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: 'wlan1',
        ),
      );
      final session = result.valueOrNull!;
      expect(runner.called('iw'), isEmpty);
      expect(runner.called('nmcli'), isEmpty);
      expect(runner.called('systemctl'), isEmpty);
      expect(runner.lastExecutable, 'stdbuf');
      expect(runner.lastArguments, ['-oL', '-eL', 'sh', '-c', _scanLoop]);
      expect(session.mode, WirelessInterfaceMode.managed);
      expect(session.accessPoints, isEmpty);
      expect(session.stdoutLines, handle.stdoutLines);
      session.stop();
      expect(handle.killCalls, 1);
    });

    test('maps loop start failures', () async {
      final throwing = repositoryWith(
        QueuedProcessRunner()..startError = StateError('boom'),
      );
      final result = await throwing.startScan(
        const StartHandshakeScanQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: 'wlan1',
        ),
      );
      expect(result.errorOrNull?.code, 'airmon_scan_failed');
      expect((result.errorOrNull as CouldNotExecute).details, contains('boom'));
    });
  });

  group('airmon capture', () {
    test(
      'creates the monitor and starts airodump-ng with the exact args',
      () async {
        final handle = FakeProcessHandle();
        final runner = QueuedProcessRunner()
          ..runResults.addAll([
            ...List<CommandResult>.filled(4, ok()),
            ok(),
            ok('monitor mode vif enabled for [phy0]wlan1 on [phy0]wlan1mon'),
            ok('Interface wlan1mon\n\ttype monitor\n'),
          ])
          ..startHandles.add(handle);
        final files = FakeHcxCaptureFiles();
        final result = await repositoryWith(runner, files: files).startCapture(
          StartHandshakeCaptureQuery(
            backend: HandshakeBackend.airmon,
            config: targetedConfig(),
            captureId: 'abc',
          ),
        );

        final session = result.valueOrNull!;
        expect(session.pcapngPath, '/tmp/capture-01.cap');
        expect(session.hashPath, files.paths.hashPath);
        expect(session.monitorInterface, 'wlan1mon');

        final airmon = runner.called('airmon-ng');
        expect(airmon, hasLength(2));
        expect(airmon.first.arguments, ['check', 'kill']);
        expect(airmon.last.arguments, ['start', 'wlan1']);

        final started = runner.invocations.lastWhere((item) => item.started);
        expect(started.executable, 'stdbuf');
        expect(started.arguments, [
          '-o0',
          '-e0',
          'airodump-ng',
          '--bssid',
          'aa:bb:cc:dd:ee:ff',
          '--channel',
          '6',
          '--write',
          '/tmp/capture',
          '--output-format',
          'pcap',
          '--write-interval',
          '1',
          'wlan1mon',
        ]);
        expect(session.stdoutLines, handle.stdoutLines);
      },
    );

    test('emits live hashes while the cap grows', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok('monitor mode vif enabled for [phy0]wlan1 on [phy0]wlan1mon'),
          ok('Interface wlan1mon\n\ttype monitor\n'),
          ok(),
        ])
        ..startHandles.add(handle);
      final files = FakeHcxCaptureFiles();
      files.files['/tmp/capture-01.cap'] = [];
      files.files['${files.paths.hashPath}.live'] = [_hashLine];
      final session =
          (await repositoryWith(
                runner,
                files: files,
                liveHashProbeInterval: const Duration(milliseconds: 10),
              ).startCapture(
                StartHandshakeCaptureQuery(
                  backend: HandshakeBackend.airmon,
                  config: targetedConfig(),
                  captureId: 'abc',
                ),
              ))
              .valueOrNull!;

      expect(session.liveHashes, isNotNull);
      final conversion = await session.liveHashes!.first.timeout(
        const Duration(seconds: 2),
      );
      expect(conversion.pmkidCount, 1);
      session.stop();
    });

    test('reuses an existing monitor when airmon-ng gets EOPNOTSUPP', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          failed(stderr: 'ERROR adding monitor mode interface: -95'),
          ok(
            'phy#0\n'
            '\tInterface wlan1\n'
            '\t\ttype managed\n'
            '\tInterface wlan1mon\n'
            '\t\ttype monitor\n',
          ),
        ])
        ..startHandles.add(handle);
      final result = await repositoryWith(runner).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );

      final session = result.valueOrNull!;
      expect(session.monitorInterface, 'wlan1mon');
      expect(
        runner.called('airmon-ng').map((call) => call.arguments).toList(),
        containsAllInOrder([
          ['check', 'kill'],
          ['start', 'wlan1'],
        ]),
      );
      expect(
        runner.called('iw').map((call) => call.arguments).toList(),
        containsAllInOrder([
          ['dev'],
        ]),
      );
      final started = runner.invocations.lastWhere((item) => item.started);
      expect(started.arguments, contains('wlan1mon'));
    });

    test('starts aireplay-ng beside airodump-ng in active mode', () async {
      final airodump = FakeProcessHandle();
      final injection = FakeProcessHandle();
      final deauth = FakeProcessHandle();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok(),
          ok('Interface wlan1mon\n\ttype monitor\n'),
        ])
        ..startHandles.addAll([airodump, injection, deauth]);
      final result = await repositoryWith(runner).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: targetedConfig(passive: false),
          captureId: 'abc',
        ),
      );

      final started = runner.invocations.where((item) => item.started).toList();
      expect(started, hasLength(3));
      expect(started[0].arguments, contains('airodump-ng'));
      expect(started[0].arguments, isNot(contains('--test')));
      expect(started[0].arguments, isNot(contains('--deauth')));
      expect(started[1].arguments, [
        '-oL',
        '-eL',
        'aireplay-ng',
        '--test',
        'wlan1mon',
      ]);
      expect(started[2].arguments, [
        '-oL',
        '-eL',
        'aireplay-ng',
        '--deauth',
        '5',
        '-a',
        'aa:bb:cc:dd:ee:ff',
        'wlan1mon',
      ]);

      // Let the unawaited aireplay-ng tasks finish storing their handles so
      // stop() can interrupt every live process.
      await Future<void>.delayed(Duration.zero);
      result.valueOrNull!.stop();
      expect(airodump.killCalls, 1);
      expect(injection.killCalls, 1);
      expect(deauth.killCalls, 1);
    });

    test('starts one aireplay-ng per target and stops them all', () async {
      final airodump = FakeProcessHandle();
      final injection = FakeProcessHandle();
      final firstDeauth = FakeProcessHandle();
      final secondDeauth = FakeProcessHandle();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok(),
          ok('Interface wlan1mon\n\ttype monitor\n'),
        ])
        ..startHandles.addAll([airodump, injection, firstDeauth, secondDeauth]);
      final result = await repositoryWith(runner).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: multiTargetConfig(passive: false),
          captureId: 'abc',
        ),
      );

      final started = runner.invocations.where((item) => item.started).toList();
      expect(started, hasLength(4));
      expect(started[0].arguments, contains('airodump-ng'));
      expect(
        started[0].arguments,
        containsAllInOrder([
          '--bssid',
          'aa:bb:cc:dd:ee:ff',
          '--bssid',
          'aa:bb:cc:dd:ee:02',
          '--channel',
          '6,36',
        ]),
      );
      expect(
        started[1].arguments,
        containsAllInOrder(['aireplay-ng', '--test', 'wlan1mon']),
      );
      expect(
        started[2].arguments,
        containsAllInOrder([
          'aireplay-ng',
          '--deauth',
          '5',
          '-a',
          'aa:bb:cc:dd:ee:ff',
          'wlan1mon',
        ]),
      );
      expect(
        started[3].arguments,
        containsAllInOrder([
          'aireplay-ng',
          '--deauth',
          '5',
          '-a',
          'aa:bb:cc:dd:ee:02',
          'wlan1mon',
        ]),
      );

      // Let the unawaited aireplay-ng tasks finish storing their handles so
      // stop() can interrupt every live process.
      await Future<void>.delayed(Duration.zero);
      result.valueOrNull!.stop();
      expect(airodump.killCalls, 1);
      expect(injection.killCalls, 1);
      expect(firstDeauth.killCalls, 1);
      expect(secondDeauth.killCalls, 1);
    });

    test('skips deauth entirely for a global capture', () async {
      final airodump = FakeProcessHandle();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok(),
          ok('Interface wlan1mon\n\ttype monitor\n'),
        ])
        ..startHandles.add(airodump);
      final result = await repositoryWith(runner).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: globalConfig(passive: false),
          captureId: 'abc',
        ),
      );

      final started = runner.invocations.where((item) => item.started).toList();
      expect(started, hasLength(1));
      expect(started.single.arguments, contains('airodump-ng'));
      expect(started.single.arguments, isNot(contains('--bssid')));
      result.valueOrNull!.stop();
      expect(airodump.killCalls, 1);
    });

    test(
      'keeps the capture running when one target fails to start deauth',
      () async {
        final logger = RecordingLogger();
        final airodump = FakeProcessHandle();
        final injection = FakeProcessHandle();
        final firstDeauth = FakeProcessHandle();
        final files = FakeHcxCaptureFiles();
        final runner = QueuedProcessRunner()
          ..runResults.addAll([
            ...List<CommandResult>.filled(4, ok()),
            ok(),
            ok(),
            ok('Interface wlan1mon\n\ttype monitor\n'),
          ])
          ..startHandles.addAll([airodump, injection, firstDeauth])
          ..startErrors.addAll([null, null, null, StateError('no aireplay')]);
        final result =
            await repositoryWith(
              runner,
              files: files,
              logger: logger,
            ).startCapture(
              StartHandshakeCaptureQuery(
                backend: HandshakeBackend.airmon,
                config: multiTargetConfig(passive: false),
                captureId: 'abc',
              ),
            );

        final session = result.valueOrNull!;
        final started = runner.invocations
            .where((item) => item.started)
            .toList();
        expect(started, hasLength(4));
        expect(
          started[1].arguments,
          containsAllInOrder(['aireplay-ng', '--test', 'wlan1mon']),
        );
        expect(
          started[2].arguments,
          containsAllInOrder([
            'aireplay-ng',
            '--deauth',
            '5',
            '-a',
            'aa:bb:cc:dd:ee:ff',
            'wlan1mon',
          ]),
        );
        // The second target was attempted but never yielded a handle.
        expect(
          started[3].arguments,
          containsAllInOrder([
            'aireplay-ng',
            '--deauth',
            '5',
            '-a',
            'aa:bb:cc:dd:ee:02',
            'wlan1mon',
          ]),
        );
        // Let the unawaited deauth burst reach the failing start and log it.
        await Future<void>.delayed(Duration.zero);
        expect(logger.events('handshake.deauth_failed'), hasLength(1));

        session.stop();
        expect(airodump.killCalls, 1);
        expect(injection.killCalls, 1);
        expect(firstDeauth.killCalls, 1);
        expect(files.deleted, isNot(contains('/tmp/capture-01.cap')));
      },
    );

    test(
      'continues with deauth when aireplay-ng --test cannot start',
      () async {
        final logger = RecordingLogger();
        final airodump = FakeProcessHandle();
        final deauth = FakeProcessHandle();
        final files = FakeHcxCaptureFiles();
        final runner = QueuedProcessRunner()
          ..runResults.addAll([
            ...List<CommandResult>.filled(4, ok()),
            ok(),
            ok(),
            ok('Interface wlan1mon\n\ttype monitor\n'),
          ])
          ..startHandles.addAll([airodump, deauth])
          ..startErrors.addAll([null, StateError('no aireplay'), null]);
        final result =
            await repositoryWith(
              runner,
              files: files,
              logger: logger,
            ).startCapture(
              StartHandshakeCaptureQuery(
                backend: HandshakeBackend.airmon,
                config: targetedConfig(passive: false),
                captureId: 'abc',
              ),
            );

        final session = result.valueOrNull!;
        final started = runner.invocations
            .where((item) => item.started)
            .toList();
        expect(started, hasLength(3));
        expect(
          started[1].arguments,
          containsAllInOrder(['aireplay-ng', '--test', 'wlan1mon']),
        );
        expect(
          started[2].arguments,
          containsAllInOrder([
            'aireplay-ng',
            '--deauth',
            '5',
            '-a',
            'aa:bb:cc:dd:ee:ff',
            'wlan1mon',
          ]),
        );
        expect(logger.events('handshake.injection_test'), hasLength(1));
        expect(files.deleted, isNot(contains('/tmp/capture-01.cap')));
        expect(
          runner.called('systemctl').map((call) => call.arguments.join(' ')),
          isNot(contains('start avahi-daemon')),
        );

        session.stop();
        expect(airodump.killCalls, 1);
        expect(deauth.killCalls, 1);
      },
    );

    test(
      'falls back to <iface>mon when airmon output names another monitor',
      () async {
        final runner = QueuedProcessRunner()
          ..runResults.addAll([
            ...List<CommandResult>.filled(4, ok()),
            ok(),
            ok('on [phy0]monX'),
            failed(),
            ok('Interface wlan1mon\n\ttype monitor\n'),
          ])
          ..startHandles.add(FakeProcessHandle());
        final result = await repositoryWith(runner).startCapture(
          StartHandshakeCaptureQuery(
            backend: HandshakeBackend.airmon,
            config: targetedConfig(),
            captureId: 'abc',
          ),
        );

        expect(result.valueOrNull?.monitorInterface, 'wlan1mon');
        expect(runner.called('iw').map((call) => call.arguments).toList(), [
          ['dev', 'monX', 'info'],
          ['dev', 'wlan1mon', 'info'],
          ['dev', 'wlan1mon', 'info'],
        ]);
      },
    );

    test('uses the candidate monitor when iw cannot verify it', () async {
      final logger = RecordingLogger();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok(),
          failed(),
        ])
        ..startHandles.add(FakeProcessHandle());
      final result = await repositoryWith(runner, logger: logger).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );

      expect(result.valueOrNull?.monitorInterface, 'wlan1mon');
      expect(logger.events('handshake.monitor_unverified'), hasLength(1));
    });

    test(
      'releases the interface and restores the network on start failure',
      () async {
        final files = FakeHcxCaptureFiles();
        final runner = QueuedProcessRunner()
          ..runResults.addAll([
            ...List<CommandResult>.filled(4, ok()),
            ok(),
            failed(stderr: 'no monitor'),
          ]);
        final result = await repositoryWith(runner, files: files).startCapture(
          StartHandshakeCaptureQuery(
            backend: HandshakeBackend.airmon,
            config: targetedConfig(),
            captureId: 'abc',
          ),
        );

        expect(result.errorOrNull?.code, 'airmon_capture_start_failed');
        expect((result.errorOrNull as CouldNotExecute).details, 'no monitor');
        expect(runner.called('nmcli'), hasLength(4));
        expect(files.deleted, contains(files.paths.hashPath));
        expect(
          runner.called('systemctl').map((call) => call.arguments).toList(),
          containsAll([
            ['stop', 'NetworkManager'],
            ['stop', 'wpa_supplicant'],
            ['start', 'NetworkManager'],
            ['start', 'wpa_supplicant'],
            ['start', 'avahi-daemon'],
          ]),
        );
      },
    );

    test('uses airmon stdout when start failure has no stderr', () async {
      final files = FakeHcxCaptureFiles();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          failed(stdout: 'sin stderr', stderr: ''),
        ]);
      final result = await repositoryWith(runner, files: files).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );

      expect(result.errorOrNull?.code, 'airmon_capture_start_failed');
      expect((result.errorOrNull as CouldNotExecute).details, 'sin stderr');
    });

    test('stops airmon and cleans up when the process cannot start', () async {
      final files = FakeHcxCaptureFiles();
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ...List<CommandResult>.filled(4, ok()),
          ok(),
          ok('on [phy0]wlan1mon'),
          ok('type monitor'),
        ])
        ..startError = StateError('boom');
      final result = await repositoryWith(runner, files: files).startCapture(
        StartHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );

      expect(result.errorOrNull?.code, 'airmon_capture_start_failed');
      expect(runner.called('airmon-ng').last.arguments, ['stop', 'wlan1mon']);
      expect(
        files.deleted,
        containsAll([
          '/tmp/capture-01.cap',
          files.paths.pcapngPath,
          files.paths.hashPath,
        ]),
      );
    });

    test('maps output preparation failure', () async {
      final files = FakeHcxCaptureFiles()..prepareError = StateError('boom');
      final result = await repositoryWith(QueuedProcessRunner(), files: files)
          .startCapture(
            StartHandshakeCaptureQuery(
              backend: HandshakeBackend.airmon,
              config: targetedConfig(),
              captureId: 'abc',
            ),
          );
      expect(result.errorOrNull?.code, 'hcx_output_prepare_failed');
    });
  });

  group('hcx conversion', () {
    test('reads hashes, filters by target and removes the pcapng', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine, '# comment'];
      final runner = QueuedProcessRunner()..runResults.add(ok('ok'));
      final result = await repositoryWith(runner, files: files).finishCapture(
        FinishHandshakeCaptureQuery(
          backend: HandshakeBackend.hcx7,
          interfaceName: 'wlan1',
          pcapngPath: files.paths.pcapngPath,
          hashPath: files.paths.hashPath,
          targetBssid: 'aa:bb:cc:dd:ee:ff',
        ),
      );
      expect(result.valueOrNull?.hashCount, 1);
      expect(files.deleted, contains(files.paths.pcapngPath));
      expect(files.deleted, isNot(contains(files.paths.hashPath)));
      expect(files.files[files.paths.hashPath], hasLength(1));
    });

    test('keeps the raw pcapng when requested', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine];
      final result =
          await repositoryWith(
            QueuedProcessRunner()..runResults.add(ok('ok')),
            files: files,
          ).finishCapture(
            FinishHandshakeCaptureQuery(
              backend: HandshakeBackend.hcx7,
              interfaceName: 'wlan1',
              pcapngPath: files.paths.pcapngPath,
              hashPath: files.paths.hashPath,
              keepRawCapture: true,
            ),
          );
      expect(result.valueOrNull?.hashCount, 1);
      expect(result.valueOrNull?.capturePath, files.paths.pcapngPath);
      expect(files.deleted, isNot(contains(files.paths.pcapngPath)));
    });

    test('keeps the pcapng when nothing was captured', () async {
      final files = FakeHcxCaptureFiles();
      final result =
          await repositoryWith(
            QueuedProcessRunner()..runResults.add(ok('ok')),
            files: files,
          ).finishCapture(
            FinishHandshakeCaptureQuery(
              backend: HandshakeBackend.hcx7,
              interfaceName: 'wlan1',
              pcapngPath: files.paths.pcapngPath,
              hashPath: files.paths.hashPath,
            ),
          );
      expect(result.valueOrNull?.hasHashes, isFalse);
      expect(result.valueOrNull?.capturePath, files.paths.pcapngPath);
      expect(files.deleted, contains(files.paths.hashPath));
      expect(files.deleted, isNot(contains(files.paths.pcapngPath)));
    });

    test('cleanup failures do not hide the conversion result', () async {
      final files = FakeHcxCaptureFiles()..deleteError = StateError('boom');
      files.files[files.paths.hashPath] = [_hashLine];
      final result =
          await repositoryWith(
            QueuedProcessRunner()..runResults.add(ok('ok')),
            files: files,
          ).finishCapture(
            FinishHandshakeCaptureQuery(
              backend: HandshakeBackend.hcx7,
              interfaceName: 'wlan1',
              pcapngPath: files.paths.pcapngPath,
              hashPath: files.paths.hashPath,
            ),
          );
      expect(result.valueOrNull?.hashCount, 1);
      expect(files.deleted, isEmpty);
    });

    test(
      'maps conversion failure and exceptions, keeping the pcapng',
      () async {
        final files = FakeHcxCaptureFiles();
        final failedResult =
            await repositoryWith(
              QueuedProcessRunner()..runResults.add(failed(stderr: 'bad')),
              files: files,
            ).finishCapture(
              FinishHandshakeCaptureQuery(
                backend: HandshakeBackend.hcx7,
                interfaceName: 'wlan1',
                pcapngPath: files.paths.pcapngPath,
                hashPath: files.paths.hashPath,
              ),
            );
        expect(failedResult.errorOrNull?.code, 'hcx_conversion_failed');
        expect((failedResult.errorOrNull as CouldNotExecute?)?.details, 'bad');
        expect(files.deleted, isNot(contains(files.paths.pcapngPath)));

        final stdoutFiles = FakeHcxCaptureFiles();
        final stdoutFailure =
            await repositoryWith(
              QueuedProcessRunner()
                ..runResults.add(failed(stdout: 'sin hashes', stderr: '')),
              files: stdoutFiles,
            ).finishCapture(
              FinishHandshakeCaptureQuery(
                backend: HandshakeBackend.hcx6,
                interfaceName: 'wlan1',
                pcapngPath: stdoutFiles.paths.pcapngPath,
                hashPath: stdoutFiles.paths.hashPath,
              ),
            );
        expect(stdoutFailure.errorOrNull?.code, 'hcx_conversion_failed');
        expect(
          (stdoutFailure.errorOrNull as CouldNotExecute?)?.details,
          'sin hashes',
        );

        final throwingFiles = FakeHcxCaptureFiles();
        final throwingResult =
            await repositoryWith(
              QueuedProcessRunner()..runError = StateError('boom'),
              files: throwingFiles,
            ).finishCapture(
              FinishHandshakeCaptureQuery(
                backend: HandshakeBackend.hcx7,
                interfaceName: 'wlan1',
                pcapngPath: throwingFiles.paths.pcapngPath,
                hashPath: throwingFiles.paths.hashPath,
              ),
            );
        expect(throwingResult.errorOrNull?.code, 'hcx_conversion_failed');
        expect(
          throwingFiles.deleted,
          isNot(contains(throwingFiles.paths.pcapngPath)),
        );
      },
    );
  });

  group('airmon conversion', () {
    test('stops airmon, restores the network and converts the cap', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine];
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ok(),
          ...List<CommandResult>.filled(5, ok()),
          ok('ok'),
        ]);
      final result = await repositoryWith(runner, files: files).finishCapture(
        const FinishHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: 'wlan1',
          monitorInterface: 'wlan1mon',
          pcapngPath: '/tmp/capture-01.cap',
          hashPath: '/tmp/capture.hc22000',
        ),
      );

      expect(result.valueOrNull?.hashCount, 1);
      expect(runner.called('airmon-ng').single.arguments, ['stop', 'wlan1mon']);
      expect(runner.called('hcxpcapngtool').single.arguments, [
        '-o',
        '/tmp/capture.hc22000',
        '/tmp/capture-01.cap',
      ]);
      expect(
        runner.called('systemctl').map((call) => call.arguments.join(' ')),
        contains('start avahi-daemon'),
      );
      expect(files.deleted, contains('/tmp/capture-01.cap'));
      expect(files.deleted, isNot(contains('/tmp/capture.hc22000')));
    });

    test('deletes the monitor with iw when airmon stop fails', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine];
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          failed(),
          ok(),
          ...List<CommandResult>.filled(5, ok()),
          ok('ok'),
        ]);
      final result = await repositoryWith(runner, files: files).finishCapture(
        const FinishHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: 'wlan1',
          monitorInterface: 'wlan1mon',
          pcapngPath: '/tmp/capture-01.cap',
          hashPath: '/tmp/capture.hc22000',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.called('iw').single.arguments, ['dev', 'wlan1mon', 'del']);
    });

    test('deletes the monitor even when airmon stop succeeds', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine];
      final runner = QueuedProcessRunner()
        ..runResults.addAll([
          ok(),
          ok(),
          ...List<CommandResult>.filled(5, ok()),
          ok('ok'),
        ]);
      final result = await repositoryWith(runner, files: files).finishCapture(
        const FinishHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: 'wlan1',
          monitorInterface: 'wlan1mon',
          pcapngPath: '/tmp/capture-01.cap',
          hashPath: '/tmp/capture.hc22000',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.called('iw').single.arguments, ['dev', 'wlan1mon', 'del']);
    });

    test('skips stop and restore when the airmon state is missing', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [_hashLine];
      final runner = QueuedProcessRunner()..runResults.add(ok('ok'));
      final result = await repositoryWith(runner, files: files).finishCapture(
        const FinishHandshakeCaptureQuery(
          backend: HandshakeBackend.airmon,
          interfaceName: '',
          pcapngPath: '/tmp/capture-01.cap',
          hashPath: '/tmp/capture.hc22000',
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.called('airmon-ng'), isEmpty);
      expect(runner.called('systemctl'), isEmpty);
      expect(files.deleted, contains('/tmp/capture-01.cap'));
    });

    test('keeps the .cap when hcxpcapngtool is not installed', () async {
      final files = FakeHcxCaptureFiles();
      final result = await repositoryWith(QueuedProcessRunner(), files: files)
          .finishCapture(
            const FinishHandshakeCaptureQuery(
              backend: HandshakeBackend.airmon,
              interfaceName: '',
              pcapngPath: '/tmp/capture-01.cap',
              hashPath: '/tmp/capture.hc22000',
              canConvert: false,
            ),
          );

      expect(result.valueOrNull?.capturePath, '/tmp/capture-01.cap');
      expect(result.valueOrNull?.hasHashes, isFalse);
      expect(files.deleted, isNot(contains('/tmp/capture-01.cap')));
    });

    test('maps airmon conversion failures', () async {
      final files = FakeHcxCaptureFiles();
      final result =
          await repositoryWith(
            QueuedProcessRunner()
              ..runResults.add(failed(stderr: 'bad convert')),
            files: files,
          ).finishCapture(
            const FinishHandshakeCaptureQuery(
              backend: HandshakeBackend.airmon,
              interfaceName: '',
              pcapngPath: '/tmp/capture-01.cap',
              hashPath: '/tmp/capture.hc22000',
            ),
          );

      expect(result.errorOrNull?.code, 'airmon_conversion_failed');
      expect(files.deleted, isNot(contains('/tmp/capture-01.cap')));
    });
  });

  group('managed-mode restore', () {
    test('restores a monitor interface and reconnects it', () async {
      final runner = QueuedProcessRunner()
        ..runResults.add(ok('Interface wlan1\n\ttype monitor\n'));
      final result = await repositoryWith(runner)
          .restoreManagedInterface(const RestoreManagedInterfaceQuery('wlan1'));
      expect(result.valueOrNull?.wasMonitor, isTrue);
      expect(runner.runCalls, greaterThan(2));
      expect(runner.lastExecutable, 'nmcli');
      expect(
        runner.called('systemctl').map((call) => call.arguments).toList(),
        containsAll([
          ['stop', 'NetworkManager'],
          ['stop', 'wpa_supplicant'],
          ['start', 'NetworkManager'],
          ['start', 'wpa_supplicant'],
          ['start', 'avahi-daemon'],
        ]),
      );
    });

    test('keeps an already managed interface and reconnects it', () async {
      final repository = repositoryWith(
        QueuedProcessRunner()
          ..runResults.add(ok('Interface wlan1\n\ttype managed\n')),
      );
      final result = await repository.restoreManagedInterface(
        const RestoreManagedInterfaceQuery('wlan1'),
      );
      expect(result.valueOrNull?.wasMonitor, isFalse);
    });

    test('reports missing/unknown mode and failed mode changes', () async {
      final missing = repositoryWith(
        QueuedProcessRunner()..runResults.add(failed(stderr: 'no')),
      );
      final missingResult = await missing.restoreManagedInterface(
        const RestoreManagedInterfaceQuery('wlan1'),
      );
      expect(missingResult.errorOrNull?.code, 'interface_mode_unknown');
      expect((missingResult.errorOrNull as CouldNotExecute?)?.details, 'no');

      final unknown = repositoryWith(
        QueuedProcessRunner()..runResults.add(ok('type mesh')),
      );
      expect(
        (await unknown.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_mode_unknown',
      );

      final failedRepository = repositoryWith(
        QueuedProcessRunner()
          ..runResults.addAll([
            ok('type monitor'),
            ok(),
            ok(),
            ok(),
            ok(),
            ok(),
            failed(stderr: 'busy'),
          ]),
      );
      expect(
        (await failedRepository.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_restore_failed',
      );
    });

    test(
      'ignores missing optional tools and maps unexpected exceptions',
      () async {
        final optionalToolsMissing = QueuedProcessRunner()
          ..throwingExecutables.addAll(['nmcli', 'ip'])
          ..runResults.add(ok('type monitor'));
        final repository = repositoryWith(optionalToolsMissing);
        expect(
          (await repository.restoreManagedInterface(
            const RestoreManagedInterfaceQuery('wlan1'),
          )).valueOrNull?.wasMonitor,
          isTrue,
        );

        final throwing = repositoryWith(
          QueuedProcessRunner()..runError = StateError('boom'),
        );
        expect(
          (await throwing.restoreManagedInterface(
            const RestoreManagedInterfaceQuery('wlan1'),
          )).errorOrNull?.code,
          'interface_restore_failed',
        );
      },
    );
  });
}

HandshakeRepository repositoryWith(
  QueuedProcessRunner runner, {
  FakeHcxCaptureFiles? files,
  RecordingLogger? logger,
  IHandshakeParser parser = const HandshakeParser(),
  Duration liveHashProbeInterval = const Duration(hours: 1),
}) {
  return HandshakeRepository(
    processRunner: runner,
    captureFiles: files ?? FakeHcxCaptureFiles(),
    parser: parser,
    logger: logger,
    liveHashProbeInterval: liveHashProbeInterval,
  );
}

CommandResult ok([String stdout = '']) =>
    CommandResult(exitCode: 0, stdout: stdout, stderr: '');

CommandResult failed({String stdout = '', String stderr = 'no'}) =>
    CommandResult(exitCode: 1, stdout: stdout, stderr: stderr);

CommandResult whichResult(bool installed) => installed
    ? const CommandResult(exitCode: 0, stdout: '/usr/bin/tool', stderr: '')
    : const CommandResult(exitCode: 1, stdout: '', stderr: '');

QueuedProcessRunner detectionRunner({
  CommandResult dump = const CommandResult(
    exitCode: 0,
    stdout: 'hcxdumptool 7.0.1 (C) ZeroBeat',
    stderr: '',
  ),
  CommandResult convert = const CommandResult(
    exitCode: 0,
    stdout: 'hcxpcapngtool 7.0.1',
    stderr: '',
  ),
  bool airmon = true,
  bool airodump = true,
}) {
  return QueuedProcessRunner()
    ..runResults.addAll([
      dump,
      convert,
      whichResult(airmon),
      whichResult(airodump),
    ]);
}

final class _ThrowingParser implements IHandshakeParser {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('boom');
}
