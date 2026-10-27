import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../../../core/logging/logging_test_helpers.dart';
import '../handshake_test_helpers.dart';

void main() {
  const parser = HandshakeParser();

  test('detects both tools and their version dialect', () async {
    final runner = QueuedProcessRunner()
      ..runResults.addAll(const [
        CommandResult(
          exitCode: 0,
          stdout: 'hcxdumptool 7.0.1 (C) ZeroBeat',
          stderr: '',
        ),
        CommandResult(
          exitCode: 0,
          stdout: 'hcxpcapngtool 7.0.1',
          stderr: '',
        ),
      ]);
    final repository = HandshakeRepository(
      processRunner: runner,
      captureFiles: FakeHcxCaptureFiles(),
      parser: parser,
    );
    final result = await repository.detectTools();
    expect(result.valueOrNull?.version, HcxVersion.v7);
    expect(runner.lastExecutable, 'hcxpcapngtool');
  });

  test('maps missing tools, unrecognized output and exceptions', () async {
    final missingDump = HandshakeRepository(
      processRunner: QueuedProcessRunner()
        ..runResults.add(
          const CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
        ),
      captureFiles: FakeHcxCaptureFiles(),
      parser: parser,
    );
    expect(
      (await missingDump.detectTools()).errorOrNull?.code,
      'hcxdumptool_not_found',
    );

    final missingConvert = HandshakeRepository(
      processRunner: QueuedProcessRunner()
        ..runResults.addAll(const [
          CommandResult(exitCode: 0, stdout: 'hcxdumptool 7.0.1', stderr: ''),
          CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
        ]),
      captureFiles: FakeHcxCaptureFiles(),
      parser: parser,
    );
    expect(
      (await missingConvert.detectTools()).errorOrNull?.code,
      'hcxpcapngtool_not_found',
    );

    final unknown = HandshakeRepository(
      processRunner: QueuedProcessRunner()
        ..runResults.addAll(const [
          CommandResult(exitCode: 0, stdout: 'nada', stderr: ''),
          CommandResult(exitCode: 0, stdout: 'nada', stderr: ''),
        ]),
      captureFiles: FakeHcxCaptureFiles(),
      parser: parser,
    );
    expect(
      (await unknown.detectTools()).errorOrNull?.code,
      'hcx_version_unrecognized',
    );

    final throwing = HandshakeRepository(
      processRunner: QueuedProcessRunner()..runError = StateError('boom'),
      captureFiles: FakeHcxCaptureFiles(),
      parser: parser,
    );
    expect(
      (await throwing.detectTools()).errorOrNull?.code,
      'hcx_environment_failed',
    );
  });

  group('privileges', () {
    test('returns true only for uid 0', () async {
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 0, stdout: '0\n', stderr: ''),
          ),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect((await repository.isRoot()).valueOrNull, isTrue);
    });

    test('maps command failure and exceptions', () async {
      final failed = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
          ),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await failed.isRoot()).errorOrNull?.code,
        'hcx_privilege_check_failed',
      );

      final throwing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..runError = StateError('boom'),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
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
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.addAll(const [
            CommandResult(exitCode: 0, stdout: devOutput, stderr: ''),
            CommandResult(exitCode: 0, stdout: listOutput, stderr: ''),
          ]),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      final result = await repository.listInterfaces();
      expect(result.valueOrNull!.single.monitorSupported, isTrue);
    });

    test('keeps interfaces when iw list fails', () async {
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.addAll(const [
            CommandResult(exitCode: 0, stdout: devOutput, stderr: ''),
            CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
          ]),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      final result = await repository.listInterfaces();
      expect(result.valueOrNull!.single.monitorSupported, isFalse);
    });

    test('maps iw failure and exceptions', () async {
      final failed = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
          ),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await failed.listInterfaces()).errorOrNull?.code,
        'wireless_interfaces_failed',
      );
      final throwing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..runError = StateError('boom'),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await throwing.listInterfaces()).errorOrNull?.code,
        'wireless_interfaces_failed',
      );
    });
  });

  group('scan and capture processes', () {
    test('logs optional NetworkManager failures without blocking the scan',
        () async {
      final logger = RecordingLogger();
      final runner = QueuedProcessRunner()
        ..runResults.addAll(
          List<CommandResult>.filled(
            4,
            const CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
          ),
        )
        ..startHandles.add(FakeProcessHandle());
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
        logger: logger,
      );

      final result = await repository.startScan(
        const StartHandshakeScanQuery(
          version: HcxVersion.v7,
          interfaceName: 'wlan1',
        ),
      );

      expect(result.isSuccess, isTrue);
      final warnings = logger.events('handshake.optional_command_failed');
      expect(warnings, hasLength(4));
      expect(warnings.first.level.name, 'warning');
      expect(warnings.first.data['exitCode'], 1);
    });

    test('starts rcascan through the line-buffer wrapper', () async {
      final handle = FakeProcessHandle();
      final runner = QueuedProcessRunner()..startHandles.add(handle);
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      final result = await repository.startScan(
        const StartHandshakeScanQuery(
          version: HcxVersion.v7,
          interfaceName: 'wlan1',
        ),
      );
      expect(result.valueOrNull, isA<HandshakeScanSession>());
      expect(runner.lastExecutable, 'stdbuf');
      expect(runner.lastArguments!.take(3), ['-oL', '-eL', 'hcxdumptool']);
    });

    test('maps start failures for scan and capture', () async {
      final throwing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..startError = StateError('boom'),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await throwing.startScan(
          const StartHandshakeScanQuery(
            version: HcxVersion.v6,
            interfaceName: 'wlan1',
          ),
        )).errorOrNull?.code,
        'hcx_scan_start_failed',
      );
      expect(
        (await throwing.startCapture(
          StartHandshakeCaptureQuery(
            version: HcxVersion.v6,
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
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: files,
        parser: parser,
      );
      final result = await repository.startCapture(
        StartHandshakeCaptureQuery(
          version: HcxVersion.v7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      final session = result.valueOrNull!;
      expect(session.pcapngPath, files.paths.pcapngPath);
      expect(session.hashPath, files.paths.hashPath);
      expect(runner.lastArguments, contains('--rds=4'));

      final failingFiles = FakeHcxCaptureFiles();
      final failing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..startError = StateError('boom'),
        captureFiles: failingFiles,
        parser: parser,
      );
      final failure = await failing.startCapture(
        StartHandshakeCaptureQuery(
          version: HcxVersion.v7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      expect(failure.errorOrNull?.code, 'hcx_capture_start_failed');
      expect(failingFiles.deleted, containsAll([
        failingFiles.paths.pcapngPath,
        failingFiles.paths.hashPath,
      ]));
    });

    test('maps output preparation failure', () async {
      final files = FakeHcxCaptureFiles()..prepareError = StateError('boom');
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner(),
        captureFiles: files,
        parser: parser,
      );
      final result = await repository.startCapture(
        StartHandshakeCaptureQuery(
          version: HcxVersion.v7,
          config: targetedConfig(),
          captureId: 'abc',
        ),
      );
      expect(result.errorOrNull?.code, 'hcx_output_prepare_failed');
    });
  });

  group('conversion', () {
    test('reads hashes, filters by target and removes the pcapng', () async {
      final files = FakeHcxCaptureFiles();
      files.files[files.paths.hashPath] = [
        'WPA*01*00112233445566778899aabbccddeeff*'
            'aabbccddeeff*112233445566*4d69526564***',
        '# comment',
      ];
      final runner = QueuedProcessRunner()
        ..runResults.add(
          const CommandResult(exitCode: 0, stdout: 'ok', stderr: ''),
        );
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: files,
        parser: parser,
      );
      final result = await repository.finishCapture(
        FinishHandshakeCaptureQuery(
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

    test('deletes an empty hash file when nothing was captured', () async {
      final files = FakeHcxCaptureFiles();
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 0, stdout: 'ok', stderr: ''),
          ),
        captureFiles: files,
        parser: parser,
      );
      final result = await repository.finishCapture(
        FinishHandshakeCaptureQuery(
          pcapngPath: files.paths.pcapngPath,
          hashPath: files.paths.hashPath,
        ),
      );
      expect(result.valueOrNull?.hasHashes, isFalse);
      expect(
        files.deleted,
        containsAll([files.paths.pcapngPath, files.paths.hashPath]),
      );
    });

    test('cleanup failures do not hide the conversion result', () async {
      final files = FakeHcxCaptureFiles()..deleteError = StateError('boom');
      files.files[files.paths.hashPath] = [
        'WPA*01*00112233445566778899aabbccddeeff*'
            'aabbccddeeff*112233445566*4d69526564***',
      ];
      final repository = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 0, stdout: 'ok', stderr: ''),
          ),
        captureFiles: files,
        parser: parser,
      );
      final result = await repository.finishCapture(
        FinishHandshakeCaptureQuery(
          pcapngPath: files.paths.pcapngPath,
          hashPath: files.paths.hashPath,
        ),
      );
      expect(result.valueOrNull?.hashCount, 1);
      expect(files.deleted, isEmpty);
    });

    test('maps conversion failure and exceptions, always removing pcapng',
        () async {
      final files = FakeHcxCaptureFiles();
      final failed = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 1, stdout: '', stderr: 'bad'),
          ),
        captureFiles: files,
        parser: parser,
      );
      final failedResult = await failed.finishCapture(
        FinishHandshakeCaptureQuery(
          pcapngPath: files.paths.pcapngPath,
          hashPath: files.paths.hashPath,
        ),
      );
      expect(failedResult.errorOrNull?.code, 'hcx_conversion_failed');
      expect(files.deleted, contains(files.paths.pcapngPath));

      final stdoutFiles = FakeHcxCaptureFiles();
      final stdoutFailure = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 1, stdout: 'sin hashes', stderr: ''),
          ),
        captureFiles: stdoutFiles,
        parser: parser,
      );
      expect(
        (await stdoutFailure.finishCapture(
          FinishHandshakeCaptureQuery(
            pcapngPath: stdoutFiles.paths.pcapngPath,
            hashPath: stdoutFiles.paths.hashPath,
          ),
        )).errorOrNull?.code,
        'hcx_conversion_failed',
      );

      final throwingFiles = FakeHcxCaptureFiles();
      final throwing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..runError = StateError('boom'),
        captureFiles: throwingFiles,
        parser: parser,
      );
      final throwingResult = await throwing.finishCapture(
        FinishHandshakeCaptureQuery(
          pcapngPath: throwingFiles.paths.pcapngPath,
          hashPath: throwingFiles.paths.hashPath,
        ),
      );
      expect(throwingResult.errorOrNull?.code, 'hcx_conversion_failed');
      expect(
        throwingFiles.deleted,
        contains(throwingFiles.paths.pcapngPath),
      );
    });
  });

  group('managed-mode restore', () {
    test('restores a monitor interface and reconnects it', () async {
      final runner = QueuedProcessRunner()
        ..runResults.add(
          const CommandResult(
            exitCode: 0,
            stdout: 'Interface wlan1\n\ttype monitor\n',
            stderr: '',
          ),
        );
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      final result = await repository.restoreManagedInterface(
        const RestoreManagedInterfaceQuery('wlan1'),
      );
      expect(result.valueOrNull?.wasMonitor, isTrue);
      expect(runner.runCalls, greaterThan(2));
      expect(runner.lastExecutable, 'nmcli');
    });

    test('keeps an already managed interface and reconnects it', () async {
      final runner = QueuedProcessRunner()
        ..runResults.add(
          const CommandResult(
            exitCode: 0,
            stdout: 'Interface wlan1\n\ttype managed\n',
            stderr: '',
          ),
        );
      final repository = HandshakeRepository(
        processRunner: runner,
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      final result = await repository.restoreManagedInterface(
        const RestoreManagedInterfaceQuery('wlan1'),
      );
      expect(result.valueOrNull?.wasMonitor, isFalse);
    });

    test('reports missing/unknown mode and failed mode changes', () async {
      final missing = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(exitCode: 1, stdout: '', stderr: 'no'),
          ),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await missing.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_mode_unknown',
      );

      final unknown = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.add(
            const CommandResult(
              exitCode: 0,
              stdout: 'type mesh',
              stderr: '',
            ),
          ),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await unknown.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_mode_unknown',
      );

      final failed = HandshakeRepository(
        processRunner: QueuedProcessRunner()
          ..runResults.addAll(const [
            CommandResult(
              exitCode: 0,
              stdout: 'type monitor',
              stderr: '',
            ),
            CommandResult(exitCode: 0, stdout: '', stderr: ''),
            CommandResult(exitCode: 1, stdout: '', stderr: 'busy'),
          ]),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await failed.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_restore_failed',
      );
    });

    test('ignores missing optional tools and maps unexpected exceptions',
        () async {
      final optionalToolsMissing = QueuedProcessRunner()
        ..throwingExecutables.addAll(['nmcli', 'ip'])
        ..runResults.add(
          const CommandResult(
            exitCode: 0,
            stdout: 'type monitor',
            stderr: '',
          ),
        );
      final repository = HandshakeRepository(
        processRunner: optionalToolsMissing,
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await repository.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).valueOrNull?.wasMonitor,
        isTrue,
      );

      final throwing = HandshakeRepository(
        processRunner: QueuedProcessRunner()..runError = StateError('boom'),
        captureFiles: FakeHcxCaptureFiles(),
        parser: parser,
      );
      expect(
        (await throwing.restoreManagedInterface(
          const RestoreManagedInterfaceQuery('wlan1'),
        )).errorOrNull?.code,
        'interface_restore_failed',
      );
    });
  });
}
