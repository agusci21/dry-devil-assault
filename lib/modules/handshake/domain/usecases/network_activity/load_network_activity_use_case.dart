import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/i_load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/input/load_network_activity_input.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/network_activity.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';

/// `ILoadNetworkActivityUseCase` sobre el historial y los trabajos de hashcat.
///
/// Reglas de atribución:
/// - La identidad es el BSSID normalizado; cuando la captura no trae BSSID se
///   cae al SSID normalizado.
/// - Una captura con `targetBssid` o `targetSsid` se atribuye solo a ese
///   objetivo. Una multi-target/global (ambos `null`) se atribuye a cada
///   `record.networks[]`.
/// - `lastCaptureAt` y `lastFailedAt` usan `finishedAt`. El documento exige
///   `finishedAt`; si alguna vez se vuelve opcional, `startedAt` es el fallback
///   y se cambia solo en [_recordDate].
/// - `lastCrackedAt` es la fecha de la **captura** (`finishedAt`) cuyo
///   `.22000` fue crackeado por algún job con hallazgos o hashes recuperados,
///   unido por `hashPath`. La fecha del job no se usa para mostrarla.
///
/// Limitaciones documentadas: si un `.22000` agrupa varias redes, el crackeo se
/// marca en todas las redes de esa captura; y si el mismo SSID aparece en
/// BSSIDs distintos, el índice por SSID conserva una única entrada.
final class LoadNetworkActivityUseCase implements ILoadNetworkActivityUseCase {
  LoadNetworkActivityUseCase({
    required IHandshakeHistoryRepository history,
    required IHashcatRepository hashcatRepository,
  }) : _history = history,
       _hashcat = hashcatRepository;

  final IHandshakeHistoryRepository _history;
  final IHashcatRepository _hashcat;

  @override
  Future<LoadNetworkActivityOutput> execute(
    LoadNetworkActivityInput input,
  ) async {
    final captures = await _history.findAll(
      const FindAllHandshakeCapturesQuery(),
    );
    if (captures is Failure<List<HandshakeRecord>>) {
      return LoadNetworkActivityFailed(captures.error);
    }

    final jobs = await _hashcat.loadJobsForInsights();
    if (jobs is Failure<List<HashcatJob>>) {
      return LoadNetworkActivityFailed(jobs.error);
    }

    final crackedPaths = _crackedPaths(
      (jobs as Success<List<HashcatJob>>).value,
    );
    final activities = <String, NetworkActivity>{};
    for (final record in (captures as Success<List<HandshakeRecord>>).value) {
      _applyRecord(record, crackedPaths, activities);
    }

    final byBssid = <String, NetworkActivity>{};
    final bySsid = <String, NetworkActivity>{};
    for (final activity in activities.values) {
      final bssid = activity.bssid;
      if (bssid != null) byBssid[bssid] = activity;
      final ssid = normalizeSsid(activity.ssid);
      if (ssid != null) bySsid[ssid] = activity;
    }
    return LoadNetworkActivitySuccess(
      NetworkActivityIndex(
        byBssid: Map<String, NetworkActivity>.unmodifiable(byBssid),
        bySsid: Map<String, NetworkActivity>.unmodifiable(bySsid),
      ),
    );
  }

  /// `hashPath` de los `.22000` crackeados por algún job con hallazgos o
  /// hashes recuperados.
  ///
  /// Solo importa la pertenencia; la fecha que se muestra es la de la captura.
  Set<String> _crackedPaths(List<HashcatJob> jobs) {
    final cracked = <String>{};
    for (final job in jobs) {
      final recovered = job.findings.isNotEmpty || job.recoveredHashes > 0;
      if (!recovered) continue;
      cracked.add(job.hashPath);
    }
    return cracked;
  }

  void _applyRecord(
    HandshakeRecord record,
    Set<String> crackedPaths,
    Map<String, NetworkActivity> activities,
  ) {
    final at = _recordDate(record);
    final hashPath = record.hashPath;
    final crackedAt = hashPath != null && crackedPaths.contains(hashPath)
        ? record.finishedAt
        : null;
    for (final target in _targetsOf(record)) {
      _applyTarget(
        bssid: target.bssid,
        ssid: target.ssid,
        hasHashes: record.hasHashes,
        at: at,
        crackedAt: crackedAt,
        activities: activities,
      );
    }
  }

  /// Fecha de la captura: `finishedAt` es obligatorio hoy; `startedAt` queda
  /// como fallback documentado para una futura relajación del modelo.
  DateTime _recordDate(HandshakeRecord record) => record.finishedAt;

  /// Redes a las que se atribuye la captura.
  Iterable<({String? bssid, String? ssid})> _targetsOf(HandshakeRecord record) {
    if (record.targetBssid != null || record.targetSsid != null) {
      return [(bssid: record.targetBssid, ssid: record.targetSsid)];
    }
    return [
      for (final network in record.networks)
        (bssid: network.bssid, ssid: network.ssid),
    ];
  }

  void _applyTarget({
    required String? bssid,
    required String? ssid,
    required bool hasHashes,
    required DateTime at,
    required DateTime? crackedAt,
    required Map<String, NetworkActivity> activities,
  }) {
    final bssidKey = normalizeBssid(bssid);
    final ssidKey = normalizeSsid(ssid);
    if (bssidKey == null && ssidKey == null) return;

    final bssidStoreKey = bssidKey == null ? null : 'b:$bssidKey';
    final ssidStoreKey = ssidKey == null ? null : 's:$ssidKey';
    String? existingKey;
    if (bssidStoreKey != null && activities.containsKey(bssidStoreKey)) {
      existingKey = bssidStoreKey;
    } else if (ssidStoreKey != null && activities.containsKey(ssidStoreKey)) {
      existingKey = ssidStoreKey;
    }
    final targetKey = existingKey ?? bssidStoreKey ?? ssidStoreKey!;
    final current = existingKey == null ? null : activities[existingKey];

    final activity = NetworkActivity(
      bssid: bssidKey ?? current?.bssid,
      ssid: _displaySsid(ssid) ?? current?.ssid,
      lastCaptureAt: hasHashes
          ? _latest(current?.lastCaptureAt, at)
          : current?.lastCaptureAt,
      lastCrackedAt: _latest(current?.lastCrackedAt, crackedAt),
      lastFailedAt: hasHashes
          ? current?.lastFailedAt
          : _latest(current?.lastFailedAt, at),
    );

    // Al aprender el BSSID de una red conocida solo por SSID se re-keya para no
    // dejar dos entradas de la misma red.
    if (existingKey != null && existingKey != targetKey) {
      activities.remove(existingKey);
    }
    activities[targetKey] = activity;
  }

  String? _displaySsid(String? ssid) {
    final value = ssid?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  DateTime? _latest(DateTime? current, DateTime? candidate) {
    if (candidate == null) return current;
    if (current == null || candidate.isAfter(current)) return candidate;
    return current;
  }
}
