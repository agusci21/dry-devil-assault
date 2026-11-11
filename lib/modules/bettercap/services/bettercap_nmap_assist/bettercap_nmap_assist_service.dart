import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/i_bettercap_nmap_assist_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_input.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Implementación de [IBettercapNmapAssistService].
///
/// Nivel 1: ping sweep con resolución inversa para obtener MAC, IP y nombre.
/// Nivel 2: si quedan IPs sin nombre, un único escaneo UDP acotado de
/// NetBIOS/mDNS. Toda la ejecución y el parseo se delegan en el módulo Nmap.
final class BettercapNmapAssistService implements IBettercapNmapAssistService {
  BettercapNmapAssistService({
    required INmapCommandBuilder commandBuilder,
    required INmapService nmapService,
    required INmapReportParser reportParser,
  }) : _commandBuilder = commandBuilder,
       _nmapService = nmapService,
       _reportParser = reportParser;

  /// Tope de IPs del escaneo de nombres: mantiene el segundo paso corto en la
  /// Pi Zero 2 W.
  static const int _maxLevelTwoTargets = 16;

  static const RunNmapAssistFailed _cancelledOutput = RunNmapAssistFailed(
    CouldNotExecute('nmap_assist_cancelled'),
  );

  final INmapCommandBuilder _commandBuilder;
  final INmapService _nmapService;
  final INmapReportParser _reportParser;

  NmapSession? _session;
  Completer<void>? _cancelSignal;
  bool _running = false;
  bool _cancelled = false;

  @override
  Future<RunNmapAssistOutput> run(RunNmapAssistInput input) async {
    if (input.level <= 0 || input.subnet.trim().isEmpty) {
      return const RunNmapAssistSuccess([]);
    }
    if (_running || _session != null) {
      return const RunNmapAssistFailed(InvalidOperation('nmap_assist_busy'));
    }

    _running = true;
    _cancelled = false;
    final cancelSignal = Completer<void>();
    _cancelSignal = cancelSignal;
    try {
      final first = await _execute(_levelOneConfig(input.subnet), cancelSignal);
      if (first is _ScanCancelled) return _cancelledOutput;
      if (first is _ScanFailed) return RunNmapAssistFailed(first.error);

      final report = (first as _ScanSuccess).report;
      final suggestions = _suggestionsFrom(report);
      if (input.level < 2) return RunNmapAssistSuccess(suggestions);

      final pending = _pendingNames(report, input.unnamedIps);
      if (pending.isEmpty) return RunNmapAssistSuccess(suggestions);

      final second = await _execute(_levelTwoConfig(pending), cancelSignal);
      if (second is _ScanCancelled) return _cancelledOutput;
      // Un fallo del segundo paso no invalida lo descubierto en el primero.
      if (second is _ScanFailed) return RunNmapAssistSuccess(suggestions);

      return RunNmapAssistSuccess(
        _mergeSuggestions(
          suggestions,
          _suggestionsFrom((second as _ScanSuccess).report),
        ),
      );
    } finally {
      _running = false;
      _session = null;
      _cancelSignal = null;
      _cancelled = false;
    }
  }

