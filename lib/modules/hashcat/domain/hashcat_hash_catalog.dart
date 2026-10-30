import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_effort_profile.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_hash_source.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_rule.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// Estado de una captura dentro de la vista "Hashes".
enum HashcatCaptureStatus {
  cracked(label: 'Crackeado'),
  inProgress(label: 'En curso'),
  paused(label: 'Pausado'),
  unsuccessful(label: 'Sin éxito'),
  untried(label: 'Sin probar');

  const HashcatCaptureStatus({required this.label});

  final String label;
}

/// Resultado de un intento de cracking.
enum HashcatAttemptOutcome {
  cracked(label: 'Crackeado'),
  exhausted(label: 'Agotado'),
  stopped(label: 'Detenido'),
  failed(label: 'Falló'),
  paused(label: 'Pausado'),
  running(label: 'En curso'),
  queued(label: 'En cola');

  const HashcatAttemptOutcome({required this.label});

  final String label;
}

/// Un intento de cracking de una captura.
final class HashcatHashAttempt extends Equatable {
  const HashcatHashAttempt({
    required this.jobId,
    required this.date,
    required this.wordlistLabel,
    required this.wordlistSource,
    required this.ruleLabels,
    required this.profileLabel,
    required this.outcome,
    required this.recoveredHashes,
    required this.findings,
    required this.deviceName,
  });

  final String jobId;

  /// `finishedAt` del job, o `startedAt`, o `createdAt`.
  final DateTime? date;

  final String wordlistLabel;
  final HashcatWordlistSource wordlistSource;
  final List<String> ruleLabels;
  final String profileLabel;
  final HashcatAttemptOutcome outcome;
  final int recoveredHashes;
  final List<HashcatFinding> findings;
  final String deviceName;

  /// Indica que el intento recuperó al menos una contraseña.
  bool get isSuccessful => findings.isNotEmpty || recoveredHashes > 0;

  @override
  List<Object?> get props => [
    jobId,
    date,
    wordlistLabel,
    wordlistSource,
    ruleLabels,
    profileLabel,
    outcome,
    recoveredHashes,
    findings,
    deviceName,
  ];
}

/// Una captura de hashes con todos sus intentos.
final class HashcatCapturedHash extends Equatable {
  const HashcatCapturedHash({
    required this.hashPath,
    required this.ssid,
    required this.bssid,
    required this.captureAt,
    required this.hashCount,
    required this.networks,
    required this.channel,
    required this.attempts,
    required this.status,
    required this.findings,
  });

  final String hashPath;
  final String? ssid;
  final String? bssid;
  final DateTime? captureAt;
  final int hashCount;
  final List<HandshakeNetwork> networks;
  final int? channel;

  /// Intentos ordenados por fecha descendente.
  final List<HashcatHashAttempt> attempts;
  final HashcatCaptureStatus status;

  /// Hallazgos únicos de todos los intentos.
  final List<HashcatFinding> findings;

  /// Hashes recuperados: hallazgos únicos o el máximo declarado por los jobs.
  int get recoveredCount {
    if (findings.isNotEmpty) return findings.length;
    var max = 0;
    for (final attempt in attempts) {
      if (attempt.recoveredHashes > max) max = attempt.recoveredHashes;
    }
    return max;
  }

  /// Intento más reciente, o `null` si la captura aún no se probó.
  HashcatHashAttempt? get lastAttempt {
    HashcatHashAttempt? latest;
    for (final attempt in attempts) {
      final date = attempt.date;
      if (date == null) continue;
      final latestDate = latest?.date;
      if (latestDate == null || date.isAfter(latestDate)) latest = attempt;
    }
    return latest ?? (attempts.isEmpty ? null : attempts.first);
  }

  bool get isCracked => status == HashcatCaptureStatus.cracked;

  bool get isInProgress => status == HashcatCaptureStatus.inProgress;

  @override
  List<Object?> get props => [
    hashPath,
    ssid,
    bssid,
    captureAt,
    hashCount,
    networks,
    channel,
    attempts,
    status,
    findings,
  ];
}

/// Catálogo derivado de la vista "Hashes".
final class HashcatHashCatalog extends Equatable {
  const HashcatHashCatalog({
    required this.captures,
    required this.totalHashes,
    required this.crackedCaptures,
    required this.pendingCaptures,
    required this.totalAttempts,
    required this.recoveredHashes,
  });

