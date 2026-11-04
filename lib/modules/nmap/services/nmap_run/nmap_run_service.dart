import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Headless Nmap orchestration: start, stream, parse, persist.
///
/// Mirrors the behavior of `NmapCubit._finish/_completeRun/_persist/_recordFor`
/// without touching the UI, so the control API can run scans while the kiosk
/// stays idle.
final class NmapRunService implements INmapRunService {
  NmapRunService({
    required INmapService service,
    required INmapReportParser reportParser,
    required INmapHistoryService historyService,
  }) : _service = service,
       _reportParser = reportParser,
       _historyService = historyService;

  final INmapService _service;
  final INmapReportParser _reportParser;
  final INmapHistoryService _historyService;

  NmapSession? _session;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  bool _isRunning = false;
  bool _cancelled = false;

  @override
  bool get isRunning => _isRunning;

  @override
  Future<RunNmapScanOutput> run(RunNmapScanInput input) async {
    if (_isRunning) {
      return const RunNmapScanFailed(CouldNotExecute('busy'));
    }

    _isRunning = true;
    _cancelled = false;
    final startedAt = DateTime.now();

    try {
      final startOutput = await _service.start(
        StartNmapScanInput(input.command),
      );

      switch (startOutput) {
        case StartNmapScanFailed(:final error):
          return RunNmapScanFailed(error);
        case StartNmapScanSuccess(:final session):
          _session = session;
          final stdoutSubscription = session.stdoutLines.listen(
            (line) => input.onLine?.call(line),
          );
          final stderrSubscription = session.stderrLines.listen(
            (line) => input.onLine?.call(line),
          );
          _stdoutSubscription = stdoutSubscription;
          _stderrSubscription = stderrSubscription;

          final exitCode = await Future.wait<void>([
            stdoutSubscription.asFuture<void>(),
            stderrSubscription.asFuture<void>(),
          ]).then((_) => session.exitCode);

          final outcome = _cancelled
              ? NmapScanOutcome.cancelled
              : exitCode == 0
              ? NmapScanOutcome.completed
              : NmapScanOutcome.failed;
          final report = outcome == NmapScanOutcome.cancelled
              ? null
              : await _parseReport(session);
          final finishedAt = DateTime.now();
          final record = _buildRecord(
            command: input.command,
            outcome: outcome,
            exitCode: exitCode,
            startedAt: startedAt,
            finishedAt: finishedAt,
            report: report,
          );

          // Best-effort persistence: a completed scan is still a valid result
          // even if the history write fails.
          try {
            await _historyService.save(SaveNmapScanInput(record));
          } on Object {
            // Un fallo de disco no invalida el escaneo.
          }

          return RunNmapScanSuccess(
            report: report,
            record: record,
            exitCode: exitCode,
          );
      }
    } on Object catch (error) {
      return RunNmapScanFailed(UnexpectedError('$error'));
    } finally {
      await _cleanup();
      _isRunning = false;
    }
  }

  @override
  void cancel() {
    final session = _session;
    if (session == null) return;
    _cancelled = true;
    session.stop();
  }

  Future<NmapScanReport?> _parseReport(NmapSession session) async {
    final xml = await session.reportXml;
    if (xml == null || xml.trim().isEmpty) return null;
    final output = _reportParser.parse(ParseNmapReportInput(xml));
    return switch (output) {
      ParseNmapReportSuccess(:final report) => report,
      ParseNmapReportFailed() => null,
    };
  }

  NmapScanRecord _buildRecord({
    required NmapCommand command,
    required NmapScanOutcome outcome,
    required int exitCode,
    required DateTime startedAt,
    required DateTime finishedAt,
    required NmapScanReport? report,
  }) {
    return NmapScanRecord(
      id: '${finishedAt.microsecondsSinceEpoch}',
      command: command.display,
      targets: command.targets,
      outcome: outcome,
      startedAt: startedAt,
      finishedAt: finishedAt,
      duration: finishedAt.difference(startedAt),
      savedAt: DateTime.now(),
      exitCode: exitCode,
    ).withReport(report);
  }

  Future<void> _cleanup() async {
    _session = null;
    final stdoutSubscription = _stdoutSubscription;
    final stderrSubscription = _stderrSubscription;
    _stdoutSubscription = null;
    _stderrSubscription = null;
    await stdoutSubscription?.cancel();
    await stderrSubscription?.cancel();
  }
}
