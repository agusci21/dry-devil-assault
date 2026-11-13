import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/repositories/software/software_repository.dart';

import '../software_test_helpers.dart';

void main() {
  test('probes every tool and reads its version', () async {
    final runner = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'nmap': [
          const CommandResult(
            exitCode: 0,
            stdout: 'Nmap version 7.95\n',
            stderr: '',
          ),
        ],
        'hashcat': [
          const CommandResult(exitCode: 0, stdout: '6.2.6\n', stderr: ''),
        ],
        'hcxdumptool': [
          const CommandResult(
            exitCode: 0,
            stdout: 'hcxdumptool 7.1.2\n',
            stderr: '',
          ),
        ],
        'hcxpcapngtool': [
          const CommandResult(
            exitCode: 0,
            stdout: 'hcxpcapngtool 7.1.2\n',
            stderr: '',
          ),
        ],
        'iw': [
          const CommandResult(
            exitCode: 0,
            stdout: 'iw version 6.7\n',
            stderr: '',
          ),
        ],
        'bettercap': [
          const CommandResult(
            exitCode: 0,
            stdout: 'bettercap 2.32\n',
            stderr: '',
          ),
        ],
      });
    final report = await SoftwareRepository(processRunner: runner).check();
    expect(report.valueOrNull!.allInstalled, isTrue);
    expect(
      report.valueOrNull!.tool(SoftwareToolId.nmap)?.version,
      'Nmap version 7.95',
    );
    expect(
      report.valueOrNull!.tool(SoftwareToolId.bettercap)?.version,
      'bettercap 2.32',
    );
    expect(runner.calls, hasLength(SoftwareToolId.values.length));
  });

  test('missing tools are reported instead of failing the check', () async {
    final runner = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'nmap': [StateError('missing')],
        'hashcat': [StateError('missing')],
        'hcxdumptool': [StateError('missing')],
        'hcxpcapngtool': [StateError('missing')],
      });
    final report = await SoftwareRepository(processRunner: runner).check();
    expect(report.valueOrNull!.missing, hasLength(2));
    expect(report.valueOrNull!.optionalMissing, hasLength(2));
    expect(report.valueOrNull!.tool(SoftwareToolId.nmap)?.version, isNull);
    // iw has no queued result, so the default success is treated as installed
    // but without a parsed version.
    expect(report.valueOrNull!.tool(SoftwareToolId.iw)?.installed, isTrue);
  });

  test(
    'reports a tool with a non-zero exit and no output as missing',
    () async {
      final runner = QueuedSoftwareProcessRunner()
        ..results.addAll({
          'nmap': [const CommandResult(exitCode: 1, stdout: '', stderr: '')],
        });

      final report = await SoftwareRepository(processRunner: runner).check();

      expect(report.valueOrNull!.tool(SoftwareToolId.nmap)?.installed, isFalse);
    },
  );

  test('installs missing packages as root and rechecks', () async {
    final runner = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'nmap': [
          const CommandResult(
            exitCode: 0,
            stdout: 'Nmap version 7.95',
            stderr: '',
          ),
        ],
        'id': [const CommandResult(exitCode: 0, stdout: '0\n', stderr: '')],
        'apt-get': [
          const CommandResult(exitCode: 0, stdout: '', stderr: ''),
          const CommandResult(exitCode: 0, stdout: '', stderr: ''),
        ],
      });
    final result = await SoftwareRepository(processRunner: runner)
        .install(const InstallSoftwareQuery(['nmap', 'nmap', 'hcxtools']));
    expect(result.valueOrNull!.allInstalled, isTrue);
    final installCall = runner.calls.firstWhere(
      (call) => call.arguments.contains('install'),
    );
    expect(installCall.executable, 'apt-get');
    expect(installCall.arguments, [
      'install',
      '-y',
      '--no-install-recommends',
      'hcxtools',
      'nmap',
    ]);
  });

  test('uses sudo -n when the app is not root', () async {
    final runner = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'id': [const CommandResult(exitCode: 0, stdout: '1000\n', stderr: '')],
        'sudo': [
          const CommandResult(exitCode: 0, stdout: '', stderr: ''),
          const CommandResult(exitCode: 0, stdout: '', stderr: ''),
        ],
      });
    final result = await SoftwareRepository(processRunner: runner)
        .install(const InstallSoftwareQuery(['hashcat']));
    expect(result.isSuccess, isTrue);
    final installCall = runner.calls.firstWhere(
      (call) => call.arguments.contains('install'),
    );
    expect(installCall.executable, 'sudo');
    expect(installCall.arguments.take(4), ['-n', 'apt-get', 'install', '-y']);
  });

  test(
    'continues when apt-get update fails and reports install errors',
    () async {
      final updated = QueuedSoftwareProcessRunner()
        ..results.addAll({
          'id': [const CommandResult(exitCode: 0, stdout: '0', stderr: '')],
          'apt-get': [
            const CommandResult(exitCode: 1, stdout: '', stderr: 'update'),
            const CommandResult(exitCode: 0, stdout: '', stderr: ''),
          ],
        });
      expect(
        (await SoftwareRepository(processRunner: updated)
                .install(const InstallSoftwareQuery(['nmap'])))
            .isSuccess,
        isTrue,
      );

      final failed = QueuedSoftwareProcessRunner()
        ..results.addAll({
          'id': [const CommandResult(exitCode: 0, stdout: '0', stderr: '')],
          'apt-get': [
            const CommandResult(exitCode: 0, stdout: '', stderr: ''),
            CommandResult(
              exitCode: 1,
              stdout: 'stdout detail',
              stderr: 'x'.padRight(500, 'x'),
            ),
          ],
        });
      final failure = await SoftwareRepository(processRunner: failed)
          .install(const InstallSoftwareQuery(['nmap']));
      expect(failure.errorOrNull?.code, 'software_install_failed');
      expect(failure.errorOrNull?.message.length, lessThan(500));

      final short = QueuedSoftwareProcessRunner()
        ..results.addAll({
          'id': [const CommandResult(exitCode: 0, stdout: '0', stderr: '')],
          'apt-get': [
            const CommandResult(exitCode: 0, stdout: '', stderr: ''),
            const CommandResult(exitCode: 1, stdout: 'short', stderr: ''),
          ],
        });
      final shortFailure = await SoftwareRepository(processRunner: short)
          .install(const InstallSoftwareQuery(['nmap']));
      expect(shortFailure.errorOrNull?.code, 'software_install_failed');
    },
  );

  test('maps privilege and unexpected installation failures', () async {
    final privilege = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'id': [const CommandResult(exitCode: 1, stdout: '', stderr: 'no')],
      });
    expect(
      (await SoftwareRepository(processRunner: privilege)
              .install(const InstallSoftwareQuery(['nmap'])))
          .errorOrNull
          ?.code,
      'software_privilege_check_failed',
    );

    final throwingId = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'id': [StateError('boom')],
      });
    expect(
      (await SoftwareRepository(processRunner: throwingId)
              .install(const InstallSoftwareQuery(['nmap'])))
          .errorOrNull
          ?.code,
      'software_privilege_check_failed',
    );

    final throwingApt = QueuedSoftwareProcessRunner()
      ..results.addAll({
        'id': [const CommandResult(exitCode: 0, stdout: '0', stderr: '')],
        'apt-get': [StateError('boom')],
      });
    expect(
      (await SoftwareRepository(processRunner: throwingApt)
              .install(const InstallSoftwareQuery(['nmap'])))
          .errorOrNull
          ?.code,
      'software_install_failed',
    );
  });

  test('install with no packages only rechecks', () async {
    final runner = QueuedSoftwareProcessRunner();
    final result = await SoftwareRepository(processRunner: runner)
        .install(const InstallSoftwareQuery([]));
    expect(result.isSuccess, isTrue);
    expect(runner.calls.where((call) => call.executable == 'apt-get'), isEmpty);
    expect(runner.calls, hasLength(SoftwareToolId.values.length));
  });
}