  const HashcatHashCatalog.empty()
    : captures = const [],
      totalHashes = 0,
      crackedCaptures = 0,
      pendingCaptures = 0,
      totalAttempts = 0,
      recoveredHashes = 0;

  final List<HashcatCapturedHash> captures;
  final int totalHashes;
  final int crackedCaptures;
  final int pendingCaptures;
  final int totalAttempts;
  final int recoveredHashes;

  bool get isEmpty => captures.isEmpty;

  /// Agrupa fuentes y jobs por [HashcatHashSource.hashPath].
  static HashcatHashCatalog build({
    required List<HashcatHashSource> sources,
    required List<HashcatJob> jobs,
  }) {
    final sourceByPath = <String, HashcatHashSource>{};
    for (final source in sources) {
      final path = source.hashPath?.trim() ?? '';
      if (path.isEmpty) continue;
      sourceByPath.putIfAbsent(path, () => source);
    }

    final jobsByPath = <String, List<HashcatJob>>{};
    for (final job in jobs) {
      final path = job.hashPath.trim();
      if (path.isEmpty) continue;
      jobsByPath.putIfAbsent(path, () => <HashcatJob>[]).add(job);
    }

    final paths = <String>{...sourceByPath.keys, ...jobsByPath.keys};
    final captures = <HashcatCapturedHash>[];
    for (final path in paths) {
      final source = sourceByPath[path];
      final group = jobsByPath[path] ?? const <HashcatJob>[];
      captures.add(_capture(path, source, group));
    }

    captures.sort(_compareCaptures);

    var totalHashes = 0;
    var crackedCaptures = 0;
    var totalAttempts = 0;
    var recoveredHashes = 0;
    for (final capture in captures) {
      totalHashes += capture.hashCount;
      if (capture.isCracked) crackedCaptures++;
      totalAttempts += capture.attempts.length;
      recoveredHashes += capture.recoveredCount;
    }

    return HashcatHashCatalog(
      captures: List.unmodifiable(captures),
      totalHashes: totalHashes,
      crackedCaptures: crackedCaptures,
      pendingCaptures: captures.length - crackedCaptures,
      totalAttempts: totalAttempts,
      recoveredHashes: recoveredHashes,
    );
  }

  static HashcatCapturedHash _capture(
    String hashPath,
    HashcatHashSource? source,
    List<HashcatJob> jobs,
  ) {
    final attempts = <HashcatHashAttempt>[for (final job in jobs) _attempt(job)]
      ..sort(_compareAttempts);

    final representative = _latestJob(jobs);
    final ssid = source?.ssid ?? _fallbackSsid(representative);
    final captureAt = source?.captureAt ?? _oldestAttemptDate(attempts);
    final hashCount = source?.hashCount ?? representative?.totalHashes ?? 0;
    final findings = _mergeFindings(attempts);

    return HashcatCapturedHash(
      hashPath: hashPath,
      ssid: ssid,
      bssid: source?.resolvedBssid,
      captureAt: captureAt,
      hashCount: hashCount,
      networks: source?.networks ?? const [],
      channel: source?.channel,
      attempts: List.unmodifiable(attempts),
      status: _captureStatus(attempts),
      findings: List.unmodifiable(findings),
    );
  }

  static HashcatHashAttempt _attempt(HashcatJob job) {
    final findings = List<HashcatFinding>.unmodifiable(job.findings);
    return HashcatHashAttempt(
      jobId: job.id,
      date: _jobDate(job),
      wordlistLabel: _wordlistLabel(job),
      wordlistSource: job.wordlistSource,
      ruleLabels: List.unmodifiable([
        for (final id in job.ruleIds) HashcatRuleCatalog.byId(id)?.label ?? id,
      ]),
      profileLabel: HashcatEffortProfile.fromId(job.profileId).label,
      outcome: _outcome(job),
      recoveredHashes: job.recoveredHashes,
      findings: findings,
      deviceName: job.deviceName,
    );
  }

  static HashcatAttemptOutcome _outcome(HashcatJob job) {
    return switch (job.status) {
      HashcatJobStatus.running => HashcatAttemptOutcome.running,
      HashcatJobStatus.queued => HashcatAttemptOutcome.queued,
      HashcatJobStatus.paused ||
      HashcatJobStatus.pausedThermal => HashcatAttemptOutcome.paused,
      HashcatJobStatus.stopped => HashcatAttemptOutcome.stopped,
      HashcatJobStatus.failed => HashcatAttemptOutcome.failed,
      HashcatJobStatus.exhausted => HashcatAttemptOutcome.exhausted,
      HashcatJobStatus.completed =>
        job.findings.isNotEmpty || job.recoveredHashes > 0
            ? HashcatAttemptOutcome.cracked
            : HashcatAttemptOutcome.exhausted,
    };
  }

