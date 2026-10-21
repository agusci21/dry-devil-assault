import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';

class FakeProcessRunner implements IProcessRunner {
  FakeProcessRunner(this.results);

  final Map<String, CommandResult> results;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final key = '$executable ${arguments.join(' ')}';
    return results[key] ??
        const CommandResult(exitCode: 1, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError('start is not used by SystemInfoSource');
  }
}

CommandResult ok(String stdout) =>
    CommandResult(exitCode: 0, stdout: stdout, stderr: '');

Map<String, CommandResult> happyResults() => {
  'cat /etc/hostname': ok('my-pi'),
  'cat /etc/os-release': ok(
    'PRETTY_NAME="Raspbian GNU/Linux 12 (bookworm)"\nID=raspbian\n',
  ),
  'cat /proc/cpuinfo': ok('processor : 0\nmodel name : ARM Cortex-A53\n'),
  'cat /proc/uptime': ok('12345.67 9876.54'),
  'cat /proc/loadavg': ok('0.10 0.20 0.30 1/123 456'),
  'cat /proc/meminfo': ok(
    'MemTotal:       1024000 kB\nMemFree:         300000 kB\n'
    'MemAvailable:    400000 kB\n',
  ),
  'cat /sys/class/thermal/thermal_zone0/temp': ok('45678'),
  'hostname -I': ok('192.168.1.2 10.0.0.5'),
  'uname -r': ok('6.1.0-rpi'),
};

void main() {
  group('SystemInfoSource', () {
    test('reads and parses a full snapshot', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner(happyResults()),
      );
      final raw = await source.read();

      expect(raw.hostname, 'my-pi');
      expect(raw.osName, 'Raspbian GNU/Linux 12 (bookworm)');
      expect(raw.kernelVersion, '6.1.0-rpi');
      expect(raw.cpuModel, 'ARM Cortex-A53');
      expect(raw.uptimeSeconds, 12345.67);
      expect(raw.loadAverage1m, 0.10);
      expect(raw.loadAverage5m, 0.20);
      expect(raw.loadAverage15m, 0.30);
      expect(raw.memoryTotalKb, 1024000);
      expect(raw.memoryFreeKb, 300000);
      expect(raw.memoryAvailableKb, 400000);
      expect(raw.temperatureMilliCelsius, 45678);
      expect(raw.ipAddresses, ['192.168.1.2', '10.0.0.5']);
    });

    test('falls back to the hostname command when the file is empty', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /etc/hostname': ok(''),
          'hostname ': ok('fallback-host'),
        }),
      );
      final raw = await source.read();
      expect(raw.hostname, 'fallback-host');
    });

    test('degrades gracefully when optional sources fail', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /etc/os-release': ok('ID=raspbian\n'), // no PRETTY_NAME
          'cat /sys/class/thermal/thermal_zone0/temp': const CommandResult(
            exitCode: 1,
            stdout: '',
            stderr: '',
          ),
          'hostname -I': ok(''),
          'cat /proc/loadavg': ok('0.10'),
        }),
      );
      final raw = await source.read();

      expect(raw.osName, 'Linux');
      expect(raw.temperatureMilliCelsius, isNull);
      expect(raw.ipAddresses, isEmpty);
      expect(raw.loadAverage1m, 0.10);
      expect(raw.loadAverage5m, 0);
      expect(raw.loadAverage15m, 0);
    });

    test('handles malformed numeric and meminfo values', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /proc/uptime': ok('not-a-number'),
          'cat /proc/meminfo': ok('MemTotal:   bad kB\n'),
        }),
      );
      final raw = await source.read();

      expect(raw.uptimeSeconds, 0);
      expect(raw.memoryTotalKb, 0);
      expect(raw.memoryFreeKb, 0);
      expect(raw.memoryAvailableKb, 0);
    });

    test('parses Hardware and Model cpuinfo keys', () async {
      final hardware = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /proc/cpuinfo': ok('Hardware\t: BCM2835\n'),
        }),
      );
      expect((await hardware.read()).cpuModel, 'BCM2835');

      final model = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /proc/cpuinfo': ok('Model\t\t: Raspberry Pi Zero 2 W\n'),
        }),
      );
      expect((await model.read()).cpuModel, 'Raspberry Pi Zero 2 W');
    });

    test('returns an empty cpu model when no key matches', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /proc/cpuinfo': ok('processor : 0\nBogoMIPS : 38.40\n'),
        }),
      );
      expect((await source.read()).cpuModel, '');
    });

    test('strips single-quoted PRETTY_NAME values', () async {
      final source = SystemInfoSource(
        processRunner: FakeProcessRunner({
          ...happyResults(),
          'cat /etc/os-release': ok("PRETTY_NAME='Single Quoted'\n"),
        }),
      );
      expect((await source.read()).osName, 'Single Quoted');
    });
  });
}
