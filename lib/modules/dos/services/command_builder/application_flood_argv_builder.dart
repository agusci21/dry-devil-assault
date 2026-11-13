import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/services/command_builder/dos_argv_support.dart';
import 'package:dry_devil/modules/dos/services/command_builder/i_dos_argv_builder.dart';

/// Builds L7 HTTP flood and slow-request invocations.
///
/// The URL is composed from the structured target + port + path; the scheme
/// comes from the `tls` parameter (`http` by default, `https` when true). No
/// free-text URL is accepted, which keeps the argv allowlisted and
/// touch-friendly. The argv is never run through a shell, so no quoting or
/// escaping is applied to the composed URL.
final class ApplicationFloodArgvBuilder implements IDosArgvBuilder {
  const ApplicationFloodArgvBuilder();

  @override
  Result<List<String>> build(DosRunConfig config) {
    return switch (config.techniqueId) {
      'http_flood' => _siege(config),
      'slowloris' => _slow(config, '-H'),
      'slow_read' => _slow(config, '-X'),
      'slow_post' => _slow(config, '-B'),
      _ => DosArgvSupport.invalid('technique'),
    };
  }

  Result<List<String>> _siege(DosRunConfig config) {
    // The `tls` flag decides the scheme inside the helper; the URL stays a
    // single argv entry and is never shell-interpreted.
    final resolved = DosArgvSupport.httpUrlFromConfig(config);
    if (resolved.invalidField != null) {
      return DosArgvSupport.invalid(resolved.invalidField!);
    }

    final concurrency = DosArgvSupport.intParam(
      config,
      'concurrency',
      fallback: 10,
    );
    if (!DosArgvSupport.inRange(concurrency, min: 1, max: 1000)) {
      return DosArgvSupport.invalid('concurrency');
    }

    final duration = DosArgvSupport.intParam(config, 'duration', fallback: 30);
    if (!DosArgvSupport.inRange(duration, min: 1, max: 86400)) {
      return DosArgvSupport.invalid('duration');
    }

    return Success<List<String>>([
      'siege',
      '-c',
      '$concurrency',
      '-t',
      '${duration}S',
      '-b',
      resolved.url!,
    ]);
  }

  Result<List<String>> _slow(DosRunConfig config, String modeFlag) {
    // Same URL resolution as siege: `tls` picks http/https, no shell involved.
    final resolved = DosArgvSupport.httpUrlFromConfig(config);
    if (resolved.invalidField != null) {
      return DosArgvSupport.invalid(resolved.invalidField!);
    }

    final concurrency = DosArgvSupport.intParam(
      config,
      'concurrency',
      fallback: 10,
    );
    if (!DosArgvSupport.inRange(concurrency, min: 1, max: 10000)) {
      return DosArgvSupport.invalid('concurrency');
    }

    final rate = DosArgvSupport.intParam(config, 'rate', fallback: 100);
    if (!DosArgvSupport.inRange(rate, min: 1, max: 10000)) {
      return DosArgvSupport.invalid('rate');
    }

    final interval = DosArgvSupport.intParam(config, 'interval', fallback: 10);
    if (!DosArgvSupport.inRange(interval, min: 1, max: 300)) {
      return DosArgvSupport.invalid('interval');
    }

    final duration = DosArgvSupport.intParam(config, 'duration', fallback: 30);
    if (!DosArgvSupport.inRange(duration, min: 1, max: 86400)) {
      return DosArgvSupport.invalid('duration');
    }

    return Success<List<String>>([
      'slowhttptest',
      modeFlag,
      '-c',
      '$concurrency',
      '-r',
      '$rate',
      '-i',
      '$interval',
      '-l',
      '$duration',
      '-u',
      resolved.url!,
    ]);
  }
}
