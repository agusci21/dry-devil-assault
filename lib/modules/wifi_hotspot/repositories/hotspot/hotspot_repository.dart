import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hotspot/i_hotspot_runtime_file.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/storage/i_hotspot_store.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/i_hotspot_repository.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_config_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_status_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/save_hotspot_config_command.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/set_hotspot_enabled_query.dart';

/// `IHotspotRepository` over Hive, the runtime env file and `systemctl`.
///
/// Turning the hotspot on uses `restart` (stop+start, equivalent to `start`
/// when the unit is inactive) so a unit left `active` with dead processes can
/// be recovered; turning it off uses `stop`. The hotspot is on demand and must
/// never be enabled at boot.
final class HotspotRepository implements IHotspotRepository {
  HotspotRepository({
    required IHotspotStore store,
    required IProcessRunner processRunner,
    required IHotspotRuntimeFile runtimeFile,
  }) : _store = store,
       _processRunner = processRunner,
       _runtimeFile = runtimeFile;

  static const String executable = 'systemctl';
  static const String statusExecutable = '/usr/local/sbin/dry-devil-hotspot';
  static const String sshUnitName = 'ssh';
  static const String statusErrorCode = 'hotspot_status_failed';
  static const String toggleErrorCode = 'hotspot_toggle_failed';
  static const String configErrorCode = 'hotspot_config_failed';

  /// `systemctl is-active` exit code for a unit that is not running.
  static const int inactiveExitCode = 3;

  final IHotspotStore _store;
  final IProcessRunner _processRunner;
  final IHotspotRuntimeFile _runtimeFile;

  @override
  Future<Result<HotspotConfig>> readConfig(ReadHotspotConfigQuery query) async {
    try {
      final raw = await _store.read();
      return Success<HotspotConfig>(HotspotConfig.fromMap(raw));
    } catch (error) {
      return Failure<HotspotConfig>(
        CouldNotExecute(configErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<HotspotConfig>> saveConfig(
    SaveHotspotConfigCommand command,
  ) async {
    try {
      await _store.write(command.config.toMap());
      return Success<HotspotConfig>(command.config);
    } catch (error) {
      return Failure<HotspotConfig>(
        CouldNotExecute(configErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<HotspotStatus>> readStatus(ReadHotspotStatusQuery query) async {
    final configResult = await readConfig(const ReadHotspotConfigQuery());
    if (configResult.isFailure) {
      return Failure<HotspotStatus>(
        CouldNotExecute(
          statusErrorCode,
          details: configResult.errorOrNull?.message,
        ),
      );
    }

    final runningResult = await _isActive(HotspotStatus.unitName);
    if (runningResult.isFailure) {
      return Failure<HotspotStatus>(runningResult.errorOrNull!);
    }

    // `systemctl is-active` alone can report `active` for a `Type=oneshot`
    // unit whose hostapd/dnsmasq processes already died, so a positive verdict
    // is contrasted against the real PIDs.
    final systemdRunning = runningResult.valueOrNull ?? false;
    final running = systemdRunning ? await _isRuntimeAlive() : systemdRunning;

    final sshResult = await _isActive(sshUnitName);
    final hasSsh = sshResult.isSuccess && (sshResult.valueOrNull ?? false);

    return Success<HotspotStatus>(
      HotspotStatus(
        running: running,
        config: configResult.valueOrNull!,
        hasSsh: hasSsh,
      ),
    );
  }

  @override
  Future<Result<HotspotStatus>> setEnabled(SetHotspotEnabledQuery query) async {
    final configResult = await readConfig(const ReadHotspotConfigQuery());
    if (configResult.isFailure) {
      return Failure<HotspotStatus>(configResult.errorOrNull!);
    }

    final updated = configResult.valueOrNull!.copyWith(enabled: query.enabled);

    if (query.enabled) {
      try {
        await _runtimeFile.write(_runtimeValues(updated));
      } catch (error) {
        return Failure<HotspotStatus>(
          CouldNotExecute(configErrorCode, details: '$error'),
        );
      }
    }

    try {
      final result = await _processRunner.run(executable, <String>[
        query.enabled ? 'restart' : 'stop',
        HotspotStatus.unitName,
      ]);
      if (!result.isSuccess) {
        return Failure<HotspotStatus>(
          CouldNotExecute(toggleErrorCode, details: _details(result)),
        );
      }
    } catch (error) {
      return Failure<HotspotStatus>(
        CouldNotExecute(toggleErrorCode, details: '$error'),
      );
    }

    try {
      await _store.write(updated.toMap());
    } catch (error) {
      return Failure<HotspotStatus>(
        CouldNotExecute(configErrorCode, details: '$error'),
      );
    }

    return readStatus(const ReadHotspotStatusQuery());
  }

  /// Runs `systemctl is-active --quiet` and normalizes its exit code.
  ///
  /// Exit code 3 means "inactive"; any other non-zero code is a real failure.
  Future<Result<bool>> _isActive(String unit) async {
    try {
      final result = await _processRunner.run(executable, <String>[
        'is-active',
        '--quiet',
        unit,
      ]);
      if (result.isSuccess) return const Success<bool>(true);
      if (result.exitCode == inactiveExitCode) {
        return const Success<bool>(false);
      }
      return Failure<bool>(
        CouldNotExecute(statusErrorCode, details: _details(result)),
      );
    } catch (error) {
      return Failure<bool>(CouldNotExecute(statusErrorCode, details: '$error'));
    }
  }

  /// Confirms the systemd verdict against the real hotspot processes.
  ///
  /// `dry-devil-hotspot.service` is `Type=oneshot` with `RemainAfterExit=yes`,
  /// so `systemctl is-active` may report `active` while `hostapd`/`dnsmasq`
  /// are down. `/usr/local/sbin/dry-devil-hotspot status` validates the live
  /// PIDs and returns:
  ///
  /// * exit `0` → the hotspot is running (`true`);
  /// * exit `1` → no live process (`false`);
  /// * any other exit code → keep the systemd verdict (`true`);
  /// * thrown error (script missing on desktop/CI) → keep `true`.
  ///
  /// This helper never throws and never uses exceptions for control flow.
  Future<bool> _isRuntimeAlive() async {
    try {
      final result = await _processRunner.run(statusExecutable, const <String>[
        'status',
      ]);
      if (result.isSuccess) return true;
      if (result.exitCode == 1) return false;
      return true;
    } catch (_) {
      return true;
    }
  }

  static Map<String, String> _runtimeValues(HotspotConfig config) {
    return <String, String>{
      'SSID': config.ssid,
      'PASSWORD': config.password,
      'HIDDEN': config.hidden ? '1' : '0',
      'CHANNEL': '${config.channel}',
      'IFACE': config.interfaceName,
    };
  }

  /// Error detail: trimmed stderr when present, otherwise the exit code.
  static String _details(CommandResult result) {
    if (result.stderrTrimmed.isEmpty) {
      return 'exit_code=${result.exitCode}';
    }
    return result.stderrTrimmed;
  }
}