  static HashcatCaptureStatus _captureStatus(
    List<HashcatHashAttempt> attempts,
  ) {
    if (attempts.isEmpty) return HashcatCaptureStatus.untried;
    var running = false;
    var paused = false;
    for (final attempt in attempts) {
      if (attempt.isSuccessful) return HashcatCaptureStatus.cracked;
      switch (attempt.outcome) {
        case HashcatAttemptOutcome.cracked:
          return HashcatCaptureStatus.cracked;
        case HashcatAttemptOutcome.running || HashcatAttemptOutcome.queued:
          running = true;
        case HashcatAttemptOutcome.paused:
          paused = true;
        case HashcatAttemptOutcome.exhausted ||
            HashcatAttemptOutcome.stopped ||
            HashcatAttemptOutcome.failed:
          break;
      }
    }
    if (running) return HashcatCaptureStatus.inProgress;
    if (paused) return HashcatCaptureStatus.paused;
    return HashcatCaptureStatus.unsuccessful;
  }

  static List<HashcatFinding> _mergeFindings(
    List<HashcatHashAttempt> attempts,
  ) {
    final merged = <HashcatFinding>[];
    final seen = <String>{};
    for (final attempt in attempts) {
      for (final finding in attempt.findings) {
        if (seen.add(finding.hash)) merged.add(finding);
      }
    }
    return merged;
  }

  static HashcatJob? _latestJob(List<HashcatJob> jobs) {
    HashcatJob? latest;
    DateTime? latestDate;
    for (final job in jobs) {
      final date = _jobDate(job);
      if (date == null) continue;
      if (latestDate == null || date.isAfter(latestDate)) {
        latest = job;
        latestDate = date;
      }
    }
    return latest ?? (jobs.isEmpty ? null : jobs.first);
  }

  static String? _fallbackSsid(HashcatJob? job) {
    if (job == null) return null;
    final ssid = job.ssid?.trim();
    if (ssid != null && ssid.isNotEmpty) return ssid;
    final label = job.targetLabel.trim();
    return label.isEmpty ? null : label;
  }

  static String _wordlistLabel(HashcatJob job) {
    switch (job.wordlistSource) {
      case HashcatWordlistSource.ssid:
        return 'Diccionario SSID';
      case HashcatWordlistSource.bundled:
        final name = _basename(job.wordlistPath);
        return name.isEmpty ? 'Incluido' : 'Incluido: $name';
      case HashcatWordlistSource.system:
      case HashcatWordlistSource.custom:
        final name = _basename(job.wordlistPath);
        return name.isEmpty ? 'Diccionario' : name;
    }
  }

  static String _basename(String path) {
    final value = path.trim();
    if (value.isEmpty) return '';
    final slash = value.lastIndexOf('/');
    final backslash = value.lastIndexOf(r'\');
    final separator = slash > backslash ? slash : backslash;
    return value.substring(separator + 1).trim();
  }

  static DateTime? _jobDate(HashcatJob job) =>
      job.finishedAt ?? job.startedAt ?? job.createdAt;

  static DateTime? _oldestAttemptDate(List<HashcatHashAttempt> attempts) {
    DateTime? oldest;
    for (final attempt in attempts) {
      final date = attempt.date;
      if (date == null) continue;
      if (oldest == null || date.isBefore(oldest)) oldest = date;
    }
    return oldest;
  }

  static int _compareAttempts(HashcatHashAttempt a, HashcatHashAttempt b) =>
      _compareDatesDesc(a.date, b.date);

  static int _compareCaptures(HashcatCapturedHash a, HashcatCapturedHash b) {
    final byDate = _compareDatesDesc(a.captureAt, b.captureAt);
    if (byDate != 0) return byDate;
    final bySsid = (a.ssid ?? '').compareTo(b.ssid ?? '');
    if (bySsid != 0) return bySsid;
    return a.hashPath.compareTo(b.hashPath);
  }

  static int _compareDatesDesc(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  @override
  List<Object?> get props => [
    captures,
    totalHashes,
    crackedCaptures,
    pendingCaptures,
    totalAttempts,
    recoveredHashes,
  ];
}
