import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/system_info_source/i_system_info_source.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_raw.dart';
import 'package:dry_devil/modules/home/repositories/system_info/i_system_info_repository.dart';
import 'package:dry_devil/modules/home/repositories/system_info/query/get_system_info_query.dart';

/// `ISystemInfoRepository` implementation.
///
/// Maps the raw OS snapshot (`SystemInfoRaw`) into the domain `SystemInfo`
/// entity at the data boundary.
final class SystemInfoRepository implements ISystemInfoRepository {
  SystemInfoRepository({
    required ISystemInfoSource source,
    IAppLogger? logger,
  }) : _source = source,
       _logger = logger ?? const NoopAppLogger();

  final ISystemInfoSource _source;
  final IAppLogger _logger;

  @override
  Future<Result<SystemInfo>> getSystemInfo(GetSystemInfoQuery query) async {
    try {
      final raw = await _source.read();
      return Success(_toEntity(raw));
    } catch (error) {
      final failure = CouldNotExecute(
        'system_info_read_failed',
        details: '$error',
      );
      _logger.error(
        'system_info.read_failed',
        failure.message,
        data: <String, Object?>{'code': failure.code},
      );
      return Failure(failure);
    }
  }

  SystemInfo _toEntity(SystemInfoRaw raw) {
    return SystemInfo(
      hostname: raw.hostname,
      osName: raw.osName,
      kernelVersion: raw.kernelVersion,
      cpuModel: raw.cpuModel,
      uptimeSeconds: raw.uptimeSeconds.round(),
      loadAverage1m: raw.loadAverage1m,
      loadAverage5m: raw.loadAverage5m,
      loadAverage15m: raw.loadAverage15m,
      memoryTotalBytes: raw.memoryTotalKb * 1024,
      memoryFreeBytes: raw.memoryFreeKb * 1024,
      memoryAvailableBytes: raw.memoryAvailableKb * 1024,
      temperatureCelsius: raw.temperatureMilliCelsius == null
          ? null
          : raw.temperatureMilliCelsius! / 1000.0,
      ipAddresses: raw.ipAddresses,
    );
  }
}
