import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_raw.dart';

/// `ISystemInfoSource` implementation that reads Linux pseudo-files
/// (`/proc`, `/sys`) and a couple of host utilities through [IProcessRunner].
///
/// All reads are defensive: a failed or malformed read degrades to an empty
/// value instead of throwing, so a single unavailable source never breaks the
/// whole snapshot.
final class SystemInfoSource implements ISystemInfoSource {
  SystemInfoSource({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  final IProcessRunner _processRunner;

  @override
  Future<SystemInfoRaw> read() async {
    final hostnameFile = await _readFile('/etc/hostname');
    final hostname = hostnameFile.isNotEmpty
        ? hostnameFile
        : await _run('hostname', const []);
    final osRelease = await _readFile('/etc/os-release');
    final cpuInfo = await _readFile('/proc/cpuinfo');
    final uptime = await _readFile('/proc/uptime');
    final loadavg = await _readFile('/proc/loadavg');
    final meminfo = await _readFile('/proc/meminfo');
    final thermal = await _readFile('/sys/class/thermal/thermal_zone0/temp');
    final ipLine = await _run('hostname', const ['-I']);

    final loadTokens = _split(loadavg);

    return SystemInfoRaw(
      hostname: hostname,
      osName: _extractKeyValue(osRelease, 'PRETTY_NAME') ?? 'Linux',
      kernelVersion: await _run('uname', const ['-r']),
      cpuModel: _extractCpuModel(cpuInfo),
      uptimeSeconds: _parseDouble(_firstToken(uptime)),
      loadAverage1m: _parseDouble(loadTokens.isEmpty ? '' : loadTokens[0]),
      loadAverage5m: _parseDouble(loadTokens.length < 2 ? '' : loadTokens[1]),
      loadAverage15m: _parseDouble(loadTokens.length < 3 ? '' : loadTokens[2]),
      memoryTotalKb: _extractKb(meminfo, 'MemTotal'),
      memoryFreeKb: _extractKb(meminfo, 'MemFree'),
      memoryAvailableKb: _extractKb(meminfo, 'MemAvailable'),
      temperatureMilliCelsius: _parseIntOrNull(thermal.trim()),
      ipAddresses: _split(ipLine),
    );
  }

  Future<String> _readFile(String path) => _run('cat', [path]);

  Future<String> _run(String executable, List<String> arguments) async {
    final result = await _processRunner.run(executable, arguments);
    return result.isSuccess ? result.stdoutTrimmed : '';
  }

  List<String> _split(String value) =>
      value.trim().isEmpty ? const [] : value.trim().split(RegExp(r'\s+'));

  String _firstToken(String value) {
    final tokens = _split(value);
    return tokens.isEmpty ? '' : tokens.first;
  }

  double _parseDouble(String value) => double.tryParse(value.trim()) ?? 0;

  int? _parseIntOrNull(String value) => int.tryParse(value.trim());

  int _extractKb(String meminfo, String key) {
    for (final line in meminfo.split('\n')) {
      if (!line.startsWith('$key:')) continue;
      final tokens = line.split(RegExp(r'\s+'));
      // Expected shape: "MemTotal:       1024000 kB"
      return tokens.length >= 2 ? _parseIntOrNull(tokens[1]) ?? 0 : 0;
    }
    return 0;
  }

  String? _extractKeyValue(String content, String key) {
    for (final line in content.split('\n')) {
      final index = line.indexOf('=');
      if (index <= 0) continue;
      if (line.substring(0, index).trim() != key) continue;
      var value = line.substring(index + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      return value;
    }
    return null;
  }

  String _extractCpuModel(String cpuInfo) {
    for (final line in cpuInfo.split('\n')) {
      final index = line.indexOf(':');
      if (index <= 0) continue;
      final key = line.substring(0, index).trim().toLowerCase();
      if (key == 'model name' || key == 'hardware' || key == 'model') {
        return line.substring(index + 1).trim();
      }
    }
    return '';
  }
}