  @override
  void cancel() {
    _cancelled = true;
    _session?.stop();
    final signal = _cancelSignal;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  NmapScanConfig _levelOneConfig(String subnet) {
    return NmapScanConfig(
      targets: subnet.trim(),
      technique: NmapTechnique.pingSweep,
      discoveryFlags: const {NmapDiscoveryFlag.alwaysResolve},
      maxRetries: '1',
      hostTimeout: '30s',
    );
  }

  NmapScanConfig _levelTwoConfig(List<String> targets) {
    return NmapScanConfig(
      targets: targets.join(' '),
      technique: NmapTechnique.udp,
      portPreset: NmapPortPreset.custom,
      customPorts: '137,5353',
      discoveryFlags: const {NmapDiscoveryFlag.noPing},
      customScripts: const ['nbstat', 'dns-service-discovery'],
      scriptTimeout: '5s',
      hostTimeout: '15s',
      maxRetries: '1',
    );
  }

  Future<_ScanResult> _execute(
    NmapScanConfig config,
    Completer<void> cancelSignal,
  ) async {
    try {
      final built = _commandBuilder.build(
        BuildNmapCommandInput(config: config, useSudo: false),
      );
      if (built is BuildNmapCommandFailed) return _ScanFailed(built.error);

      final started = await _nmapService.start(
        StartNmapScanInput(
          (built as BuildNmapCommandSuccess).command,
          // Guardarraíl de inactividad (2 min por defecto): el asistente
          // tampoco debe dejar nmap sin supervisión.
          inactivityTimeout: config.inactivityTimeout,
        ),
      );
      if (started is StartNmapScanFailed) return _ScanFailed(started.error);

      final session = (started as StartNmapScanSuccess).session;
      _session = session;
      if (_cancelled) {
        session.stop();
        return const _ScanCancelled();
      }

      final exitCode = await _waitForExit(session, cancelSignal);
      if (exitCode == null) return const _ScanCancelled();

      // El proceso ya terminó: no dejar una sesión viva si el operador cancela
      // mientras se lee el informe.
      if (identical(_session, session)) _session = null;

      final xml = await session.reportXml;
      if (xml == null) {
        return const _ScanFailed(CouldNotExecute('nmap_assist_report_missing'));
      }

      final parsed = _reportParser.parse(ParseNmapReportInput(xml));
      if (parsed is ParseNmapReportFailed) return _ScanFailed(parsed.error);
      return _ScanSuccess((parsed as ParseNmapReportSuccess).report);
    } catch (_) {
      return const _ScanFailed(CouldNotExecute('nmap_assist_scan_failed'));
    }
  }

  /// Espera al proceso o a la cancelación, lo que ocurra primero.
  Future<int?> _waitForExit(NmapSession session, Completer<void> cancelSignal) {
    final exited = session.exitCode.then<int?>((code) => code);
    final cancelled = cancelSignal.future.then<int?>((_) => null);
    return Future.any<int?>([exited, cancelled]);
  }

  List<NmapAssistSuggestion> _suggestionsFrom(NmapScanReport report) {
    final hosts = report.upHosts.isNotEmpty
        ? report.upHosts
        : report.visibleHosts;
    final found = <NmapAssistSuggestion>[];
    for (final host in hosts) {
      final mac = host.macAddress?.address.trim().toLowerCase() ?? '';
      if (mac.isEmpty) continue;
      final ipv4 = host.address.trim();
      // Nmap también reporta direcciones IPv6; el plan de Bettercap sólo
      // admite objetivos IPv4.
      if (!BettercapHost.isValidIpv4(ipv4)) continue;
      found.add(
        NmapAssistSuggestion(
          mac: mac,
          ipv4: ipv4,
          hostname: _firstNonEmpty(host.hostnames),
          vendor: _firstNonEmpty([host.macAddress?.vendor ?? '']),
        ),
      );
    }
    return _mergeSuggestions(const [], found);
  }

  /// IPs de [unnamedIps] que el primer escaneo no pudo nombrar, sin repetir y
  /// limitadas a 16 para mantener corto el segundo paso.
  List<String> _pendingNames(NmapScanReport report, List<String> unnamedIps) {
    final namesByIp = <String, String>{};
    for (final host in report.hosts) {
      final ip = host.address.trim();
      if (ip.isEmpty) continue;
      final hostname = _firstNonEmpty(host.hostnames);
      if (hostname != null && hostname.isNotEmpty) namesByIp[ip] = hostname;
    }

    final pending = <String>[];
    final seen = <String>{};
    for (final raw in unnamedIps) {
      final ip = raw.trim();
      if (ip.isEmpty || !seen.add(ip)) continue;
      final hostname = namesByIp[ip];
      if (hostname != null && hostname.isNotEmpty) continue;
      pending.add(ip);
      if (pending.length >= _maxLevelTwoTargets) break;
    }
    return pending;
  }

  /// Fusiona por MAC, conservando la IP conocida y prefiriendo los datos no
  /// vacíos del escaneo más reciente.
  List<NmapAssistSuggestion> _mergeSuggestions(
    Iterable<NmapAssistSuggestion> base,
    Iterable<NmapAssistSuggestion> incoming,
  ) {
    final byMac = <String, NmapAssistSuggestion>{};
    final order = <String>[];
    for (final suggestion in [...base, ...incoming]) {
      final existing = byMac[suggestion.mac];
      if (existing == null) {
        byMac[suggestion.mac] = suggestion;
        order.add(suggestion.mac);
        continue;
      }
      byMac[suggestion.mac] = NmapAssistSuggestion(
        mac: suggestion.mac,
        ipv4: existing.ipv4 ?? suggestion.ipv4,
        hostname: suggestion.hostname ?? existing.hostname,
        vendor: suggestion.vendor ?? existing.vendor,
      );
    }
    return [for (final mac in order) byMac[mac]!];
  }

  String? _firstNonEmpty(Iterable<String> values) {
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }
}

/// Resultado interno de un escaneo individual.
sealed class _ScanResult {
  const _ScanResult();
}

final class _ScanSuccess extends _ScanResult {
  const _ScanSuccess(this.report);

  final NmapScanReport report;
}

final class _ScanFailed extends _ScanResult {
  const _ScanFailed(this.error);

  final AppError error;
}

final class _ScanCancelled extends _ScanResult {
  const _ScanCancelled();
}
